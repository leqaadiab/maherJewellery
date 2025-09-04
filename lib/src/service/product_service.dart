// lib/src/service/product_service.dart
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:martfury/core/app_config.dart';
import 'package:martfury/src/model/product.dart';
import 'package:martfury/src/service/base_service.dart';
import 'package:martfury/src/service/token_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'endpoints.dart';

class ProductService extends BaseService {
  static const String _recentlyViewedKey = 'recently_viewed_products';
  static const int _maxRecentlyViewed = 20;

  // -------------------- Utils --------------------
  String _toAbsolute(String? pathOrUrl) {
    if (pathOrUrl == null || pathOrUrl.isEmpty) return '';
    final lower = pathOrUrl.toLowerCase();
    if (lower.startsWith('http://') || lower.startsWith('https://')) {
      return pathOrUrl;
    }
    final cleaned =
        pathOrUrl.startsWith('/') ? pathOrUrl.substring(1) : pathOrUrl;
    // AppConfig.filesBaseUrl لازم يكون زي: https://maherjewellery.com.sa:4000/uploads
    return '${AppConfig.filesBaseUrl}/$cleaned';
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
      'reviews_avg': 0.0,
      'reviews_count': 0,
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
    String? order,
    int page = 1,
    int limit = 10,
  }) async {
    final endpoint = '${ApiPaths.productsSearch}?limit=$limit&page=$page';
    final Map<String, dynamic> body = {};
    if (filter != null && filter.isNotEmpty) body.addAll(filter);
    if (order != null && order.isNotEmpty) {
      body['sort'] = order;
      body['sort-by'] = order;
    }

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

    // طبّع البيانات واستخدم روابط صور مطلقة
    final mapped = _mapMaherItemToProductJson(item);

    // لو الـ API بترجع "categores" بدل "categories" سيبها في الـ detail علشان الشاشة تستخدمها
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

  // (اختياري) فتح بالتعرّف على id مباشرة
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
        // مرّر التصنيفات بنفس اسم Feld اللي الشاشة هتقرأه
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

  // -------------------- Reviews --------------------
  Future<Map<String, dynamic>> getProductReviews(String slug) async {
    try {
      final response = await get('/api/v1/ecommerce/products/$slug/reviews');
      return response['data'];
    } catch (e) {
      throw Exception('Failed to load product reviews: $e');
    }
  }

  Future<Map<String, dynamic>> submitProductReview({
    required int productId,
    required int rating,
    required String comment,
    List<File>? images,
  }) async {
    try {
      if (images != null && images.isNotEmpty) {
        return await _submitReviewWithImages(
          productId: productId,
          rating: rating,
          comment: comment,
          images: images,
        );
      } else {
        final response = await post('/api/v1/ecommerce/reviews', {
          'product_id': productId,
          'star': rating,
          'comment': comment,
        });
        return response;
      }
    } catch (e) {
      rethrow;
    }
  }

  Future<Map<String, dynamic>> _submitReviewWithImages({
    required int productId,
    required int rating,
    required String comment,
    required List<File> images,
  }) async {
    final request = http.MultipartRequest(
      'POST',
      Uri.parse('${AppConfig.apiBaseUrl}/api/v1/ecommerce/reviews'),
    );
    final token = await TokenService.getToken();
    if (token != null) {
      request.headers['Authorization'] = 'Bearer $token';
    }
    request.fields['product_id'] = productId.toString();
    request.fields['star'] = rating.toString();
    request.fields['comment'] = comment;
    for (final file in images) {
      request.files.add(
        await http.MultipartFile.fromPath(
          'images[]',
          file.path,
          contentType: MediaType('image', 'jpeg'),
        ),
      );
    }
    final streamed = await request.send();
    final response = await http.Response.fromStream(streamed);
    if (response.statusCode == 200 || response.statusCode == 201) {
      return jsonDecode(response.body);
    } else {
      final errorData = jsonDecode(response.body);
      throw Exception(errorData['message'] ?? 'Failed to submit review');
    }
  }

  // -------------------- Filters/Category --------------------
  Future<Map<String, dynamic>> getFilters(int? categoryId) async {
    String endpoint = '/api/v1/ecommerce/filters';
    if (categoryId != null) endpoint += '?category=$categoryId';
    final response = await get(endpoint);
    return response['data'];
  }

  Future<Map<String, dynamic>> getProductsByCategorySlug({
    required String slug,
    int page = 1,
    int limit = 9,
    String? order,
  }) async {
    final effectiveSlug = slug.trim();
    if (effectiveSlug.isEmpty) {
      throw Exception('Empty slug passed to getProductsByCategorySlug');
    }

    final buf =
        StringBuffer('/api/categores/getData')
          ..write('?slug=${Uri.encodeComponent(effectiveSlug)}')
          ..write('&page=$page')
          ..write('&limit=$limit');
    if (order != null && order.isNotEmpty) {
      buf.write('&order=${Uri.encodeComponent(order)}');
    }

    debugPrint('GET ${buf.toString()}');
    final res = await get(buf.toString());

    final root = Map<String, dynamic>.from(res);
    final data = Map<String, dynamic>.from(root['data'] ?? {});
    final list = Map<String, dynamic>.from(data['list'] ?? {});
    final rawItems = List.from(list['items'] ?? const []);
    final meta = Map<String, dynamic>.from(list['meta'] ?? {});

    final products =
        rawItems.map<Product>((raw) {
          final m = Map<String, dynamic>.from(raw);
          final images = _normalizeImages(
            m['images'],
            fallbackImage: m['image'],
          );
          final qty = m['quantity'] ?? 0;
          final out = (qty == 0) || (m['availableOnWebsite'] == false);

          final productJson = {
            'id': m['id'],
            'name': m['name'] ?? '',
            'slug': (m['barcode'] ?? m['id']).toString(),
            'price': double.tryParse('${m['price']}') ?? 0.0,
            'price_formatted': m['price']?.toString() ?? '',
            'original_price':
                (m['newPrice'] == null)
                    ? null
                    : double.tryParse('${m['newPrice']}'),
            'original_price_formatted': m['newPrice']?.toString() ?? '',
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
          };

          return Product.fromJson(productJson);
        }).toList();

    return {
      'data': products,
      'meta': {
        'total': meta['totalItems'] ?? products.length,
        'last_page': meta['totalPages'] ?? 1,
        'current_page': meta['currentPage'] ?? page,
        'per_page': meta['itemsPerPage'] ?? limit,
      },
    };
  }
}
