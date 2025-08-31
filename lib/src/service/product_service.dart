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

  static Future<void> addToRecentlyViewed(Map<String, dynamic> product) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final String? storedProducts = prefs.getString(_recentlyViewedKey);

      List<Map<String, dynamic>> recentlyViewed = [];
      if (storedProducts != null) {
        final List<dynamic> decoded = jsonDecode(storedProducts);
        recentlyViewed = List<Map<String, dynamic>>.from(decoded);
      }

      final minimalProduct = {
        'id': product['id'],
        'slug': product['slug'],
        'image': product['image'] ?? product['images']?[0],
      };

      recentlyViewed.removeWhere((item) => item['id'] == product['id']);
      recentlyViewed.insert(0, minimalProduct);

      if (recentlyViewed.length > _maxRecentlyViewed) {
        recentlyViewed = recentlyViewed.sublist(0, _maxRecentlyViewed);
      }

      await prefs.setString(_recentlyViewedKey, jsonEncode(recentlyViewed));
    } catch (e) {
      debugPrint('Error adding to recently viewed: $e');
    }
  }

  static Future<List<Map<String, dynamic>>> getRecentlyViewed() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final String? storedProducts = prefs.getString(_recentlyViewedKey);

      if (storedProducts != null) {
        final List<dynamic> decoded = jsonDecode(storedProducts);
        return List<Map<String, dynamic>>.from(decoded);
      }

      return [];
    } catch (e) {
      debugPrint('Error getting recently viewed: $e');
      return [];
    }
  }

  String _toAbsolute(String? pathOrUrl) {
    if (pathOrUrl == null || pathOrUrl.isEmpty) return '';
    final lower = pathOrUrl.toLowerCase();

    if (lower.startsWith('http://') || lower.startsWith('https://')) {
      return pathOrUrl;
    }

    final cleaned =
        pathOrUrl.startsWith('/') ? pathOrUrl.substring(1) : pathOrUrl;

    return '${AppConfig.filesBaseUrl}/$cleaned';
  }

  Map<String, dynamic> _mapMaherItemToProductJson(Map<String, dynamic> item) {
    final String mainImage = _toAbsolute(item['image']?.toString());

    List<String> images = [];
    try {
      if (item['images'] is String && (item['images'] as String).isNotEmpty) {
        final decoded = jsonDecode(item['images']);
        if (decoded is List) {
          images = decoded.map((e) => _toAbsolute(e.toString())).toList();
        }
      } else if (item['images'] is List) {
        images = List<String>.from(
          (item['images'] as List).map((e) => _toAbsolute(e.toString())),
        );
      }
    } catch (_) {}

    if (images.isEmpty && mainImage.isNotEmpty) {
      images = [mainImage];
    }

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

    // 6) JSON النهائي المتوافق مع Product.fromJson
    return {
      'id': item['id'],
      'slug': slug,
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

  Future<Map<String, dynamic>> searchDashboardProducts({
    Map<String, dynamic>? filter,
    String? order,
    int page = 1,
    int limit = 10,
  }) async {
    final endpoint = '${ApiPaths.productsSearch}?limit=$limit&page=$page';

    final Map<String, dynamic> body = {};
    if (filter != null && filter.isNotEmpty) {
      body.addAll(filter);
    }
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
            .map((item) => Product.fromJson(_mapMaherItemToProductJson(item)))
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

  Future<Map<String, dynamic>> getProductDetail(String slugOrId) async {
    final int? id = int.tryParse(slugOrId);
    if (id == null) {
      throw Exception('Invalid product id: $slugOrId');
    }

    final raw = await get(ApiPaths.productById(id)); // ex: /api/products/456

    final Map<String, dynamic> item;
    if (raw is Map && raw['data'] is Map<String, dynamic>) {
      item = Map<String, dynamic>.from(raw['data']);
    } else if (raw is Map) {
      item = Map<String, dynamic>.from(raw);
    } else {
      throw Exception('Unexpected product detail response');
    }

    final mapped = _mapMaherItemToProductJson(item);

    return {'data': mapped, 'attribute_sets': [], 'selected_attributes': []};
  }

  Future<List<Map<String, dynamic>>> getRelatedProducts(String slugOrId) async {
    final int? id = int.tryParse(slugOrId);
    if (id == null) return [];

    try {
      final raw = await get(ApiPaths.relatedProductsById(id));

      // نفس فكرة التطبيع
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

  // Future<List<Map<String, dynamic>>> getRelatedProducts(String slug) async {
  //   final response = await get('/api/v1/ecommerce/products/$slug/related');
  //   return List<Map<String, dynamic>>.from(response['data']);
  // }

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

  Future<List<Map<String, dynamic>>> searchProducts(String query) async {
    final response = await get('/api/v1/ecommerce/products?q=$query');
    return List<Map<String, dynamic>>.from(response['data']);
  }

  Future<Map<String, dynamic>> getFlashSaleProducts() async {
    try {
      final response = await get('/api/v1/ecommerce/flash-sales');
      final List<dynamic> data = response['data'];
      final flashSale = data[0];
      return {
        'endDate': DateTime.parse(flashSale['end_date']),
        'products': flashSale['products'] as List<dynamic>,
        'name': flashSale['name'] as String,
      };
    } catch (_) {
      return {};
    }
  }

  Future<Map<String, dynamic>> getProductReviews(String slug) async {
    try {
      String endpoint = '/api/v1/ecommerce/products/$slug/reviews';
      final response = await get(endpoint);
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
    try {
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

      final streamedResponse = await request.send();
      final response = await http.Response.fromStream(streamedResponse);

      if (response.statusCode == 200 || response.statusCode == 201) {
        final data = jsonDecode(response.body);
        return data;
      } else {
        final errorData = jsonDecode(response.body);
        throw Exception(errorData['message'] ?? 'Failed to submit review');
      }
    } catch (e) {
      rethrow;
    }
  }

  Future<Map<String, dynamic>> getFilters(int? categoryId) async {
    String endpoint = '/api/v1/ecommerce/filters';
    if (categoryId != null) {
      endpoint += '?category=$categoryId';
    }
    final response = await get(endpoint);
    return response['data'];
  }

  Future<Map<String, dynamic>> getProductsByCategorySlug({
    required String slug,
    int page = 1,
    int limit = 9,
    String? order,
  }) async {
    // fallback لو حد بعت slug فاضي بالخطأ
    final effectiveSlug = (slug).trim();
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

    // دي هتفيدك جدًا في التأكد من اللي بيتبعت
    debugPrint('GET ${buf.toString()}');

    final res = await get(buf.toString());

    final root = Map<String, dynamic>.from(res);
    final data = Map<String, dynamic>.from(root['data'] ?? {});
    final list = Map<String, dynamic>.from(data['list'] ?? {});
    final rawItems = List.from(list['items'] ?? const []);
    final meta = Map<String, dynamic>.from(list['meta'] ?? {});

    List<Product> products =
        rawItems.map<Product>((raw) {
          final m = Map<String, dynamic>.from(raw);

          // الصور جاية كـ String JSON
          List<String> images = [];
          final imgs = m['images'];
          if (imgs is String && imgs.isNotEmpty) {
            try {
              final decoded = jsonDecode(imgs);
              if (decoded is List) {
                images = decoded.map((e) => e.toString()).toList();
              }
            } catch (_) {}
          } else if (imgs is List) {
            images = imgs.map((e) => e.toString()).toList();
          }

          final qty = m['quantity'] ?? 0;
          final out = (qty == 0) || (m['availableOnWebsite'] == false);

          // نكوّن JSON شبه اللي متعوّد عليه الموديل Product
          final productJson = {
            'id': m['id'],
            'name': m['name'] ?? '',
            // مفيش slug للمنتج هنا، فهناخد barcode أو id
            'slug': (m['barcode'] ?? m['id']).toString(),

            'price': double.tryParse('${m['price']}') ?? 0.0,
            'price_formatted': m['price']?.toString() ?? '',

            'original_price':
                (m['newPrice'] == null)
                    ? null
                    : double.tryParse('${m['newPrice']}'),
            'original_price_formatted': m['newPrice']?.toString() ?? '',

            // عشان getThumbnailUrl يشتغل معاك زي باقي السيستم
            'image_with_sizes': {
              'origin':
                  images, // سيبها أسماء ملفات لو كودك بيضيف الدومين تلقائيًا
            },
            'image': images.isNotEmpty ? images.first : null,

            // حاجات الـ ProductCard المطلوبة
            'reviews_avg': 0.0,
            'reviews_count': 0,
            'is_out_of_stock': out,
            'stock_status_label': out ? 'Out of stock' : 'In stock',
            'stock_status_html':
                out
                    ? '<span class="stock out-of-stock">Out of stock</span>'
                    : '<span class="stock in-stock">In stock</span>',
            'product_options': <dynamic>[], // فاضي آمن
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

  // (اختياري) لو فتحتِ التفاصيل بالـ id
  Future<Map<String, dynamic>> getProductDetailById(String id) async {
    final res = await get('/api/products/$id');
    final data = Map<String, dynamic>.from(res['data'] ?? {});

    // صور
    List<String> images = [];
    final im = data['images'];
    if (im is String && im.isNotEmpty) {
      try {
        final decoded = jsonDecode(im);
        if (decoded is List) images = decoded.map((e) => e.toString()).toList();
      } catch (_) {}
    } else if (im is List) {
      images = im.map((e) => e.toString()).toList();
    }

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
      },
      'attribute_sets': [],
      'selected_attributes': [],
    };
  }
}
