import 'dart:async';
import 'dart:convert';

import 'package:martfury/src/service/base_service.dart';
import 'package:martfury/src/service/profile_service.dart';
import 'package:martfury/src/service/token_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class WishlistService extends BaseService {
  // ====== API paths ======
  static const String _wishlistBase = '/api/wishlist';
  static const String _wishlistSearch = '/api/wishlist/search';
  static const String _wishlistFindOne = '/api/wishlist/findOne';

  // ====== Local storage keys ======
  static const String _kUserIdKey = 'wishlist_user_id';
  static const String _kApiUrlKey = 'wishlist_last_api_url';
  static const String _kCountKey = 'wishlist_count';

  // in-memory cache
  static int? _memUserId;

  /// Clear cached userId if API base URL changed (to avoid mixing envs).
  static Future<void> checkAndClearWishlistOnApiChange() async {
    final prefs = await SharedPreferences.getInstance();
    final last = prefs.getString(_kApiUrlKey);
    final current = BaseService.baseUrl;
    if (last != null && last != current) {
      await prefs.remove(_kUserIdKey);
      await prefs.remove(_kCountKey);
      _memUserId = null;
    }
    await prefs.setString(_kApiUrlKey, current);
  }

  static Future<void> cacheUserIdFromProfile() async {
    final id = await _fetchUserIdFromProfile();
    if (id != null) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_kUserIdKey, id);
      _memUserId = id;
    }
  }

  static StreamController<int> _countCtrl = StreamController<int>.broadcast();
  static Stream<int> get wishlistCountStream => _countCtrl.stream;

  static Future<int> _resolveUserId({bool forceRefresh = false}) async {
    if (!forceRefresh && _memUserId != null) return _memUserId!;

    final prefs = await SharedPreferences.getInstance();

    if (!forceRefresh && prefs.containsKey(_kUserIdKey)) {
      final v = prefs.getInt(_kUserIdKey);
      if (v != null && v > 0) {
        _memUserId = v;
        return v;
      }
    }

    // Try extract from JWT if present
    final token = await TokenService.getToken();
    if (token != null && token.isNotEmpty) {
      final fromJwt = _tryUserIdFromJwt(token);
      if (fromJwt != null && fromJwt > 0) {
        await prefs.setInt(_kUserIdKey, fromJwt);
        _memUserId = fromJwt;
        return fromJwt;
      }
    }

    final fromProfile = await _fetchUserIdFromProfile();
    if (fromProfile != null && fromProfile > 0) {
      await prefs.setInt(_kUserIdKey, fromProfile);
      _memUserId = fromProfile;
      return fromProfile;
    }

    throw Exception('Could not resolve userId');
  }

  static int? _tryParseInt(dynamic v) {
    if (v == null) return null;
    if (v is int) return v;
    if (v is num) return v.toInt();
    final s = v.toString();
    return int.tryParse(s);
  }

  static int? _tryUserIdFromJwt(String jwt) {
    try {
      final parts = jwt.split('.');
      if (parts.length < 2) return null;
      String normalized = base64.normalize(parts[1]);
      final payloadMap = json.decode(utf8.decode(base64.decode(normalized)));

      // try common keys
      final keys = ['id', 'userId', 'usersId', 'sub', 'uid'];
      for (final k in keys) {
        if (payloadMap[k] != null) {
          final v = _tryParseInt(payloadMap[k]);
          if (v != null && v > 0) return v;
        }
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  static Future<int?> _fetchUserIdFromProfile() async {
    try {
      final profile = await ProfileService().getProfile();
      // accept multiple shapes
      final id =
          _tryParseInt(profile['id']) ??
          _tryParseInt(profile['userId']) ??
          _tryParseInt(profile['usersId']) ??
          (profile['user'] is Map
              ? _tryParseInt((profile['user'] as Map)['id'])
              : null) ??
          (profile['data'] is Map
              ? _tryParseInt((profile['data'] as Map)['id'])
              : null);
      return id;
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>> createWishlist(String productId) async {
    // must be logged in
    final token = await TokenService.getToken();
    if (token == null || token.isEmpty) {
      throw Exception('You must be logged in to use wishlist.');
    }

    final uid = await _resolveUserId();
    final pid = _tryParseInt(productId);
    if (uid == null || pid == null) {
      throw Exception('Could not resolve userId/productId');
    }

    final res = await post(_wishlistBase, {'usersId': uid, 'productsId': pid});
    return _unwrap(res);
  }

  Future<void> removeFromWishlist(String productId) async {
    final token = await TokenService.getToken();
    if (token == null || token.isEmpty) {
      throw Exception('You must be logged in to use wishlist.');
    }

    final uid = await _resolveUserId();
    final pid = _tryParseInt(productId);
    if (uid == null || pid == null) {
      throw Exception('Could not resolve userId/productId');
    }

    final found = await post(_wishlistFindOne, {
      'usersId': uid,
      'productsId': pid,
    });

    final row =
        (found is Map && found['data'] is Map)
            ? found['data'] as Map
            : (found is Map ? found : <String, dynamic>{});

    final rowId = _tryParseInt(row['id']) ?? _tryParseInt(found['id']);
    if (rowId == null) {
      // nothing to delete -> treat as success
      return;
    }

    await delete('$_wishlistBase/$rowId', {});
  }

  Future<Map<String, dynamic>> getWishlist() async {
    final token = await TokenService.getToken();
    if (token == null || token.isEmpty) {
      // not logged -> empty list
      return {'items': []};
    }

    final uid = await _resolveUserId();
    final res = await post(_wishlistSearch, {'usersId': uid});

    final data = _unwrap(res);

    // Normalize to { items: [...] } for the app
    if (data['items'] is List) {
      return {'items': data['items']};
    }
    if (data['rows'] is List) {
      return {'items': data['rows']};
    }
    if (data is Map && data.isNotEmpty) {
      return {
        'items': [data],
      };
    }
    return {'items': []};
  }

  /// Count (uses search and caches a bit).
  static Future<int> getWishlistCount() async {
    try {
      final token = await TokenService.getToken();
      if (token == null || token.isEmpty) return 0;

      final uid = await _resolveUserId();
      final svc = WishlistService();
      final res = await svc.post(_wishlistSearch, {'usersId': uid});
      final data = svc._unwrap(res);

      int count = 0;
      if (data['count'] is int) {
        count = data['count'] as int;
      } else if (data['items'] is List) {
        count = (data['items'] as List).length;
      } else if (data['rows'] is List) {
        count = (data['rows'] as List).length;
      }

      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_kCountKey, count);
      _countCtrl.add(count);
      return count;
    } catch (_) {
      return 0;
    }
  }

  // ====== utils ======
  Map<String, dynamic> _unwrap(dynamic res) {
    if (res is Map<String, dynamic>) {
      if (res['data'] is Map<String, dynamic>) {
        return Map<String, dynamic>.from(res['data']);
      }
      if (res['result'] is Map<String, dynamic>) {
        return Map<String, dynamic>.from(res['result']);
      }
      return res;
    }
    return {'data': res};
  }
}
