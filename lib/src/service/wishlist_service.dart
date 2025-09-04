import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:martfury/src/service/base_service.dart';
import 'package:martfury/src/service/endpoints.dart';
import 'package:martfury/src/service/profile_service.dart';
import 'package:martfury/src/service/token_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class WishlistService extends BaseService {
  static const String _kUserIdKey = 'wishlist_user_id';
  static const String _kApiUrlKey = 'wishlist_last_api_url';
  static const String _kCountKey = 'wishlist_count';

  static int? _memUserId;
  static final StreamController<int> _countCtrl =
      StreamController<int>.broadcast();
  static Stream<int> get wishlistCountStream => _countCtrl.stream;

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
        return userId;
      }
    } catch (e) {
      if (kDebugMode) {
        print('Failed to get user ID: $e');
      }
    }

    return null;
  }

  static Future<int?> _getUserIdFromProfile() async {
    try {
      final profile = await ProfileService().getProfile();
      return _extractUserId(profile);
    } catch (e) {
      if (kDebugMode) {
        print('Failed to get user ID from profile: $e');
      }
      return null;
    }
  }

  static Future<int?> _getUserIdFromToken() async {
    try {
      final token = await TokenService.getToken();
      if (token != null) {
        return _extractUserIdFromToken(token);
      }
    } catch (e) {
      if (kDebugMode) {
        print('Failed to get user ID from token: $e');
      }
    }
    return null;
  }

  static int? _extractUserId(dynamic data) {
    if (data is! Map<String, dynamic>) return null;

    const keys = ['id', 'userId', 'usersId', 'user_id'];

    for (final key in keys) {
      final value = data[key];
      if (value != null) {
        if (value is int) return value;
        if (value is String) return int.tryParse(value);
      }
    }

    // Check nested objects
    if (data['user'] is Map<String, dynamic>) {
      final userId = _extractUserId(data['user']);
      if (userId != null) return userId;
    }

    if (data['data'] is Map<String, dynamic>) {
      final userId = _extractUserId(data['data']);
      if (userId != null) return userId;
    }

    return null;
  }

  static int? _extractUserIdFromToken(String token) {
    try {
      final parts = token.split('.');
      if (parts.length < 2) return null;

      final normalized = base64.normalize(parts[1]);
      final payload = json.decode(utf8.decode(base64.decode(normalized)));

      return _extractUserId(payload);
    } catch (e) {
      if (kDebugMode) {
        print('Failed to extract user ID from token: $e');
      }
      return null;
    }
  }

  // ==================== API Operations ====================
  Future<Map<String, dynamic>> getWishlist() async {
    try {
      final response = await get(ApiPaths.wishlist);
      return _normalizeWishlistResponse(response);
    } catch (e) {
      if (kDebugMode) {
        print('Error fetching wishlist: $e');
      }
      return {'items': [], 'error': e.toString()};
    }
  }

  Future<Map<String, dynamic>> addToWishlist(int productId) async {
    try {
      final userId = await _getUserId();
      if (userId == null) {
        throw Exception('User not authenticated');
      }

      final response = await post(ApiPaths.wishlist, {
        'usersId': userId,
        'productsId': productId,
      });

      await getWishlistCount();
      return _normalizeResponse(response);
    } catch (e) {
      if (kDebugMode) {
        print('Error adding to wishlist: $e');
      }
      rethrow;
    }
  }

  Future<bool> removeFromWishlistByProductId(int productId) async {
    try {
      final wishlist = await getWishlist();
      final items = wishlist['items'] as List<dynamic>? ?? [];

      for (final item in items) {
        final productData =
            item['productsId'] is Map ? item['productsId'] : item;
        final dynamic itemProductId = productData['id'];

        // Safely compare product IDs
        int? actualProductId;
        if (itemProductId is int) {
          actualProductId = itemProductId;
        } else if (itemProductId is String) {
          actualProductId = int.tryParse(itemProductId);
        }

        if (actualProductId == productId) {
          final dynamic wishlistItemId = item['id'];
          if (wishlistItemId != null) {
            int? actualWishlistId;
            if (wishlistItemId is int) {
              actualWishlistId = wishlistItemId;
            } else if (wishlistItemId is String) {
              actualWishlistId = int.tryParse(wishlistItemId);
            }

            if (actualWishlistId != null) {
              return await removeFromWishlist(actualWishlistId);
            }
          }
        }
      }

      return false; // Item not found in wishlist
    } catch (e) {
      if (kDebugMode) {
        print('Error removing from wishlist by product ID: $e');
      }
      rethrow;
    }
  }

  Future<bool> removeFromWishlist(int wishlistItemId) async {
    try {
      await delete('${ApiPaths.wishlist}/$wishlistItemId');
      await getWishlistCount();
      return true;
    } catch (e) {
      if (kDebugMode) {
        print('Error removing from wishlist: $e');
      }
      return false;
    }
  }

  int? _parseProductId(dynamic id) {
    if (id == null) return null;
    if (id is int) return id;
    if (id is String) return int.tryParse(id);
    return null;
  }

  static Future<int> getWishlistCount() async {
    try {
      final wishlistService = WishlistService();
      final response = await wishlistService.getWishlist();
      final items = response['items'] as List<dynamic>? ?? [];
      final count = items.length;

      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_kCountKey, count);
      _countCtrl.add(count);

      return count;
    } catch (e) {
      if (kDebugMode) {
        print('Error getting wishlist count: $e');
      }
      return 0;
    }
  }

  // ==================== Response Normalization ====================
  Map<String, dynamic> _normalizeWishlistResponse(dynamic response) {
    if (response is! Map<String, dynamic>) return {'items': []};

    if (response.containsKey('data') && response['data'] is List) {
      return {'items': response['data']};
    }

    if (response.containsKey('items')) {
      return response;
    }

    if (response.containsKey('rows')) {
      return {'items': response['rows']};
    }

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
