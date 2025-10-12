import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:martfury/core/app_config.dart';
import 'package:martfury/src/model/product.dart';
import 'package:martfury/src/service/base_service.dart';
import 'package:martfury/src/service/user_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'endpoints.dart';

class ProductService extends BaseService {
  // ===== Config =====
  static const bool kApiDebug = false;
  static const Duration _listTtl = Duration(seconds: 60);
  static const Duration _detailTtl = Duration(minutes: 10);
  static const Duration _ratingsTtl = Duration(minutes: 15);

  // Recently viewed
  static const String _recentlyViewedKey = 'recently_viewed_products';
  static const int _maxRecentlyViewed = 20;

  final UserService _userService = UserService();

  // ===== Optimized caches with LRU eviction =====
  final Map<String, _CacheEntry<Map<String, dynamic>>> _listCache = {};
  final Map<int, _CacheEntry<Map<String, dynamic>>> _detailCache = {};
  final Map<int, _CacheEntry<Map<String, num>>> _ratingCache = {};

  // Cache size limits to prevent memory bloat
  static const int _maxCacheSize = 100;

  // In-flight request tracking to prevent duplicate requests
  final Map<String, Completer<Map<String, dynamic>>> _inflightRequests = {};

  // ===== Debug helpers =====
  String _prettyJson(Object? o) {
    try {
      return const JsonEncoder.withIndent('  ').convert(o);
    } catch (_) {
      return o.toString();
    }
  }

  void _log(String tag, dynamic msg) {
    if (!kApiDebug) return;
    debugPrint('[$tag] $msg');
  }

  // ===== Optimized utility methods =====
  String _absUrl(String? pathOrUrl) {
    if (pathOrUrl == null || pathOrUrl.isEmpty) return '';
    final lo = pathOrUrl.toLowerCase();
    if (lo.startsWith('http://') || lo.startsWith('https://')) return pathOrUrl;
    final cleaned =
        pathOrUrl.startsWith('/') ? pathOrUrl.substring(1) : pathOrUrl;
    return '${AppConfig.imagesBaseUrl}/$cleaned';
  }

  List<String> _normalizeImages(dynamic imagesField, {String? fallbackImage}) {
    final List<String> out = [];
    try {
      if (imagesField is String && imagesField.isNotEmpty) {
        try {
          final decoded = jsonDecode(imagesField);
          if (decoded is List) {
            out.addAll(decoded.map((e) => _absUrl(e.toString())));
          } else {
            out.add(_absUrl(imagesField));
          }
        } catch (_) {
          out.add(_absUrl(imagesField));
        }
      } else if (imagesField is List) {
        out.addAll(imagesField.map((e) => _absUrl(e.toString())));
      }
    } catch (_) {
      if (imagesField != null) out.add(_absUrl(imagesField.toString()));
    }

    if (out.isEmpty && (fallbackImage?.isNotEmpty ?? false)) {
      out.add(_absUrl(fallbackImage));
    }

    return out.where((e) => e.isNotEmpty).toList();
  }

  double _toDouble(dynamic v) {
    if (v is num) return v.toDouble();
    return double.tryParse(v?.toString() ?? '') ?? 0.0;
  }

  int _toInt(dynamic v) {
    if (v is num) return v.toInt();
    return int.tryParse(v?.toString() ?? '') ?? 0;
  }

  String _toIsoUtc(dynamic v) {
    if (v == null) return '';
    if (v is DateTime) return v.toUtc().toIso8601String();
    final s = v.toString();
    try {
      return DateTime.parse(s).toUtc().toIso8601String();
    } catch (_) {
      return s;
    }
  }

  String _toIsoLocal(dynamic v) {
    if (v == null) return '';
    if (v is DateTime) return v.toLocal().toIso8601String();
    final s = v.toString();
    try {
      return DateTime.parse(s).toLocal().toIso8601String();
    } catch (_) {
      return s;
    }
  }

  // ===== Optimized cache management =====
  T? _cacheGet<T>(Map<dynamic, _CacheEntry<T>> map, dynamic key) {
    final entry = map[key];
    if (entry == null) return null;
    if (entry.isExpired) {
      map.remove(key);
      return null;
    }
    return entry.data;
  }

