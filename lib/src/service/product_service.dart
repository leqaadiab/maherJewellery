// lib/src/service/product_service.dart
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:martfury/core/app_config.dart';
import 'package:martfury/src/model/product.dart';
import 'package:martfury/src/service/base_service.dart';
import 'package:martfury/src/service/token_service.dart';
import 'package:martfury/src/service/user_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'cart_service.dart';
import 'endpoints.dart';

class ProductService extends BaseService {
  final UserService _userService = UserService();
  static const String _recentlyViewedKey = 'recently_viewed_products';
  static const int _maxRecentlyViewed = 20;

  // ===== Debug helpers =====
  static const bool kApiDebug = true;

  String prettyJson(Object? o) {
    try {
      return const JsonEncoder.withIndent('  ').convert(o);
    } catch (_) {
      return o.toString();
    }
  }

  String shortJson(Object? o, {int max = 320}) {
    final s = prettyJson(o);
    return s.length > max ? s.substring(0, max) + '…' : s;
  }

  Map<String, dynamic> _mapCommentToReviewJson(
    Map<String, dynamic> item, {
    String? fallbackUserName,
  }) {
    final dynamic uRaw = item['userId'] ?? item['user'] ?? item['user_id'];
    final Map<String, dynamic>? user =
        (uRaw is Map) ? Map<String, dynamic>.from(uRaw) : null;

    String _s(dynamic v) => v?.toString() ?? '';

    String _pickUserName() {
      if (user != null) {
        final direct = _s(
          user['fullName'] ??
              user['full_name'] ??
              user['userName'] ??
              user['username'] ??
              user['name'],
        );
        if (direct.isNotEmpty) return direct;

        final first = _s(user['firstName'] ?? user['first_name']);
        final last = _s(user['lastName'] ?? user['last_name']);
        final both = ('$first $last').trim();
        if (both.isNotEmpty) return both;
      }

      final root = _s(item['userName'] ?? item['username'] ?? item['name']);
      if (root.isNotEmpty) return root;

      if (fallbackUserName != null && fallbackUserName.trim().isNotEmpty) {
        return fallbackUserName.trim();
      }

      return '';
    }

    final dynamic created =
        item['createdAt'] ?? item['created_at'] ?? item['updatedAt'];
    final int star = () {
      final v = item['rating'] ?? item['star'];
      if (v is num) return v.toInt();
      return int.tryParse(_s(v)) ?? 0;
    }();

    List<Map<String, dynamic>> _normalizeImages(dynamic imgs) {
      if (imgs is List) {
        return imgs
            .whereType<Map>()
            .map(
              (m) => {
                'thumbnail': _s(m['thumbnail'] ?? m['thumb'] ?? m['small']),
                'full_url': _s(m['full_url'] ?? m['url'] ?? m['origin']),
              },
            )
            .toList();
      }
      return const [];
    }

    return {
      'id': item['id'],
      'star': star,
      'comment': _s(item['comment'] ?? item['content'] ?? item['text']),
      'created_at': _toIsoUtc(created),
      'created_at_tz': _toIsoLocal(created),
      'ordered_at': null,
      'ordered_at_tz': null,
      'user_name': _pickUserName(),
      'user_avatar': _s(user?['avatar'] ?? user?['photo'] ?? user?['image']),
      'images': _normalizeImages(item['images']),
    };
  }

