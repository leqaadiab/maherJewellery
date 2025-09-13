import 'package:get/get.dart';
import 'package:martfury/src/model/auth_response.dart';
import 'package:martfury/src/model/login_request.dart';
import 'package:martfury/src/model/register_request.dart';
import 'package:martfury/src/service/base_service.dart';
// ✅ إضافات مهمة
import 'package:martfury/src/service/cart_service.dart';
import 'package:martfury/src/service/notification_service.dart';
import 'package:martfury/src/service/token_service.dart';
import 'package:martfury/src/service/wishlist_service.dart';
import 'package:martfury/src/view/screen/main_screen.dart';

import 'endpoints.dart';

class AuthService extends BaseService {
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

  Future<AuthResponse> login(LoginRequest request) async {
    final res = await postAuth(
      ApiPaths.login,
      Map<String, Object>.from(request.toJson()),
    );
    final data = _unwrap(res);

    // سجّل الديفايس للتنبيهات
    await NotificationService.registerDeviceToken();

    // خزّن التوكن وبروفايل مبسط (إن وُجد)
    final auth = AuthResponse.fromJson(data);
    await TokenService.saveToken(auth.token);
    if (auth.userId != null && (auth.userName?.trim().isNotEmpty ?? false)) {
      await TokenService.saveLoginProfile(
        userId: auth.userId!,
        fullName: auth.userName!.trim(),
      );
    }

    // ✅ تهيئة الواجهات المعتمدة على الحساب
    try {
      await WishlistService.bootstrap(); // يحمّل IDs المفضلة للبادج
      await CartService().syncBadgeWithServer(); // يزامن عدّاد السلة الحقيقي
    } catch (_) {
      /* ignore */
    }

    return auth;
  }

  Future<AuthResponse> register(RegisterRequest request) async {
    try {
      final res = await postAuth(
        ApiPaths.signUp,
        Map<String, Object>.from(request.toJson()),
      );
      final data = _unwrap(res);
      await NotificationService.registerDeviceToken();
      return AuthResponse.fromJson(data);
    } catch (e) {
      var msg = e.toString();
      if (msg.startsWith('Exception: ')) msg = msg.substring(11);
      throw Exception(msg);
    }
  }

  Future<String> forgotPassword(String email) async {
    try {
      final res = await postAuth(ApiPaths.forgetPassword, {'email': email});
      if (res is Map && res['message'] != null) {
        return res['message'].toString();
      }
      if (res is Map && res['data'] is Map && res['data']['message'] != null) {
        return res['data']['message'].toString();
      }
      return 'Request sent';
    } catch (e) {
      var msg = e.toString();
      if (msg.startsWith('Exception: ')) msg = msg.substring(11);
      throw Exception(msg);
    }
  }

  Future<String> changePassword({
    required String currentPassword,
    required String newPassword,
    required String passwordConfirmation,
  }) async {
    try {
      final res = await postAuth(ApiPaths.changePassword, {
        'currentPassword': currentPassword,
        'password': newPassword,
        'password_confirmation': passwordConfirmation,
      });
      if (res is Map && res['message'] != null) {
        return res['message'].toString();
      }
      return 'Password updated';
    } catch (e) {
      var msg = e.toString();
      if (msg.startsWith('Exception: ')) msg = msg.substring(11);
      throw Exception(msg);
    }
  }

  Future<void> signOut() async {
    try {
      await NotificationService.unregisterDeviceToken();
    } finally {
      // ✅ امسح التوكن وبيانات السلة والمفضلة وصفّر البادجات
      await TokenService.deleteToken();
      await CartService.clearAllCartData(); // cart_id + cart_products + بث 0
      await WishlistService.clearUserId(); // يمسح userId المحلي للمفضلة (لو محفوظ)

      // ارجعي للهوم/الرئيسية
      Get.offAll(() => const MainScreen());
    }
  }

  Future<AuthResponse> signInWithApple(String identityToken) async {
    try {
      final res = await postAuth(ApiPaths.loginApple, {
        'identityToken': identityToken,
        'guard': 'customer',
      });
      final data = _unwrap(res);
      await NotificationService.registerDeviceToken();
      return AuthResponse.fromJson(data);
    } catch (e) {
      var msg = e.toString();
      if (msg.startsWith('Exception: ')) msg = msg.substring(11);
      throw Exception(msg);
    }
  }

  Future<AuthResponse> signInWithGoogle(String identityToken) async {
    try {
      final res = await postAuth(ApiPaths.loginGoogle, {
        'identityToken': identityToken,
        'guard': 'customer',
      });
      final data = _unwrap(res);
      await NotificationService.registerDeviceToken();
      return AuthResponse.fromJson(data);
    } catch (e) {
      var msg = e.toString();
      if (msg.startsWith('Exception: ')) msg = msg.substring(11);
      throw Exception(msg);
    }
  }

  Future<AuthResponse> signInWithFacebook(String accessToken) async {
    try {
      final res = await postAuth(ApiPaths.loginFacebook, {
        'accessToken': accessToken,
        'guard': 'customer',
      });
      final data = _unwrap(res);
      await NotificationService.registerDeviceToken();
      return AuthResponse.fromJson(data);
    } catch (e) {
      var msg = e.toString();
      if (msg.startsWith('Exception: ')) msg = msg.substring(11);
      throw Exception(msg);
    }
  }

  Future<AuthResponse> signInWithTwitter(
    String accessToken,
    String accessTokenSecret,
  ) async {
    try {
      final res = await postAuth(ApiPaths.loginTwitter, {
        'accessToken': accessToken,
        'accessTokenSecret': accessTokenSecret,
        'guard': 'customer',
      });
      final data = _unwrap(res);
      await NotificationService.registerDeviceToken();
      return AuthResponse.fromJson(data);
    } catch (e) {
      var msg = e.toString();
      if (msg.startsWith('Exception: ')) msg = msg.substring(11);
      throw Exception(msg);
    }
  }
}
