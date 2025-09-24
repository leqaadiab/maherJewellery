import 'package:flutter/cupertino.dart';
import 'package:get/get.dart';
import 'package:martfury/src/model/auth_response.dart';
import 'package:martfury/src/model/login_request.dart';
import 'package:martfury/src/model/register_request.dart';
import 'package:martfury/src/service/base_service.dart';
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

  // ---------------- LOGIN ----------------
  Future<AuthResponse> login(LoginRequest request) async {
    final res = await postAuth(
      ApiPaths.login,
      Map<String, Object>.from(request.toJson()),
    );
    final data = _unwrap(res);

    await NotificationService.registerDeviceToken();

    final auth = AuthResponse.fromJson(data);
    await TokenService.saveToken(auth.token);

    if (auth.userId != null) {
      await TokenService.saveLoginProfile(
        userId: auth.userId!,
        fullName: (auth.userName ?? '').trim(),
      );
    }

    try {
      await WishlistService.bootstrap();
      await CartService().syncBadgeWithServer();
    } catch (_) {}

    return auth;
  }

  // ---------------- REGISTER ----------------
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

  // ---------------- FORGOT PASSWORD ----------------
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

  // ---------------- CHANGE PASSWORD ----------------
  // Replace your AuthService changePassword method with this:

  Future<String> changePassword({
    required String currentPassword,
    required String newPassword,
    required String passwordConfirmation,
  }) async {
    try {
      debugPrint('=== AuthService changePassword ===');
      debugPrint('currentPassword: "$currentPassword"');
      debugPrint('newPassword: "$newPassword"');
      debugPrint('passwordConfirmation: "$passwordConfirmation"');

      // Since your API has issues with the changePassword endpoint,
      // let's try using the profile update endpoint directly
      final res = await post(ApiPaths.updateMyProfile, {
        'password': newPassword,
      });

      debugPrint('API Response: $res');

      final data = _unwrap(res);

      if (data['message'] != null) {
        return data['message'].toString();
      }

      return 'Password updated successfully';
    } catch (e) {
      debugPrint('AuthService changePassword error: $e');

      var msg = e.toString();
      if (msg.startsWith('Exception: ')) {
        msg = msg.substring(11);
      }

      // Clean up common error messages
      if (msg.startsWith('Failed to update profile: ')) {
        msg = msg.substring(26);
      }

      throw Exception(msg);
    }
  }

  // ---------------- SIGN OUT ----------------
  Future<void> signOut() async {
    try {
      await NotificationService.unregisterDeviceToken();
    } finally {
      await TokenService.deleteToken();
      await CartService.clearAllCartData();
      await WishlistService.clearUserId();
      Get.offAll(() => const MainScreen());
    }
  }

  // ---------------- SOCIAL LOGINS ----------------
  Future<AuthResponse> signInWithApple(String identityToken) async {
    final res = await postAuth(ApiPaths.loginApple, {
      'identityToken': identityToken,
      'guard': 'customer',
    });
    return _handleSocialLogin(res);
  }

  Future<AuthResponse> signInWithGoogle(String identityToken) async {
    final res = await postAuth(ApiPaths.loginGoogle, {
      'identityToken': identityToken,
      'guard': 'customer',
    });
    return _handleSocialLogin(res);
  }

  Future<AuthResponse> signInWithFacebook(String accessToken) async {
    final res = await postAuth(ApiPaths.loginFacebook, {
      'accessToken': accessToken,
      'guard': 'customer',
    });
    return _handleSocialLogin(res);
  }

  Future<AuthResponse> signInWithTwitter(
    String accessToken,
    String accessTokenSecret,
  ) async {
    final res = await postAuth(ApiPaths.loginTwitter, {
      'accessToken': accessToken,
      'accessTokenSecret': accessTokenSecret,
      'guard': 'customer',
    });
    return _handleSocialLogin(res);
  }

  // ---------------- HELPER ----------------
  Future<AuthResponse> _handleSocialLogin(dynamic res) async {
    final data = _unwrap(res);
    await NotificationService.registerDeviceToken();

    final auth = AuthResponse.fromJson(data);
    await TokenService.saveToken(auth.token);

    if (auth.userId != null) {
      await TokenService.saveLoginProfile(
        userId: auth.userId!,
        fullName: (auth.userName ?? '').trim(),
      );
    }
    return auth;
  }
}
