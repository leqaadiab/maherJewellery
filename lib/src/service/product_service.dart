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
  static const bool kApiDebug = true; // طفّي/شغّل اللوجز

  void apiLog(String msg) {
    if (kApiDebug) debugPrint('[API] $msg');
  }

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
    String? fallbackUserName, // optional: pass current user's name if you want
  }) {
    // Try all common locations for the user object
    final dynamic uRaw = item['userId'] ?? item['user'] ?? item['user_id'];
    final Map<String, dynamic>? user =
        (uRaw is Map) ? Map<String, dynamic>.from(uRaw) : null;

    String _s(dynamic v) => v?.toString() ?? '';

    // Pick the best available display name
    String _pickUserName() {
      if (user != null) {
        // Try most specific keys first
        final direct = _s(
          user['fullName'] ??
              user['full_name'] ??
              user['userName'] ??
              user['username'] ??
              user['name'],
        );
        if (direct.isNotEmpty) return direct;

        // Fallback to first + last name
        final first = _s(user['firstName'] ?? user['first_name']);
        final last = _s(user['lastName'] ?? user['last_name']);
        final both = ('$first $last').trim();
        if (both.isNotEmpty) return both;
      }

      // Some backends might send it at root level
      final root = _s(item['userName'] ?? item['username'] ?? item['name']);
      if (root.isNotEmpty) return root;

      // Final optional fallback (eg. pass current signed-in user's name)
      if (fallbackUserName != null && fallbackUserName.trim().isNotEmpty) {
        return fallbackUserName.trim();
      }

      return ''; // let UI decide to show 'Guest' if empty
    }

    // dates & rating from multiple key styles
    final dynamic created =
        item['createdAt'] ?? item['created_at'] ?? item['updatedAt'];
    final int star = () {
      final v = item['rating'] ?? item['star'];
      if (v is num) return v.toInt();
      return int.tryParse(_s(v)) ?? 0;
    }();

    // Optional images normalization (safe default = empty)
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
    final lower = pathOrUrl.toLowerCase();
    if (lower.startsWith('http://') || lower.startsWith('https://')) {
      return pathOrUrl;
    }
    final cleaned =
        pathOrUrl.startsWith('/') ? pathOrUrl.substring(1) : pathOrUrl;
    // AppConfig.filesBaseUrl لازم يكون زي: https://maherjewellery.com.sa:4000/uploads
    return '${AppConfig.filesBaseUrl}/$cleaned';
  }

  // ------------ time helpers ------------
  String _toIsoUtc(dynamic v) {
    // accepts DateTime/String/null and returns ISO-8601 string in UTC
    if (v == null) return '';
    if (v is DateTime) return v.toUtc().toIso8601String();
    final s = v.toString();
    try {
      return DateTime.parse(s).toUtc().toIso8601String();
    } catch (_) {
      return s; // fallback to raw string if parse fails
    }
  }

  String _toIsoLocal(dynamic v) {
    // same input, but converted to device local tz
    if (v == null) return '';
    if (v is DateTime) return v.toLocal().toIso8601String();
    final s = v.toString();
    try {
      return DateTime.parse(s).toLocal().toIso8601String();
    } catch (_) {
      return s;
    }
  }

  static final Map<int, Map<String, num>> _ratingCache =
      {}; // { id: {avg, count} }

  Future<Map<String, num>?> getRatingForProductCached(int id) async {
    if (_ratingCache.containsKey(id)) return _ratingCache[id];

    // استخدم دالة الريفيوز الحالية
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

  // اختياري: نحدث الكاش بعد إرسال تقييم جديد من شاشة التفاصيل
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

    // ⬅️ جديد: حاول تقرأ أي مفاتيح تقييم متاحة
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
      // ⬅️ استخدم القيم المقروءة إن وجدت، وإلا تبقى صفر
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
    String? order,
    int page = 1,
    int limit = 10,
  }) async {
    final endpoint = '${ApiPaths.productsSearch}?limit=$limit&page=$page';

    // 🔧 فلترة أي مفاتيح غير مدعومة في /api/products/search
    Map<String, dynamic> _sanitize(Map<String, dynamic> src) {
      final m = Map<String, dynamic>.from(src);

      // ممنوعين هنا: فلترة محلية فقط في الكاتيجوري
      m.remove('colorId');
      m.remove('stoneId');

      // شيل nulls و Lists فاضية
      m.removeWhere((k, v) => v == null || (v is List && v.isEmpty));

      // لو القيم جاية Strings حوّلها لأرقام لو لازمة (brands / categories)
      for (final key in ['brands', 'categories']) {
        if (m[key] is List) {
          m[key] =
              (m[key] as List)
                  .map((e) => (e is int) ? e : int.tryParse('$e'))
                  .whereType<int>()
                  .toList();
        }
      }

      // min/max لازم يكونوا أرقام
      if (m['min_price'] != null) {
        m['min_price'] =
            (m['min_price'] is num)
                ? m['min_price']
                : double.tryParse('${m['min_price']}');
      }
      if (m['max_price'] != null) {
        m['max_price'] =
            (m['max_price'] is num)
                ? m['max_price']
                : double.tryParse('${m['max_price']}');
      }

      return m;
    }

    final Map<String, dynamic> body = {};
    if (filter != null && filter.isNotEmpty) body.addAll(_sanitize(filter));
    if (order != null && order.isNotEmpty) {
      body['sort'] = order;
      body['sort-by'] = order;
    }

    final raw = await post(endpoint, body);
    // ... (باقي الدالة كما هي)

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

  Future<Map<String, dynamic>> getProductReviewsByProductId(
    int productId,
  ) async {
    try {
      final endpoint = ApiPaths.productComments(productId);
      debugPrint('Calling reviews endpoint: $endpoint');

      final res = await get(endpoint);
      debugPrint('Raw reviews response: ${res.toString()}');

      // Handle different response formats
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

      // Get current user info properly
      final currentUserInfo = await _userService.getCurrentUserInfo();
      final currentUserName = currentUserInfo['fullName']?.toString() ?? '';
      final currentUserId = currentUserInfo['id'] as int?;

      debugPrint('Current user info: $currentUserInfo');

      // Process each review
      final List<Map<String, dynamic>> normalizedReviews = [];

      for (final review in reviewsList) {
        if (review is! Map<String, dynamic>) continue;

        final Map<String, dynamic> reviewData = Map<String, dynamic>.from(
          review,
        );

        // If userId is null, try to enrich with user info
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

  // NEW METHOD: Get user name from cart response
  Future<String> _getCurrentUserNameFromCart() async {
    try {
      // Use your cart service to get user info
      final cartService = CartService();
      final cartSummary = await cartService.getMyCartSummary();

      if (cartSummary != null) {
        // Extract user info from cart response
        final usersId = cartSummary['usersId'];
        if (usersId is Map<String, dynamic>) {
          final userName = (usersId['fullName'] ?? '').toString().trim();
          if (userName.isNotEmpty) {
            debugPrint('Found user name in cart: $userName');
            return userName;
          }
        }
      }

      // Fallback to TokenService if cart doesn't have user info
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
      // Get current user info before submitting
      final currentUserInfo = await _userService.getCurrentUserInfo();
      final currentUserId = currentUserInfo['id'] as int?;
      final currentUserName = currentUserInfo['fullName']?.toString() ?? '';

      final res = await post(ApiPaths.addComment, {
        'productId': productId,
        'rating': rating,
        'comment': comment,
      });

      // Store the review locally with user info for future reference
      if (currentUserId != null && res['id'] != null) {
        await _storeUserReviewRelationship(
          res['id'] as int,
          currentUserId,
          currentUserName,
        );
      }

      // Create a normalized review response for immediate UI update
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
        'normalized': normalizedReview, // Add normalized review
        'userName': currentUserName,
      };
    } catch (e) {
      debugPrint('Error submitting review: $e');
      rethrow;
    }
  }

  // Store user-review relationship locally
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

  // Get stored user info for a review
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

  // Store reviews locally to supplement API responses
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

  // Get locally stored reviews to supplement API responses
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

  /// Top Rated products. The backend expects a path param.
  /// Pass a category id if you have one; otherwise 0 or 21 also work per your tests.
  Future<List<Map<String, dynamic>>> getTopRatedProducts({
    required int idOrCategory,
  }) async {
    try {
      final raw = await get(ApiPaths.topRatedProducts(idOrCategory));

      // API sometimes returns { data: [ ... ], returnStatus: true }
      // or just [ ... ]. Handle both.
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

  // -------------------- Filters/Category --------------------
  // Future<Map<String, dynamic>> getFilters(int? categoryId) async {
  //   String endpoint = '/api/v1/ecommerce/filters';
  //   if (categoryId != null) endpoint += '?category=$categoryId';
  //   final response = await get(endpoint);
  //   return response['data'];
  // }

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
    String? sortCol, // ⬅️ جديد
    String? sortType, // ⬅️ جديد
  }) async {
    Future<Map<String, dynamic>> _hit(String s) async {
      final endpoint = StringBuffer(
        '/api/categores/getData?limit=$limit&page=$page&slug=${Uri.encodeComponent(s)}',
      );

      // ⬇️ لو فيه sorting ضيفه في الـ query string
      if (sortCol != null && sortCol.isNotEmpty && sortType != null) {
        endpoint.write('&sortCol=$sortCol&sortType=$sortType');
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

      apiLog('POST $endpoint');
      apiLog('payload = ${prettyJson(payload)}');

      final res = await post(endpoint.toString(), payload);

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

    return await _hit(slug);
  }

  // Future<Map<String, dynamic>> getProductsByCategorySlug({
  //   required String slug,
  //   String? parentSlug, // نجربه كـ fallback
  //   int page = 1,
  //   int limit = 12,
  //   String? order, // لو backend بيدعم ترتيب معين
  // }) async {
  //   Future<Map<String, dynamic>> _hit(String s) async {
  //     final endpoint =
  //         '/api/categores/getData?limit=$limit&page=$page&slug=${Uri.encodeComponent(s)}'
  //     // لو backend يدعم order كـ query param فعلياً، فعّله هنا:
  //     // + (order != null ? '&order=${Uri.encodeComponent(order)}' : '');
  //     ;
  //
  //     // ✅ نفس سلوك الموقع: POST مع querystring فقط
  //     final res = await post(endpoint, {}); // body فاضي
  //
  //     final data = (res['data'] as Map?) ?? const {};
  //     final list = (data['list'] as Map?) ?? const {};
  //     final items = (list['items'] as List?) ?? const [];
  //     final meta = (list['meta'] as Map?) ?? const {};
  //
  //     final products =
  //         items
  //             .whereType<Map<String, dynamic>>()
  //             .map(Product.fromJson)
  //             .toList();
  //
  //     // نرجع فورمات موحّد يتوافق مع ProductScreen
  //     return {
  //       'data': products,
  //       'meta': {
  //         'totalItems': meta['totalItems'] ?? products.length,
  //         'itemsPerPage': meta['itemsPerPage'] ?? limit,
  //         'totalPages': meta['totalPages'] ?? 1,
  //         'currentPage': meta['currentPage'] ?? page,
  //       },
  //     };
  //   }
  //
  //   // 1) slug كما هو
  //   var out = await _hit(slug);
  //   if ((out['data'] as List).isNotEmpty) return out;
  //
  //   // 2) حلول بديلة للـ slug (trim / lowercase) لو فيه مسافات/حروف كبيرة
  //   final trimmed = slug.trim();
  //   if (trimmed != slug) {
  //     out = await _hit(trimmed);
  //     if ((out['data'] as List).isNotEmpty) return out;
  //   }
  //   final lower = trimmed.toLowerCase();
  //   if (lower != trimmed) {
  //     out = await _hit(lower);
  //     if ((out['data'] as List).isNotEmpty) return out;
  //   }
  //
  //   // 3) جرّب الأب لو متاح (زي صفحة Wedding بالموقع بتجيب Occasions)
  //   if (parentSlug != null && parentSlug.isNotEmpty) {
  //     out = await _hit(parentSlug);
  //     if ((out['data'] as List).isNotEmpty) return out;
  //   }
  //
  //   // النتيجة الفارغة
  //   return out;
  // }

  // -------------------- Colors & Stones (filter sources) --------------------
  // -------------------- Filters/Category --------------------
  Future<Map<String, dynamic>> getFilters(int? categoryId) async {
    String endpoint = '/api/v1/ecommerce/filters';
    if (categoryId != null) endpoint += '?category=$categoryId';

    try {
      final res = await get(endpoint);

      // أحيانًا السيرفر يرجّع { data: {...} } وأحيانًا يرجّع List
      // رجّع Map فقط، وإلا ارجع {} عشان الواجهة تتصرف.
      dynamic raw = res;
      if (res is Map && res['data'] != null) {
        raw = res['data'];
      }

      if (raw is Map<String, dynamic>) {
        return raw;
      } else {
        // لو ليسـت أو أي شكل تاني، ارجّع خريطة فاضية
        return <String, dynamic>{};
      }
    } catch (e) {
      debugPrint('getFilters error: $e');
      return <String, dynamic>{};
    }
  }

  Future<List<Map<String, dynamic>>> getColors() async {
    final res = await get('/api/colors'); // GET
    final list =
        (res is Map && res['data'] is List) ? res['data'] as List : const [];
    return list
        .whereType<Map<String, dynamic>>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<List<Map<String, dynamic>>> getStones() async {
    final res = await get('/api/stones'); // GET
    final list =
        (res is Map && res['data'] is List) ? res['data'] as List : const [];
    return list
        .whereType<Map<String, dynamic>>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }
}