  void _cacheSet<T>(
    Map<dynamic, _CacheEntry<T>> map,
    dynamic key,
    T data,
    Duration ttl,
  ) {
    // LRU eviction when cache is full
    if (map.length >= _maxCacheSize) {
      final oldestKey = map.keys.first;
      map.remove(oldestKey);
    }
    map[key] = _CacheEntry<T>(data, DateTime.now().add(ttl));
  }

  // ====== Public cache controls ======
  void clearAllCaches() {
    _listCache.clear();
    _detailCache.clear();
    _ratingCache.clear();
    _inflightRequests.clear();
  }

  // ===== Optimized product mapping =====
  Map<String, dynamic> _mapBackendItemToProductJson(Map<String, dynamic> item) {
    // Pre-compute commonly used values
    final String mainImage = _absUrl(item['image']?.toString());
    final List<String> images = _normalizeImages(
      item['images'],
      fallbackImage: mainImage,
    );

    final double price = _toDouble(item['price']);
    final int quantity = _toInt(item['quantity']);
    final bool isOutOfStock = quantity <= 0;

    final String slug =
        (item['slug']?.toString() ?? item['id']?.toString() ?? '').trim();
    final String finalSlug =
        slug.isNotEmpty
            ? slug
            : (item['barcode']?.toString() ?? item['id']?.toString() ?? '');

    final double reviewsAvg = _toDouble(
      item['reviews_avg'] ??
          item['reviewsAvg'] ??
          item['rating'] ??
          item['average_rating'] ??
          item['avg_rating'],
    );
    final int reviewsCount = _toInt(
      item['reviews_count'] ??
          item['reviewsCount'] ??
          item['rating_count'] ??
          item['comments_count'] ??
          item['reviews'],
    );

    final String nameAr = (item['name'] ?? '').toString();
    final String nameEn =
        (item['nameEn'] ?? item['nameEN'] ?? item['name_en'] ?? '').toString();
    final String descAr = (item['description'] ?? '').toString();
    final String descEn =
        (item['descriptionEn'] ??
                item['descriptionEN'] ??
                item['description_en'] ??
                '')
            .toString();

    return {
      'id': item['id'],
      'slug': finalSlug,
      'name': nameAr.isNotEmpty ? nameAr : nameEn,
      'nameEn': nameEn,
      'sku': item['barcode']?.toString() ?? '',
      'description': descAr,
      'descriptionEn': descEn,
      'content': '',
      'quantity': quantity,
      'is_out_of_stock': isOutOfStock,
      'stock_status_label': isOutOfStock ? 'Out of stock' : 'In stock',
      'stock_status_html': isOutOfStock ? 'Out of stock' : 'In stock',
      'price': price,
      'price_formatted': price > 0 ? price.toStringAsFixed(2) : '',
      'original_price': null,
      'original_price_formatted': '',
      'reviews_avg': reviewsAvg,
      'reviews_count': reviewsCount,
      'image_url': images.isNotEmpty ? images.first : mainImage,
      'image_with_sizes': {
        'small': images,
        'thumb': images,
        'medium': images,
        'origin': images,
      },
      'weight': null,
      'height': null,
      'wide': null,
      'length': null,
      'product_options': const [],
      'store': null,
    };
  }

