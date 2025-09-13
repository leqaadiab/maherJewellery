import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:martfury/src/service/base_service.dart';
import 'package:martfury/src/service/endpoints.dart';
import 'package:martfury/src/service/profile_service.dart';
import 'package:martfury/src/service/token_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class WishlistService extends BaseService {
  // --------- مفاتيح التخزين ----------
  static const String _kUserIdKey = 'wishlist_user_id';
  static const String _kApiUrlKey = 'wishlist_last_api_url';
  static const String _kCountKey = 'wishlist_count';

  // --------- كاش/ذاكرة ----------
  static int? _memUserId;
  static final Set<int> _ids = <int>{}; // 👈 كل الـ productId في المفضلة
  static bool _bootstrapped = false;

  // بثّ التغييرات
  static final StreamController<Set<int>> _idsCtrl =
      StreamController<Set<int>>.broadcast();
  static final StreamController<int> _countCtrl =
      StreamController<int>.broadcast();

  static Stream<Set<int>> get changes => _idsCtrl.stream;
  static Stream<int> get wishlistCountStream => _countCtrl.stream;

  // --------- bootstrap ----------
  static Future<void> checkAndClearWishlistOnApiChange() async {
    final prefs = await SharedPreferences.getInstance();
    final last = prefs.getString(_kApiUrlKey);
    final current = BaseService.baseUrl;
    if (last != null && last != current) {
      await prefs.remove(_kUserIdKey);
      await prefs.remove(_kCountKey);
      _memUserId = null;
      _ids.clear();
      _bootstrapped = false;
      _idsCtrl.add(Set.of(_ids));
      _countCtrl.add(0);
    }
    await prefs.setString(_kApiUrlKey, current);
  }

  static Future<void> bootstrap() async {
    if (_bootstrapped) return;
    try {
      // لو مفيش توكن، سيّب القايمة فاضية وخلاص
      if (!await BaseService.hasToken()) {
        _bootstrapped = true;
        _idsCtrl.add(Set.of(_ids));
        _countCtrl.add(_ids.length);
        final prefs = await SharedPreferences.getInstance();
        await prefs.setInt(_kCountKey, _ids.length);
        return;
      }

      final service = WishlistService();
      final res = await service.getWishlist();
      final items = (res['items'] as List?) ?? const [];
      _ids
        ..clear()
        ..addAll(items.map((e) => _extractProductId(e)).whereType<int>());
      _idsCtrl.add(Set.of(_ids));
      _countCtrl.add(_ids.length);

      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_kCountKey, _ids.length);

      _bootstrapped = true;
    } catch (_) {
      _bootstrapped = true; // متسكتش الاب
    }
  }

  static bool isWishlisted(int productId) => _ids.contains(productId);

  // --------- user id ----------
  static Future<int?> _getUserId() async {
    if (_memUserId != null) return _memUserId;
    final prefs = await SharedPreferences.getInstance();
    if (prefs.containsKey(_kUserIdKey)) {
      _memUserId = prefs.getInt(_kUserIdKey);
      return _memUserId;
    }
    try {
      final userId =
          await _getUserIdFromProfile() ?? await _getUserIdFromToken();
      if (userId != null) {
        _memUserId = userId;
        await prefs.setInt(_kUserIdKey, userId);
      }
      return _memUserId;
    } catch (_) {
      return null;
    }
  }

  static Future<int?> _getUserIdFromProfile() async {
    try {
      final profile = await ProfileService().getProfile();
      return _extractUserId(profile);
    } catch (_) {
      return null;
    }
  }

  static Future<int?> _getUserIdFromToken() async {
    try {
      final token = await TokenService.getToken();
      if (token != null) return _extractUserIdFromToken(token);
    } catch (_) {}
    return null;
  }

  static int? _extractUserId(dynamic data) {
    if (data is! Map<String, dynamic>) return null;
    const keys = ['id', 'userId', 'usersId', 'user_id'];
    for (final k in keys) {
      final v = data[k];
      if (v is int) return v;
      if (v is String) return int.tryParse(v);
    }
    if (data['user'] is Map<String, dynamic>) {
      final v = _extractUserId(data['user']);
      if (v != null) return v;
    }
    if (data['data'] is Map<String, dynamic>) {
      final v = _extractUserId(data['data']);
      if (v != null) return v;
    }
    return null;
  }

  static int? _extractUserIdFromToken(String token) {
    try {
      final parts = token.split('.');
      if (parts.length < 2) return null;
      final normalized = base64.normalize(parts[1]);
      final payload =
          json.decode(utf8.decode(base64.decode(normalized)))
              as Map<String, dynamic>;
      return _extractUserId(payload);
    } catch (_) {
      return null;
    }
  }

  // --------- API ----------
  Future<Map<String, dynamic>> getWishlist() async {
    try {
      // لو ضيف: ارجع فاضي من غير ضرب API محمية
      if (!await BaseService.hasToken()) {
        return {'items': []};
      }
      final response = await get(ApiPaths.wishlist);
      return _normalizeWishlistResponse(response);
    } catch (e) {
      if (kDebugMode) print('Error fetching wishlist: $e');
      return {'items': [], 'error': e.toString()};
    }
  }

  Future<Map<String, dynamic>> addToWishlist(int productId) async {
    final userId = await _getUserId();
    if (userId == null) throw Exception('User not authenticated');

    final response = await post(ApiPaths.wishlist, {
      'usersId': userId,
      'productsId': productId,
    });

    // حدّث الكاش والبث
    _ids.add(productId);
    _idsCtrl.add(Set.of(_ids));
    _countCtrl.add(_ids.length);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kCountKey, _ids.length);

    return _normalizeResponse(response);
  }

  Future<bool> removeFromWishlist(int wishlistItemId, {int? productId}) async {
    await delete('${ApiPaths.wishlist}/$wishlistItemId');

    // لو وصلنا productId نحدّث الكاش بسرعة
    if (productId != null) _ids.remove(productId);
    _idsCtrl.add(Set.of(_ids));
    _countCtrl.add(_ids.length);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kCountKey, _ids.length);

    return true;
  }

  Future<bool> removeFromWishlistByProductId(int productId) async {
    final wishlist = await getWishlist();
    final items = (wishlist['items'] as List?) ?? const [];
    for (final it in items) {
      final pid = _extractProductId(it);
      if (pid == productId) {
        final wid = _extractWishlistItemId(it);
        if (wid != null) {
          return await removeFromWishlist(wid, productId: productId);
        }
      }
    }
    return false;
  }

  static Future<int> getWishlistCount() async {
    try {
      // لو ما فيش توكن → صفر فوراً
      if (!await BaseService.hasToken()) {
        _countCtrl.add(0);
        final prefs = await SharedPreferences.getInstance();
        await prefs.setInt(_kCountKey, 0);
        return 0;
      }

      // طالما عندنا bootstrap/كاش، ارجعه بسرعة
      if (_bootstrapped) return _ids.length;

      final service = WishlistService();
      final response = await service.getWishlist();
      final items = (response['items'] as List?) ?? const [];
      final count = items.length;

      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_kCountKey, count);
      _countCtrl.add(count);
      return count;
    } catch (_) {
      return 0;
    }
  }

  // --------- Helpers ----------
  static int? _extractWishlistItemId(dynamic item) {
    if (item is Map<String, dynamic>) {
      final v = item['id'];
      if (v is int) return v;
      if (v is String) return int.tryParse(v);
    }
    return null;
  }

  static int? _extractProductId(dynamic item) {
    if (item is! Map<String, dynamic>) return null;
    final obj =
        item['productsId'] is Map
            ? item['productsId'] as Map<String, dynamic>
            : item;
    final v = obj['id'];
    if (v is int) return v;
    if (v is String) return int.tryParse(v);
    return null;
  }

  Map<String, dynamic> _normalizeWishlistResponse(dynamic response) {
    if (response is! Map<String, dynamic>) return {'items': []};
    if (response.containsKey('data') && response['data'] is List) {
      return {'items': response['data']};
    }
    if (response.containsKey('items')) return response;
    if (response.containsKey('rows')) return {'items': response['rows']};
    return {'items': []};
  }

  Map<String, dynamic> _normalizeResponse(dynamic response) {
    if (response is! Map<String, dynamic>) return {'items': []};
    if (response.containsKey('data')) {
      final data = response['data'];
      if (data is Map) return Map<String, dynamic>.from(data);
      if (data is List) return {'items': data};
    }
    if (response.containsKey('items')) return response;
    if (response.containsKey('rows')) return {'items': response['rows']};
    return response;
  }

  static Future<void> clearUserId() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kUserIdKey);
    _memUserId = null;
  }
}