  // -------------------- Utils --------------------
  String _toAbsolute(String? pathOrUrl) {
    if (pathOrUrl == null || pathOrUrl.isEmpty) return '';
    final lo = pathOrUrl.toLowerCase();
    if (lo.startsWith('http://') || lo.startsWith('https://')) return pathOrUrl;
    final cleaned =
        pathOrUrl.startsWith('/') ? pathOrUrl.substring(1) : pathOrUrl;
    return '${AppConfig.imagesBaseUrl}/$cleaned';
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

  static final Map<int, Map<String, num>> _ratingCache = {};

  Future<Map<String, num>?> getRatingForProductCached(int id) async {
    if (_ratingCache.containsKey(id)) return _ratingCache[id];

    final resp = await getProductReviewsByProductId(id);
    final List reviews = (resp['reviews'] is List) ? resp['reviews'] : const [];

    if (reviews.isEmpty) {
      _ratingCache[id] = const {'avg': 0.0, 'count': 0};
      return _ratingCache[id];
    }

    double total = 0;
    for (final r in reviews) {
      if (r is Map<String, dynamic>) {
        final v = r['rating'] ?? r['star'] ?? 0;
        total += (v is num) ? v.toDouble() : (double.tryParse('$v') ?? 0.0);
      }
    }
    final avg = total / reviews.length;
    _ratingCache[id] = {'avg': avg, 'count': reviews.length};
    return _ratingCache[id];
  }

  void upsertRatingInCache(int productId, double avg, int count) {
    _ratingCache[productId] = {'avg': avg, 'count': count};
  }

  List<String> _normalizeImages(dynamic imagesField, {String? fallbackImage}) {
    final List<String> out = [];
    try {
      if (imagesField is String && imagesField.isNotEmpty) {
        final decoded = jsonDecode(imagesField);
        if (decoded is List) {
          out.addAll(decoded.map((e) => _toAbsolute(e.toString())));
        }
      } else if (imagesField is List) {
        out.addAll(imagesField.map((e) => _toAbsolute(e.toString())));
      }
    } catch (_) {}
    if (out.isEmpty && (fallbackImage?.isNotEmpty ?? false)) {
      out.add(_toAbsolute(fallbackImage));
    }
    return out;
  }

  Map<String, dynamic> _mapMaherItemToProductJson(Map<String, dynamic> item) {
    double _toDouble(dynamic v) {
      if (v is num) return v.toDouble();
      return double.tryParse(v?.toString() ?? '') ?? 0.0;
    }

    int _toInt(dynamic v) {
      if (v is num) return v.toInt();
      return int.tryParse(v?.toString() ?? '') ?? 0;
    }

    final String mainImage = _toAbsolute(item['image']?.toString());
    final images = _normalizeImages(item['images'], fallbackImage: mainImage);

    final double price =
        (item['price'] is num)
            ? (item['price'] as num).toDouble()
            : (double.tryParse(item['price']?.toString() ?? '') ?? 0.0);

    final int quantity =
        (item['quantity'] is num)
            ? (item['quantity'] as num).toInt()
            : int.tryParse(item['quantity']?.toString() ?? '') ?? 0;

    final bool isOutOfStock = quantity <= 0;

    final String slug =
        (item['slug']?.toString() ?? item['id']?.toString() ?? '');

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

    return {
      'id': item['id'],
      'slug':
          slug.isNotEmpty
              ? slug
              : (item['barcode']?.toString() ?? item['id']?.toString() ?? ''),
      'name': item['name'] ?? item['nameEn'] ?? '',
      'sku': item['barcode']?.toString() ?? '',
      'description': item['description'] ?? item['descriptionEn'] ?? '',
      'content': '',
      'quantity': quantity,
      'is_out_of_stock': isOutOfStock,
      'stock_status_label': isOutOfStock ? 'Out of stock' : 'In stock',
      'stock_status_html': isOutOfStock ? 'Out of stock' : 'In stock',
      'price': price,
      'price_formatted': price.toStringAsFixed(2),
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

  // -------------------- Recently viewed --------------------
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

  // -------------------- Listing/Search --------------------
  Future<Map<String, dynamic>> searchDashboardProducts({
    Map<String, dynamic>? filter,
    String?
    order, // 'default_sorting' | 'price_asc' | 'price_desc' | 'date_desc' | 'date_asc'
    int page = 1,
    int limit = 10,
  }) async {
    final endpoint = '${ApiPaths.productsSearch}?limit=$limit&page=$page';

    // -------- helpers --------
    int? _toInt(dynamic v) => v is int ? v : int.tryParse('$v');
    double? _toDouble(dynamic v) =>
        v is num ? v.toDouble() : double.tryParse('$v');

    // map order -> (sortCol, sortType)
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

    Map<String, dynamic> _sanitize(Map<String, dynamic> src) {
      final m = Map<String, dynamic>.from(src);

      // ========== Normalize keys ==========
      // colors
      if (m.containsKey('colorId') && m['colorId'] != null) {
        m['colorsId'] = m['colorId'];
        m.remove('colorId');
      }
      // stones
      if (m.containsKey('stoneId') && m['stoneId'] != null) {
        m['stones'] = m['stoneId'];
        m.remove('stoneId');
      }

      // remove nulls & empty lists
      m.removeWhere((k, v) => v == null || (v is List && v.isEmpty));

      // ensure ids lists are ints
      for (final key in ['brands', 'categories']) {
        if (m[key] is List) {
          m[key] =
              (m[key] as List)
                  .map((e) => (e is int) ? e : int.tryParse('$e'))
                  .whereType<int>()
                  .toList();
        }
      }

      // colorsId / stones can be single int or list – normalize single value to int
      if (m['colorsId'] != null && m['colorsId'] is! List) {
        final v = _toInt(m['colorsId']);
        if (v != null) m['colorsId'] = v;
      }
      if (m['stones'] != null && m['stones'] is! List) {
        final v = _toInt(m['stones']);
        if (v != null) m['stones'] = v;
      }

      // price range – send both snakeCase & camelCase like category endpoint
      final min = _toDouble(m['min_price'] ?? m['minPrice']);
      final max = _toDouble(m['max_price'] ?? m['maxPrice']);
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

    Map<String, dynamic> _buildBody({bool withSort = true}) {
      final body = <String, dynamic>{};

      if (filter != null && filter.isNotEmpty) {
        body.addAll(_sanitize(filter));
      }

      // بعض البيئات بتحب وجود available=true
      body['available'] = true;

      // أحيانًا الـ API يقبل هذه المفاتيح للفلاتر أيضًا
      if (body.containsKey('stones')) {
        // أرسل نسخة stonesId كمان احتياطيًا
        body['stonesId'] = body['stones'];
      }

      if (withSort && sortCol != null && sortType != null) {
        // نفس أسلوب التصنيفات
        body['sortCol'] = sortCol;
        body['sortType'] = sortType;
        // ونسخ توافقية لو الخلفية تقرأها
        body['sort'] = order;
        body['sort-by'] = order;
      } else if (withSort && order != null && order != 'default_sorting') {
        // fallback بسيط
        body['sort'] = order;
        body['sort-by'] = order;
      }

      return body;
    }

    // -------- try request with graceful fallbacks --------
    Future<Map<String, dynamic>> _doPost(Map<String, dynamic> body) async {
      final raw = await post(endpoint, body);

      final data = (raw['data'] ?? {}) as Map<String, dynamic>;
      final items = List<Map<String, dynamic>>.from(data['items'] ?? []);
      final meta = Map<String, dynamic>.from(data['meta'] ?? {});

      final List<Product> products =
          items
              .map((e) => Product.fromJson(_mapMaherItemToProductJson(e)))
              .toList();

      final int total = (meta['totalItems'] ?? products.length) as int;
      final int perPage = (meta['itemsPerPage'] ?? limit) as int;
      final int current = (meta['currentPage'] ?? page) as int;
      final int lastPage =
          (meta['totalPages'] ?? (total / perPage).ceil()) as int;

      return {
        'data': products,
        'meta': {
          'total': total,
          'last_page': lastPage,
          'current_page': current,
          'per_page': perPage,
        },
        'links': {},
      };
    }

    // 1) المحاولة الأساسية (فرز + price duplicates + stones/colors)
    try {
      return await _doPost(_buildBody(withSort: true));
    } catch (_) {
      // 2) جرّب بدون مفاتيح sortCol/sortType (بعض البيئات لا تقبلها في هذا الإندبوينت)
      try {
        final b = _buildBody(withSort: false);
        if (order != null && order != 'default_sorting') {
          b['sort'] = order;
          b['sort-by'] = order;
        }
        return await _doPost(b);
      } catch (_) {
        // 3) جرّب بدون الفرز نهائيًا (لو هو سبب 500)
        final b = _buildBody(withSort: false);
        b.remove('sort');
        b.remove('sort-by');
        return await _doPost(b);
      }
    }
  }

  Future<Map<String, dynamic>> getAllProducts({
    Map<String, dynamic>? filter,
    String? order,
    int page = 1,
  }) {
    return searchDashboardProducts(filter: filter, order: order, page: page);
  }

  // -------------------- Product Detail --------------------
  Future<Map<String, dynamic>> getProductDetail(String slugOrId) async {
    final int? id = int.tryParse(slugOrId);
    if (id == null) {
      throw Exception('Invalid product id: $slugOrId');
    }

    final raw = await get(ApiPaths.productById(id)); // /api/products/:id

    final Map<String, dynamic> item;
    if (raw is Map && raw['data'] is Map<String, dynamic>) {
      item = Map<String, dynamic>.from(raw['data']);
    } else if (raw is Map) {
      item = Map<String, dynamic>.from(raw);
    } else {
      throw Exception('Unexpected product detail response');
    }

    final mapped = _mapMaherItemToProductJson(item);
    final categories =
        (item['categories'] ?? item['categores']) as List? ?? const [];

    return {
      'data': {
        ...mapped,
        'short_description': item['descriptionEn'] ?? item['description'] ?? '',
        'categories': categories,
      },
      'attribute_sets': [],
      'selected_attributes': [],
    };
  }

  Future<Map<String, dynamic>> getProductDetailById(String id) async {
    final res = await get('/api/products/$id');
    final data = Map<String, dynamic>.from(res['data'] ?? {});
    final images = _normalizeImages(
      data['images'],
      fallbackImage: data['image'],
    );

    final qty = data['quantity'] ?? 0;
    final out = (qty == 0) || (data['availableOnWebsite'] == false);

    return {
      'data': {
        'id': data['id'],
        'name': data['name'] ?? '',
        'slug': (data['barcode'] ?? data['id']).toString(),
        'price': double.tryParse('${data['price']}') ?? 0.0,
        'price_formatted': data['price']?.toString() ?? '',
        'original_price':
            (data['newPrice'] == null)
                ? null
                : double.tryParse('${data['newPrice']}'),
        'original_price_formatted': data['newPrice']?.toString() ?? '',
        'quantity': qty,
        'short_description': data['descriptionEn'] ?? data['description'] ?? '',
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
  }

  // -------------------- Variations/Related --------------------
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
          .map<Map<String, dynamic>>((e) => _mapMaherItemToProductJson(e))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<Map<String, dynamic>> getProductReviewsByProductId(
    int productId,
  ) async {
    try {
      final endpoint = ApiPaths.productComments(productId);
      debugPrint('Calling reviews endpoint: $endpoint');

      final res = await get(endpoint);
      debugPrint('Raw reviews response: ${res.toString()}');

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

      final currentUserInfo = await _userService.getCurrentUserInfo();
      final currentUserName = currentUserInfo['fullName']?.toString() ?? '';

      final List<Map<String, dynamic>> normalizedReviews = [];

      for (final review in reviewsList) {
        if (review is! Map<String, dynamic>) continue;

        final Map<String, dynamic> reviewData = Map<String, dynamic>.from(
          review,
        );

        if (reviewData['userId'] == null && currentUserName.isNotEmpty) {
          reviewData['_user_name_fallback'] = currentUserName;
          debugPrint('Added fallback user name: $currentUserName');
        }

        normalizedReviews.add(reviewData);
      }

      return {
        'reviews': normalizedReviews,
        'has_reviewed': normalizedReviews.isNotEmpty,
      };
    } catch (e) {
      debugPrint('Error fetching reviews: $e');
      return {'reviews': [], 'has_reviewed': false};
    }
  }

  Future<String> _getCurrentUserNameFromCart() async {
    try {
      final cartService = CartService();
      final cartSummary = await cartService.getMyCartSummary();

      if (cartSummary != null) {
        final usersId = cartSummary['usersId'];
        if (usersId is Map<String, dynamic>) {
          final userName = (usersId['fullName'] ?? '').toString().trim();
          if (userName.isNotEmpty) {
            debugPrint('Found user name in cart: $userName');
            return userName;
          }
        }
      }

      final tokenUserName = await TokenService.getUserFullName();
      return tokenUserName ?? '';
    } catch (e) {
      debugPrint('Error getting user name from cart: $e');
      final tokenUserName = await TokenService.getUserFullName();
      return tokenUserName ?? '';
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

  Future<Map<String, dynamic>> _getUserInfoForReview(int reviewId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = 'user_review_$reviewId';
      final stored = prefs.getString(key);
      if (stored != null) {
        return Map<String, dynamic>.from(jsonDecode(stored));
      }
    } catch (e) {
      debugPrint('Error getting user-review relationship: $e');
    }
    return {};
  }

  void _storeReviewLocally(int productId, Map<String, dynamic> review) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = 'local_reviews_$productId';
      final existing = prefs.getStringList(key) ?? [];
      existing.add(jsonEncode(review));
      await prefs.setStringList(key, existing);
    } catch (e) {
      debugPrint('Error storing review locally: $e');
    }
  }

  Future<List<Map<String, dynamic>>> _getLocalReviews(int productId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = 'local_reviews_$productId';
      final stored = prefs.getStringList(key) ?? [];
      return stored
          .map((e) => Map<String, dynamic>.from(jsonDecode(e)))
          .toList();
    } catch (e) {
      debugPrint('Error getting local reviews: $e');
      return [];
    }
  }

  /// Top Rated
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
          .whereType<Map<String, dynamic>>()
          .map<Map<String, dynamic>>(_mapMaherItemToProductJson)
          .toList();
    } catch (e) {
      debugPrint('getTopRatedProducts error: $e');
      return [];
    }
  }

  Future<Map<String, dynamic>> searchDashboardProductsClientFiltered({
    required int page,
    required int perPage,
    required Map<String, dynamic> safeFilter,
    int? colorId,
    int? stoneId,
    double? minPrice,
    double? maxPrice,
    String? sortCol, // 'price' | 'createdAt'
    String? sortType, // 'ASC' | 'DESC'
  }) async {
    // 1) نجيب الداتا الخام من /search من غير المفاتيح اللي بتكسر الـ API
    final raw = await searchDashboardProducts(
      filter: safeFilter,
      order: null, // متبعتش sort هنا
      page: 1, // هنفلتر محلي، فهات صفحة كبيرة (هنقصها بعدين)
      limit: 200, // رقم معقول لتجميع نتائج كفاية
    );

    // ناخد الـ items الخام من المصدر نفسه (قبل التحويل لـ Product)
    // هنا هنرجع للـ endpoint تاني عشان ناخد الـ raw items بدلاً من Product،
    // أو نعيد استخدام نفس النداء لكن نستخرج الـ raw من استجابة الـ post الأصلية.
    // بما إن searchDashboardProducts رجّع Products بالفعل، هنعمل نداء خام هنا:
    final endpoint = '${ApiPaths.productsSearch}?limit=200&page=1';
    final Map<String, dynamic> body = {};
    if (safeFilter.isNotEmpty) body.addAll(safeFilter);
    final rawResp = await post(endpoint, body);
    final data = (rawResp['data'] ?? {}) as Map<String, dynamic>;
    final items = List<Map<String, dynamic>>.from(data['items'] ?? const []);

    // 2) فلترة محلية على الـ items الخام
    bool _byColor(Map<String, dynamic> m) {
      if (colorId == null) return true;
      final colorsId = m['colorsId'];
      if (colorsId is Map<String, dynamic>) {
        final id = colorsId['id'];
        if (id is num) return id.toInt() == colorId;
        return int.tryParse('$id') == colorId;
      }
      return true; // لو مش راجعة قيمة، ما نستبعدوش
    }

    bool _byStone(Map<String, dynamic> m) {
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
      return true; // لو مفيش stones نعدّيه
    }

    bool _byPrice(Map<String, dynamic> m) {
      final pStr = m['price']?.toString();
      final p = double.tryParse(pStr ?? '') ?? 0.0;
      if (minPrice != null && p < minPrice) return false;
      if (maxPrice != null && p > maxPrice) return false;
      return true;
    }

    List<Map<String, dynamic>> filtered =
        items.where((m) => _byColor(m) && _byStone(m) && _byPrice(m)).toList();

    // 3) سورت محلي
    int _cmpNum(num a, num b) => a.compareTo(b);
    int _cmpDate(DateTime a, DateTime b) => a.compareTo(b);

    int _priceCmp(Map<String, dynamic> a, Map<String, dynamic> b) {
      final pa = double.tryParse(a['price']?.toString() ?? '') ?? 0.0;
      final pb = double.tryParse(b['price']?.toString() ?? '') ?? 0.0;
      return _cmpNum(pa, pb);
    }

    int _dateCmp(Map<String, dynamic> a, Map<String, dynamic> b) {
      DateTime parse(dynamic v) {
        try {
          return DateTime.parse(v?.toString() ?? '').toUtc();
        } catch (_) {
          return DateTime.fromMillisecondsSinceEpoch(0).toUtc();
        }
      }

      return _cmpDate(parse(a['createdAt']), parse(b['createdAt']));
    }

    if (sortCol != null && sortType != null) {
      final asc = sortType.toUpperCase() == 'ASC';
      if (sortCol == 'price') {
        filtered.sort((a, b) => asc ? _priceCmp(a, b) : _priceCmp(b, a));
      } else if (sortCol == 'createdAt') {
        filtered.sort((a, b) => asc ? _dateCmp(a, b) : _dateCmp(b, a));
      }
    }

    // 4) تحويل للـ Product + Pagination محلي
    final allProducts =
        filtered
            .map<Map<String, dynamic>>(_mapMaherItemToProductJson)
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

  // -------------------- Filters/Category --------------------
  Future<Map<String, dynamic>> getProductsByCategorySlug({
    required String slug,
    String? parentSlug,
    int page = 1,
    int limit = 12,
    String? order, // not used هنا
    int? colorId,
    int? stoneId,
    double? minPrice,
    double? maxPrice,
    String? sortCol, // price / createdAt
    String? sortType, // ASC / DESC
  }) async {
    Future<Map<String, dynamic>> _hit({bool withSort = true}) async {
      final qs = StringBuffer(
        '/api/categores/getData?limit=$limit&page=$page&slug=${Uri.encodeComponent(slug)}',
      );

      // جرّب بالـ sort فقط لو معتمد
      if (withSort &&
          sortCol != null &&
          sortCol.isNotEmpty &&
          sortType != null &&
          sortType.isNotEmpty) {
        qs.write('&sortCol=$sortCol&sortType=$sortType');
      }

      final Map<String, dynamic> payload = {'available': true};
      if (colorId != null) payload['colorsId'] = colorId;
      if (stoneId != null) payload['stones'] = stoneId;
      if (minPrice != null) {
        payload['min_price'] = minPrice;
        payload['minPrice'] = minPrice;
      }
      if (maxPrice != null) {
        payload['max_price'] = maxPrice;
        payload['maxPrice'] = maxPrice;
      }

      final res = await post(qs.toString(), payload);

      final data = (res['data'] as Map?) ?? const {};
      final list = (data['list'] as Map?) ?? const {};
      final items = (list['items'] as List?) ?? const [];
      final meta = (list['meta'] as Map?) ?? const {};

      final products =
          items
              .whereType<Map<String, dynamic>>()
              .map((m) => Product.fromJson(_mapMaherItemToProductJson(m)))
              .toList();

      return {
        'data': products,
        'meta': {
          'totalItems': meta['totalItems'] ?? products.length,
          'itemsPerPage': meta['itemsPerPage'] ?? limit,
          'totalPages': meta['totalPages'] ?? 1,
          'currentPage': meta['currentPage'] ?? page,
        },
      };
    }

    // 1) جرّب بالـ sort
    try {
      return await _hit(withSort: true);
    } catch (e) {
      // 2) fallback: لو السيرفر رجّع 500 أو فشل لأي سبب، جرّب بدون sort
      try {
        return await _hit(withSort: false);
      } catch (_) {
        rethrow; // سيبه يطلع للـ UI لو فشل تاني
      }
    }
  }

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
}
