import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'base_service.dart';
import 'endpoints.dart';

/// استثناء واضح تستخدمه الـ UI لتوجيه المستخدم لتسجيل الدخول
class AuthRequiredException implements Exception {
  final String message;
  const AuthRequiredException([this.message = 'login_required']);
  @override
  String toString() => 'AuthRequiredException: $message';
}

class CartService extends BaseService {
  // ======== Local badge storage (keep existing behavior) ========
  static const String _kCartProductsKey = 'cart_products';
  static const String _kCartIdKey = 'cart_id';

  static final StreamController<int> _cartCountController =
      StreamController<int>.broadcast();
  static Stream<int> get cartCountStream => _cartCountController.stream;

  // ======== Helpers ========
  Future<bool> _isGuest() async => !(await BaseService.hasToken());

  Future<void> _writeCachedCartId(int id) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kCartIdKey, id);
  }

  Future<void> _clearCachedCartId() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kCartIdKey);
  }

  Future<int?> getCurrentCartId() async {
    // جرّب الكاش الأول
    final prefs = await SharedPreferences.getInstance();
    if (prefs.containsKey(_kCartIdKey)) {
      final id = prefs.getInt(_kCartIdKey);
      if (id != null && id > 0) return id;
    }
    // لو مش موجود، اسحب كرتي من السيرفر (وبيتكاش تلقائياً)
    final raw = await _getMyCartRaw();
    final id = raw?['id'];
    if (id is int) return id;
    return int.tryParse('$id');
  }

  Future<Map<String, dynamic>?> _getMyCartRaw() async {
    if (await _isGuest()) return null;

    final res = await get(ApiPaths.getMyCart);

    if (res is Map && res['data'] is Map) {
      final data = Map<String, dynamic>.from(res['data']);
      final id = data['id'];
      if (id is int && id > 0) {
        await _writeCachedCartId(id);
      } else if (id is String) {
        final parsed = int.tryParse(id);
        if (parsed != null && parsed > 0) await _writeCachedCartId(parsed);
      }
      return data;
    }
    if (res is Map && res['id'] != null) {
      final data = Map<String, dynamic>.from(res);
      final id = data['id'];
      if (id is int && id > 0) await _writeCachedCartId(id);
      return data;
    }
    return null;
  }

  /// Public: light summary for totals/badges
  Future<Map<String, dynamic>?> getMyCartSummary() => _getMyCartRaw();

  /// Public: items array ready for UI
  /// - لو ضيف: بيرجع قائمة فاضية.
  Future<List<Map<String, dynamic>>> getMyCartItemsForUi() async {
    final cart = await _getMyCartRaw();
    final raw = (cart?['cartItemsList'] as List?) ?? const [];
    return raw
        .map<Map<String, dynamic>>((e) => Map<String, dynamic>.from(e as Map))
        .toList();
  }

  /// Badge sync with server (use after add/remove/update)
  /// - لو ضيف: يقرأ العدّاد من التخزين المحلي فقط.
  Future<void> syncBadgeWithServer() async {
    try {
      if (await _isGuest()) {
        final products = await getCartProducts();
        _cartCountController.add(products.length);
        return;
      }
      final cart = await _getMyCartRaw();
      final items = (cart?['cartItemsList'] as List?) ?? const [];
      _cartCountController.add(items.length);
    } catch (_) {
      /* ignore */
    }
  }

  // ======== ADD / SET QUANTITY (EXACT) / REMOVE ========

  /// POST /api/carts  { productsId, quantity }
  /// - لو ضيف: يرمى AuthRequiredException عشان UI يودّي المستخدم للّوجين.
  Future<Map<String, dynamic>> addToCart({
    required int productId,
    required int quantity,
  }) async {
    if (await _isGuest()) {
      throw const AuthRequiredException();
    }

    final int qty = quantity == 0 ? 1 : quantity; // backend doesn’t like 0

    Future<Map<String, dynamic>> _post() async {
      final payload = <String, dynamic>{
        'productsId': productId,
        'quantity': qty,
      };
      if (kDebugMode) debugPrint('[Cart] addToCart -> $payload');
      final res = await post(ApiPaths.carts, payload);
      if (kDebugMode) debugPrint('[Cart] addToCart <- $res');
      return Map<String, dynamic>.from(res is Map ? res : {});
    }

    try {
      var res = await _post();

      final msg =
          (res['data'] ?? res['message'] ?? res['error'])?.toString() ?? '';

      // معالجة حالات متقطعة لو السيرفر رجّع ستيت غريبة
      final shouldRetry =
          res['returnStatus'] != true &&
          (msg.toLowerCase().contains('cart not found') ||
              msg.toLowerCase().contains("unknown column 'nan'") ||
              msg.toLowerCase().contains('nan in'));
      if (shouldRetry) {
        if (kDebugMode) {
          debugPrint('[Cart] retrying addToCart after clearing stale cart id…');
        }
        await _clearCachedCartId();
        res = await _post();
      }

      if (res['returnStatus'] == true) {
        await addProductToCart(productId.toString()); // local badge
        await syncBadgeWithServer(); // reflect real count
        return res;
      }

      throw Exception(msg.isNotEmpty ? msg : 'Failed to add item to cart');
    } catch (e) {
      if (kDebugMode) debugPrint('[Cart] ERROR addToCart: $e');
      rethrow;
    }
  }

  /// Set exact quantity for a cart row باستخدام دلتا على POST /api/carts
  /// - لو ضيف: AuthRequiredException
  Future<void> setCartItemQuantityExact({
    required int cartItemId,
    required int productId,
    required int currentQty,
    required int newQty,
  }) async {
    if (await _isGuest()) {
      throw const AuthRequiredException();
    }

    if (newQty < 0) newQty = 0;
    if (newQty == currentQty) return;

    try {
      if (newQty == 0) {
        await removeCartItem(cartItemId);
        await syncBadgeWithServer();
        return;
      }

      if (newQty > currentQty) {
        final delta = newQty - currentQty;
        await addToCart(productId: productId, quantity: delta);
        await syncBadgeWithServer();
        return;
      }

      // decrease
      final delta = newQty - currentQty; // negative
      try {
        await addToCart(productId: productId, quantity: delta);
        await syncBadgeWithServer();
        return;
      } catch (_) {
        // fallback لو السيرفر ما يقبلش سالب
        await removeCartItem(cartItemId);
        if (newQty > 0) {
          await addToCart(productId: productId, quantity: newQty);
        }
        await syncBadgeWithServer();
      }
    } catch (e) {
      throw Exception('Failed to set quantity: $e');
    }
  }

  /// Legacy PUT /api/cartItems/{id}
  /// - لو ضيف: AuthRequiredException
  Future<Map<String, dynamic>> updateCartItem({
    required int cartItemId,
    required int quantity, // desired new quantity
    int? productIdForFallback, // needed for fallback
    int? currentQtyForFallback, // needed for fallback
  }) async {
    if (await _isGuest()) {
      throw const AuthRequiredException();
    }

    try {
      final payload = <String, dynamic>{'quantity': quantity};
      if (kDebugMode) debugPrint('[Cart] updateCartItem -> $payload');

      try {
        final res = await put('${ApiPaths.cartItems}/$cartItemId', payload);
        if (kDebugMode) debugPrint('[Cart] updateCartItem <- $res');
        await syncBadgeWithServer();
        return Map<String, dynamic>.from(res is Map ? res : {});
      } catch (e) {
        final msg = e.toString().toLowerCase();
        final notFound = msg.contains('not found') || msg.contains('404');

        if (notFound &&
            productIdForFallback != null &&
            currentQtyForFallback != null) {
          await setCartItemQuantityExact(
            cartItemId: cartItemId,
            productId: productIdForFallback,
            currentQty: currentQtyForFallback,
            newQty: quantity,
          );
          await syncBadgeWithServer();
          return {'returnStatus': true};
        }
        rethrow;
      }
    } catch (e) {
      if (kDebugMode) debugPrint('[Cart] ERROR updateCartItem: $e');
      throw Exception('Failed to update cart item: $e');
    }
  }

  /// DELETE /api/cartItems/{id}
  /// - لو ضيف: AuthRequiredException
  Future<void> removeCartItem(int cartItemId) async {
    if (await _isGuest()) {
      throw const AuthRequiredException();
    }

    try {
      await delete(
        '${ApiPaths.cartItems}/$cartItemId',
      ).timeout(const Duration(seconds: 8));
      await syncBadgeWithServer();
    } on TimeoutException {
      // Verify if actually removed
      final items = await getMyCartItemsForUi();
      final stillThere = items.any((e) => e['id'].toString() == '$cartItemId');
      if (!stillThere) {
        await syncBadgeWithServer();
        return;
      }
      throw Exception('Request timed out and item still exists');
    } catch (e) {
      throw Exception('Failed to remove item from cart: $e');
    }
  }

  // ======== Listing helpers used by the cart screen ========
  /// - لو ضيف: يرجّع فاضي (بدون API)
  Future<List<dynamic>> getCartItems() async {
    try {
      if (await _isGuest()) return const [];
      final items = await getMyCartItemsForUi();
      if (kDebugMode) {
        debugPrint('[Cart] getCartItems <- {data: $items, returnStatus: true}');
      }
      return items;
    } catch (e) {
      throw Exception('Failed to get cart items: $e');
    }
  }

  double calculateTotal(List<dynamic> cartItems) {
    double total = 0;
    for (final item in cartItems) {
      if (item is Map && item['total'] != null) {
        total += double.tryParse(item['total'].toString()) ?? 0.0;
      }
    }
    return total;
  }

  int calculateItemCount(List<dynamic> cartItems) => cartItems.length;

  // ======== Local (static) – keep your existing UI badge calls ========
  static Future<List<String>> getCartProducts() async {
    final prefs = await SharedPreferences.getInstance();
    final productsJson = prefs.getString(_kCartProductsKey);
    if (productsJson == null) return [];
    try {
      final List<dynamic> products = jsonDecode(productsJson);
      return products.map((e) => e.toString()).toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> _saveCartProducts(List<String> products) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kCartProductsKey, jsonEncode(products));
    _cartCountController.add(products.length);
  }

  static Future<int> getCartCount() async {
    final products = await getCartProducts();
    _cartCountController.add(products.length);
    return products.length;
  }

  static Future<void> addProductToCart(String productId) async {
    final products = await getCartProducts();
    if (!products.contains(productId)) {
      products.add(productId);
      await _saveCartProducts(products);
    }
  }

  static Future<void> removeProductFromCart(String productId) async {
    final products = await getCartProducts();
    products.remove(productId);
    await _saveCartProducts(products);
  }

  static Future<void> clearCartProducts() async {
    await _saveCartProducts([]);
  }

  /// Call this on sign-out or after 401s.
  static Future<void> clearAllCartData() async {
    await clearCartProducts();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kCartIdKey);
    _cartCountController.add(0);
  }

  // ================== Checkout (PUT /api/carts) ==================
  Future<Map<String, dynamic>> placeOrder({
    required String paymentMethod,
    required int shippingMethodsId,
    required double shippingPrice,
    required bool giftPackaging,
    required int addressesId,
    double tamaraFee = 0,
    bool done = true,
  }) async {
    if (await _isGuest()) throw const AuthRequiredException();

    final payload = <String, dynamic>{
      "paymentMethod": paymentMethod,
      "shippingMethodsId": shippingMethodsId,
      "shippingPrice": shippingPrice,
      "tamaraFee": tamaraFee,
      "giftPackaging": giftPackaging,
      "done": done,
      "addressesId": addressesId,
    };

    final res = await put(ApiPaths.carts, payload);
    final map = Map<String, dynamic>.from(res is Map ? res : {"data": res});

    if (done) {
      await clearCartProducts();
      await _clearCachedCartId();
      _cartCountController.add(0);
    }

    return map;
  }

  /// GET /api/carts/{id} (لو حبيتي تعرضي ملخص الطلب بعد التنفيذ)
  Future<Map?> getCartById(int id) async {
    if (await _isGuest()) return null;
    final res = await get(ApiPaths.cartById(id));
    if (res is Map) return res;
    return {"data": res};
  }
}