  // ===== Recently Viewed Methods =====
  static Future<void> addToRecentlyViewed(Map<String, dynamic> product) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final String? stored = prefs.getString(_recentlyViewedKey);
      List<Map<String, dynamic>> list = [];
      if (stored != null) {
        list = List<Map<String, dynamic>>.from(jsonDecode(stored));
      }
      final minimal = {
        'id': product['id'],
        'slug': product['slug'],
        'image':
            product['image'] ?? (product['image_with_sizes']?['origin']?[0]),
      };
      list.removeWhere((e) => e['id'] == product['id']);
      list.insert(0, minimal);
      if (list.length > _maxRecentlyViewed) {
        list = list.sublist(0, _maxRecentlyViewed);
      }
      await prefs.setString(_recentlyViewedKey, jsonEncode(list));
    } catch (e) {
      debugPrint('Error adding to recently viewed: $e');
    }
  }

  static Future<List<Map<String, dynamic>>> getRecentlyViewed() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final String? stored = prefs.getString(_recentlyViewedKey);
      if (stored != null) {
        return List<Map<String, dynamic>>.from(jsonDecode(stored));
      }
      return [];
    } catch (e) {
      debugPrint('Error getting recently viewed: $e');
      return [];
    }
  }

  // ===== Filter Helper Methods =====
  Map<String, dynamic> _sanitizeFilter(Map<String, dynamic>? filter) {
    if (filter == null || filter.isEmpty) return <String, dynamic>{};
    final m = Map<String, dynamic>.from(filter);

    int? asInt(dynamic v) => v is int ? v : int.tryParse('$v');
    double? asDouble(dynamic v) =>
        v is num ? v.toDouble() : double.tryParse('$v');

    // unify keys
    if (m.containsKey('colorId') && m['colorId'] != null) {
      m['colorsId'] = m['colorId'];
      m.remove('colorId');
    }
    if (m.containsKey('stoneId') && m['stoneId'] != null) {
      m['stones'] = m['stoneId'];
      m.remove('stoneId');
    }

    // remove nulls/empty lists
    m.removeWhere((k, v) => v == null || (v is List && v.isEmpty));

    // brands/categories lists -> ints
    for (final key in ['brands', 'categories']) {
      if (m[key] is List) {
        m[key] =
            (m[key] as List).map((e) => asInt(e)).whereType<int>().toList();
      }
    }

    // colorsId / stones -> single int
    if (m['colorsId'] != null && m['colorsId'] is List) {
      final list = m['colorsId'] as List;
      if (list.isNotEmpty) {
        final v = asInt(list.first);
        if (v != null) m['colorsId'] = v;
      } else {
        m.remove('colorsId');
      }
    }

    if (m['stones'] != null && m['stones'] is List) {
      final list = m['stones'] as List;
      if (list.isNotEmpty) {
        final v = asInt(list.first);
        if (v != null) m['stones'] = v;
      } else {
        m.remove('stones');
      }
    }

    // price range: send both snake/camel
    final min = asDouble(m['min_price'] ?? m['minPrice']);
    final max = asDouble(m['max_price'] ?? m['maxPrice']);
    m.remove('min_price');
    m.remove('minPrice');
    m.remove('max_price');
    m.remove('maxPrice');
    if (min != null) {
      m['min_price'] = min;
      m['minPrice'] = min;
    }
    if (max != null) {
      m['max_price'] = max;
      m['maxPrice'] = max;
    }

    return m;
  }

  Map<String, String> _sortParams(String? order) {
    String? sortCol;
    String? sortType;
    switch (order) {
      case 'price_asc':
        sortCol = 'price';
        sortType = 'ASC';
        break;
      case 'price_desc':
        sortCol = 'price';
        sortType = 'DESC';
        break;
      case 'date_desc':
        sortCol = 'createdAt';
        sortType = 'DESC';
        break;
      case 'date_asc':
        sortCol = 'createdAt';
        sortType = 'ASC';
        break;
      default:
        sortCol = null;
        sortType = null;
    }
    return {
      if (sortCol != null) 'sortCol': sortCol,
      if (sortType != null) 'sortType': sortType,
      if (order != null) 'sort': order,
      if (order != null) 'sort-by': order,
    };
  }

  String _listCacheKey({
    required String endpoint,
    required Map<String, dynamic> body,
    required int page,
    required int limit,
  }) {
    final map = {'ep': endpoint, 'page': page, 'limit': limit, 'b': body};
    return jsonEncode(map);
  }

  // ===== Search and Listing Methods =====
  Future<Map<String, dynamic>> searchDashboardProducts({
    Map<String, dynamic>? filter,
    String? order,
    int page = 1,
    int limit = 12,
  }) async {
    final endpoint = '${ApiPaths.productsSearch}?limit=$limit&page=$page';
    final body = <String, dynamic>{
      ..._sanitizeFilter(filter),
      'available': true,
      ..._sortParams(order == 'default_sorting' ? null : order),
    };

    final cacheKey = _listCacheKey(
      endpoint: endpoint,
      body: body,
      page: page,
      limit: limit,
    );
    final cached = _cacheGet(_listCache, cacheKey);
    if (cached != null) return cached;

    // Request deduplication
    if (_inflightRequests.containsKey(cacheKey)) {
      return _inflightRequests[cacheKey]!.future;
    }

    final completer = Completer<Map<String, dynamic>>();
    _inflightRequests[cacheKey] = completer;

    try {
      _log('SEARCH', 'POST $endpoint\n${_prettyJson(body)}');
      final raw = await post(endpoint, body);

      final data = (raw['data'] ?? {}) as Map<String, dynamic>;
      final items = List<Map<String, dynamic>>.from(data['items'] ?? const []);
      final meta = Map<String, dynamic>.from(data['meta'] ?? {});

      final List<Product> products =
          items
              .map((e) => Product.fromJson(_mapBackendItemToProductJson(e)))
              .toList();

      final int total = (meta['totalItems'] ?? products.length) as int;
      final int perPage = (meta['itemsPerPage'] ?? limit) as int;
      final int current = (meta['currentPage'] ?? page) as int;
      final int lastPage =
          (meta['totalPages'] ?? (total / perPage).ceil()) as int;

      final result = {
        'data': products,
        'meta': {
          'total': total,
          'last_page': lastPage,
          'current_page': current,
          'per_page': perPage,
        },
        'links': {},
      };
      _cacheSet(_listCache, cacheKey, result, _listTtl);
      completer.complete(result);
      return result;
    } catch (e) {
      completer.completeError(e);
      rethrow;
    } finally {
      _inflightRequests.remove(cacheKey);
    }
  }

  Future<Map<String, dynamic>> getAllProducts({
    Map<String, dynamic>? filter,
    String? order,
    int page = 1,
  }) {
    return searchDashboardProducts(filter: filter, order: order, page: page);
  }

  Future<Map<String, dynamic>> searchDashboardProductsClientFiltered({
    required int page,
    required int perPage,
    required Map<String, dynamic> safeFilter,
    int? colorId,
    int? stoneId,
    double? minPrice,
    double? maxPrice,
    String? sortCol,
    String? sortType,
  }) async {
    const endpoint = '${ApiPaths.productsSearch}?limit=200&page=1';
    final body = <String, dynamic>{
      ..._sanitizeFilter(safeFilter),
      'available': true,
    };

    final cacheKey = _listCacheKey(
      endpoint: endpoint,
      body: body,
      page: 1,
      limit: 200,
    );
    Map<String, dynamic>? rawCached = _cacheGet(_listCache, cacheKey);

    if (rawCached == null) {
      _log('SEARCH_LOCAL', 'POST $endpoint\n${_prettyJson(body)}');
      final rawResp = await post(endpoint, body);
      rawCached = Map<String, dynamic>.from(rawResp);
      _cacheSet(_listCache, cacheKey, rawCached, _listTtl);
    }

    final data = (rawCached['data'] ?? {}) as Map<String, dynamic>;
    final items = List<Map<String, dynamic>>.from(data['items'] ?? const []);

    bool _byColor(Map<String, dynamic> m) {
      if (colorId == null) return true;
      final colorsId = m['colorsId'];
      if (colorsId is Map<String, dynamic>) {
        final id = colorsId['id'];
        if (id is num) return id.toInt() == colorId;
        return int.tryParse('$id') == colorId;
      }
      return true;
    }

    bool byStone(Map<String, dynamic> m) {
      if (stoneId == null) return true;
      final st = m['stones'];
      if (st is List) {
        for (final s in st) {
          if (s is Map<String, dynamic>) {
            final id = s['id'];
            if (id is num && id.toInt() == stoneId) return true;
            if (int.tryParse('$id') == stoneId) return true;
          }
        }
        return false;
      }
      return true;
    }

    bool byPrice(Map<String, dynamic> m) {
      final p = _toDouble(m['price']);
      if (minPrice != null && p < minPrice) return false;
      if (maxPrice != null && p > maxPrice) return false;
      return true;
    }

    List<Map<String, dynamic>> filtered =
        items.where((m) => _byColor(m) && byStone(m) && byPrice(m)).toList();

    // Local sorting
    int cmpNum(num a, num b) => a.compareTo(b);
    int cmpDate(DateTime a, DateTime b) => a.compareTo(b);

    int priceCmp(Map<String, dynamic> a, Map<String, dynamic> b) {
      final pa = _toDouble(a['price']);
      final pb = _toDouble(b['price']);
      return cmpNum(pa, pb);
    }

    int dateCmp(Map<String, dynamic> a, Map<String, dynamic> b) {
      DateTime parse(dynamic v) {
        try {
          return DateTime.parse(v?.toString() ?? '').toUtc();
        } catch (_) {
          return DateTime.fromMillisecondsSinceEpoch(0).toUtc();
        }
      }

      return cmpDate(parse(a['createdAt']), parse(b['createdAt']));
    }

    if (sortCol != null && sortType != null) {
      final asc = sortType.toUpperCase() == 'ASC';
      if (sortCol == 'price') {
        filtered.sort((a, b) => asc ? priceCmp(a, b) : priceCmp(b, a));
      } else if (sortCol == 'createdAt') {
        filtered.sort((a, b) => asc ? dateCmp(a, b) : dateCmp(b, a));
      }
    }

    final allProducts =
        filtered
            .map<Map<String, dynamic>>(_mapBackendItemToProductJson)
            .map<Product>(Product.fromJson)
            .toList();

    final total = allProducts.length;
    final start = (page - 1) * perPage;
    final end = (start + perPage).clamp(0, total);
    final slice = (start < end) ? allProducts.sublist(start, end) : <Product>[];

    return {
      'data': slice,
      'meta': {
        'total': total,
        'last_page': (total / perPage).ceil().clamp(1, 9999),
        'current_page': page,
        'per_page': perPage,
      },
    };
  }

  Future<Map<String, dynamic>> getProductsByCategorySlug({
    required String slug,
    String? parentSlug,
    int page = 1,
    int limit = 12,
    String? order,
    int? colorId,
    int? stoneId,
    double? minPrice,
    double? maxPrice,
    String? sortCol,
    String? sortType,
  }) async {
    Future<Map<String, dynamic>> hit({required bool withSort}) async {
      final qs = StringBuffer(
        '/api/categores/getData?limit=$limit&page=$page&slug=${Uri.encodeComponent(slug)}',
      );

      if (withSort &&
          sortCol != null &&
          sortType != null &&
          sortCol.isNotEmpty &&
          sortType.isNotEmpty) {
        qs.write('&sortCol=$sortCol&sortType=$sortType');
      } else if (withSort && order != null) {
        final sp = _sortParams(order == 'default_sorting' ? null : order);
        if (sp['sortCol'] != null && sp['sortType'] != null) {
          qs.write('&sortCol=${sp['sortCol']}&sortType=${sp['sortType']}');
        }
      }

      final Map<String, dynamic> payload = {
        'available': true,
        if (colorId != null) 'colorsId': colorId,
        if (stoneId != null) 'stones': stoneId,
        if (minPrice != null) ...{'min_price': minPrice, 'minPrice': minPrice},
        if (maxPrice != null) ...{'max_price': maxPrice, 'maxPrice': maxPrice},
      };

      final endpoint = qs.toString();
      final cacheKey = _listCacheKey(
        endpoint: endpoint,
        body: payload,
        page: page,
        limit: limit,
      );
      final cached = _cacheGet(_listCache, cacheKey);
      if (cached != null) return cached;

      _log('CAT_SLUG', 'POST $endpoint\n${_prettyJson(payload)}');
      final res = await post(endpoint, payload);

      final data = (res['data'] as Map?) ?? const {};
      final list = (data['list'] as Map?) ?? const {};
      final items = (list['items'] as List?) ?? const [];
      final meta = (list['meta'] as Map?) ?? const {};

      final products =
          items
              .whereType<Map<String, dynamic>>()
              .map((m) => Product.fromJson(_mapBackendItemToProductJson(m)))
              .toList();

      final result = {
        'data': products,
        'meta': {
          'totalItems': meta['totalItems'] ?? products.length,
          'itemsPerPage': meta['itemsPerPage'] ?? limit,
          'totalPages': meta['totalPages'] ?? 1,
          'currentPage': meta['currentPage'] ?? page,
        },
      };

      _cacheSet(_listCache, cacheKey, result, _listTtl);
      return result;
    }

    try {
      return await hit(withSort: true);
    } catch (_) {
      return hit(withSort: false);
    }
  }

  // ===== Product Detail Methods =====
  Future<Map<String, dynamic>> getProductDetail(String slugOrId) async {
    final int? id = int.tryParse(slugOrId);
    if (id == null) {
      throw Exception('Invalid product id: $slugOrId');
    }

    final cached = _cacheGet(_detailCache, id);
    if (cached != null) return cached;

    // Request deduplication
    final requestKey = 'detail_$id';
    if (_inflightRequests.containsKey(requestKey)) {
      return _inflightRequests[requestKey]!.future;
    }

    final completer = Completer<Map<String, dynamic>>();
    _inflightRequests[requestKey] = completer;

    try {
      final endpoint = ApiPaths.productById(id);
      _log('DETAIL', 'GET $endpoint');
      final raw = await get(endpoint);

      final Map<String, dynamic> item;
      if (raw is Map && raw['data'] is Map<String, dynamic>) {
        item = Map<String, dynamic>.from(raw['data']);
      } else if (raw is Map) {
        item = Map<String, dynamic>.from(raw);
      } else {
        throw Exception('Unexpected product detail response');
      }

      final mapped = _mapBackendItemToProductJson(item);
      final categories =
          (item['categories'] ?? item['categores']) as List? ?? const [];

      final result = {
        'data': {
          ...mapped,
          'short_description':
              item['descriptionEn'] ?? item['description'] ?? '',
          'categories': categories,
        },
        'attribute_sets': [],
        'selected_attributes': [],
      };

      _cacheSet(_detailCache, id, result, _detailTtl);
      completer.complete(result);
      return result;
    } catch (e) {
      completer.completeError(e);
      rethrow;
    } finally {
      _inflightRequests.remove(requestKey);
    }
  }

  Future<Map<String, dynamic>> getProductDetailById(String id) async {
    final int? pid = int.tryParse(id);
    if (pid != null) {
      final cached = _cacheGet(_detailCache, pid);
      if (cached != null) return cached;
    }

    final endpoint = '/api/products/$id';
    _log('DETAIL_BY_ID', 'GET $endpoint');
    final res = await get(endpoint);
    final data = Map<String, dynamic>.from(res['data'] ?? {});

    final images = _normalizeImages(
      data['images'],
      fallbackImage: data['image'],
    );
    final qty = _toInt(data['quantity']);
    final out = (qty == 0) || (data['availableOnWebsite'] == false);

    final result = {
      'data': {
        'id': data['id'],
        'name': data['name'] ?? '',
        'nameEn': data['nameEn'] ?? data['nameEN'] ?? data['name_en'] ?? '',
        'slug': (data['barcode'] ?? data['id']).toString(),
        'price': _toDouble(data['price']),
        'price_formatted': data['price']?.toString() ?? '',
        'original_price':
            (data['newPrice'] == null) ? null : _toDouble(data['newPrice']),
        'original_price_formatted': data['newPrice']?.toString() ?? '',
        'quantity': qty,
        'short_description': data['descriptionEn'] ?? data['description'] ?? '',
        'description': data['description'] ?? '',
        'descriptionEn': data['descriptionEn'] ?? '',
        'image_with_sizes': {'origin': images},
        'image': images.isNotEmpty ? images.first : null,
        'reviews_avg': 0.0,
        'reviews_count': 0,
        'is_out_of_stock': out,
        'stock_status_label': out ? 'Out of stock' : 'In stock',
        'stock_status_html':
            out
                ? '<span class="stock out-of-stock">Out of stock</span>'
                : '<span class="stock in-stock">In stock</span>',
        'product_options': <dynamic>[],
        'categories':
            (data['categories'] ?? data['categores']) as List? ?? const [],
      },
      'attribute_sets': [],
      'selected_attributes': [],
    };

    if (pid != null) {
      _cacheSet(_detailCache, pid, result, _detailTtl);
    }
    return result;
  }

  // ===== Variation Methods =====
  Future<int?> getProductVariationId(
    int productId,
    List<int> attributes,
  ) async {
    final response = await post(
      '/api/v1/ecommerce/products/$productId/variation',
      {'attributes': attributes},
    );
    return response['id'];
  }

  Future<Map<String, dynamic>?> getProductVariation(
    int productId,
    List<int> attributes,
  ) async {
    try {
      final response = await get(
        '/api/v1/ecommerce/product-variation/$productId?${attributes.map((id) => 'attributes[]=$id').join('&')}',
      );
      return response['data'];
    } catch (_) {
      return null;
    }
  }

  Future<List<Map<String, dynamic>>> getRelatedProducts(String slugOrId) async {
    final int? id = int.tryParse(slugOrId);
    if (id == null) return [];
    try {
      final raw = await get(ApiPaths.relatedProductsById(id));
      final List items;
      if (raw is Map && raw['data'] is List) {
        items = raw['data'];
      } else if (raw is List) {
        items = raw;
      } else {
        return [];
      }
      return items
          .whereType<Map<String, dynamic>>()
          .map(_mapBackendItemToProductJson)
          .toList();
    } catch (_) {
      return [];
    }
  }

  // ===== Reviews Methods =====
  Future<Map<String, num>?> getRatingForProductCached(int id) async {
    final cached = _cacheGet(_ratingCache, id);
    if (cached != null) return cached;

    final resp = await getProductReviewsByProductId(id);
    final List reviews = (resp['reviews'] is List) ? resp['reviews'] : const [];

    if (reviews.isEmpty) {
      const zero = {'avg': 0.0, 'count': 0};
      _cacheSet(_ratingCache, id, zero, _ratingsTtl);
      return zero;
    }

    double total = 0;
    for (final r in reviews) {
      if (r is Map<String, dynamic>) {
        final v = r['rating'] ?? r['star'] ?? 0;
        total += (v is num) ? v.toDouble() : (double.tryParse('$v') ?? 0.0);
      }
    }
    final avg = total / reviews.length;
    final map = {'avg': avg, 'count': reviews.length};
    _cacheSet(_ratingCache, id, map, _ratingsTtl);
    return map;
  }

  void upsertRatingInCache(int productId, double avg, int count) {
    _cacheSet(_ratingCache, productId, {
      'avg': avg,
      'count': count,
    }, _ratingsTtl);
  }

  Future<Map<String, dynamic>> getProductReviewsByProductId(
    int productId,
  ) async {
    try {
      final endpoint = ApiPaths.productComments(productId);
      _log('REVIEWS', 'GET $endpoint');

      final res = await get(endpoint);

      List<dynamic> reviewsList = [];
      if (res is List) {
        reviewsList = res;
      } else if (res is Map<String, dynamic>) {
        if (res['data'] is List) {
          reviewsList = res['data'];
        } else if (res['reviews'] is List) {
          reviewsList = res['reviews'];
        }
      }

      final result = {
        'reviews': reviewsList.whereType<Map<String, dynamic>>().toList(),
        'has_reviewed': reviewsList.isNotEmpty,
      };

      // Cache the rating separately for quick access
      if (reviewsList.isNotEmpty) {
        double total = 0;
        for (final r in reviewsList) {
          if (r is Map<String, dynamic>) {
            final v = r['rating'] ?? r['star'] ?? 0;
            total += (v is num) ? v.toDouble() : (double.tryParse('$v') ?? 0.0);
          }
        }
        final avg = total / reviewsList.length;
        _cacheSet(_ratingCache, productId, {
          'avg': avg,
          'count': reviewsList.length,
        }, _ratingsTtl);
      }

      return result;
    } catch (e) {
      debugPrint('Error fetching reviews: $e');
      return {'reviews': [], 'has_reviewed': false};
    }
  }

  Future<Map<String, dynamic>> submitProductComment({
    required int productId,
    required int rating,
    required String comment,
  }) async {
    try {
      final currentUserInfo = await _userService.getCurrentUserInfo();
      final currentUserId = currentUserInfo['id'] as int?;
      final currentUserName = currentUserInfo['fullName']?.toString() ?? '';

      final res = await post(ApiPaths.addComment, {
        'productId': productId,
        'rating': rating,
        'comment': comment,
      });

      if (currentUserId != null && res['id'] != null) {
        await _storeUserReviewRelationship(
          res['id'] as int,
          currentUserId,
          currentUserName,
        );
      }

      final normalizedReview = {
        'id': res['id'],
        'star': rating,
        'comment': comment,
        'created_at': res['createdAt'] ?? DateTime.now().toIso8601String(),
        'created_at_tz': res['createdAt'] ?? DateTime.now().toIso8601String(),
        'user_name': currentUserName,
        'user_avatar': '',
        'images': [],
      };

      // Update cache
      upsertRatingInCache(productId, rating.toDouble(), 1);

      return {
        'raw': res,
        'normalized': normalizedReview,
        'userName': currentUserName,
      };
    } catch (e) {
      debugPrint('Error submitting review: $e');
      rethrow;
    }
  }

  Future<void> _storeUserReviewRelationship(
    int reviewId,
    int userId,
    String userName,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = 'user_review_$reviewId';
      await prefs.setString(
        key,
        jsonEncode({
          'userId': userId,
          'userName': userName,
          'storedAt': DateTime.now().toIso8601String(),
        }),
      );
    } catch (e) {
      debugPrint('Error storing user-review relationship: $e');
    }
  }

  // ===== Filters and Meta Data Methods =====
  Future<Map<String, dynamic>> getFilters(int? categoryId) async {
    String endpoint = '/api/v1/ecommerce/filters';
    if (categoryId != null) endpoint += '?category=$categoryId';

    try {
      final res = await get(endpoint);
      dynamic raw = res;
      if (res is Map && res['data'] != null) {
        raw = res['data'];
      }
      if (raw is Map<String, dynamic>) {
        return raw;
      } else {
        return <String, dynamic>{};
      }
    } catch (e) {
      debugPrint('getFilters error: $e');
      return <String, dynamic>{};
    }
  }

  Future<List<Map<String, dynamic>>> getColors() async {
    final res = await get('/api/colors');
    final list =
        (res is Map && res['data'] is List) ? res['data'] as List : const [];
    return list
        .whereType<Map<String, dynamic>>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<List<Map<String, dynamic>>> getStones() async {
    final res = await get('/api/stones');
    final list =
        (res is Map && res['data'] is List) ? res['data'] as List : const [];
    return list
        .whereType<Map<String, dynamic>>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  // ===== Top Rated Products (Optimized for UI) =====
  Future<List<Map<String, dynamic>>> getTopRatedProducts({
    required int idOrCategory,
  }) async {
    try {
      final raw = await get(ApiPaths.topRatedProducts(idOrCategory));
      final List items;
      if (raw is Map && raw['data'] is List) {
        items = raw['data'];
      } else if (raw is List) {
        items = raw;
      } else {
        return [];
      }
      return items
          .take(5) // ← ADD THIS LINE
          .whereType<Map<String, dynamic>>()
          .map(_mapBackendItemToProductJson)
          .toList();
    } catch (e) {
      debugPrint('getTopRatedProducts error: $e');
      return [];
    }
  }

  // ===== Memory Management =====
  void cleanup() {
    // Clean up expired entries
    _listCache.removeWhere((key, value) => value.isExpired);
    _detailCache.removeWhere((key, value) => value.isExpired);
    _ratingCache.removeWhere((key, value) => value.isExpired);

    // LRU cleanup if cache is too large
    if (_listCache.length > _maxCacheSize) {
      final entries =
          _listCache.entries.toList()
            ..sort((a, b) => a.value.expiry.compareTo(b.value.expiry));
      for (int i = 0; i < entries.length - _maxCacheSize; i++) {
        _listCache.remove(entries[i].key);
      }
    }

    if (_detailCache.length > _maxCacheSize) {
      final entries =
          _detailCache.entries.toList()
            ..sort((a, b) => a.value.expiry.compareTo(b.value.expiry));
      for (int i = 0; i < entries.length - _maxCacheSize; i++) {
        _detailCache.remove(entries[i].key);
      }
    }

    if (_ratingCache.length > _maxCacheSize) {
      final entries =
          _ratingCache.entries.toList()
            ..sort((a, b) => a.value.expiry.compareTo(b.value.expiry));
      for (int i = 0; i < entries.length - _maxCacheSize; i++) {
        _ratingCache.remove(entries[i].key);
      }
    }
  }
}

class _CacheEntry<T> {
  final T data;
  final DateTime expiry;

  _CacheEntry(this.data, this.expiry);

  bool get isExpired => DateTime.now().isAfter(expiry);
}
