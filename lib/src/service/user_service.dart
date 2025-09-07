// lib/src/service/user_service.dart
import 'package:martfury/src/service/base_service.dart';
import 'package:martfury/src/service/profile_service.dart';
import 'package:martfury/src/service/token_service.dart';

import 'endpoints.dart';

class UserService extends BaseService {
  int? _cachedUserId;
  final ProfileService _profileService = ProfileService();

  Future<Map<String, dynamic>> getCurrentUserProfile() async {
    try {
      final profile = await _profileService.getProfile();
      if (profile.isNotEmpty) {
        // Update token service with latest profile info
        final userId = profile['id'];
        final fullName = profile['fullName'] ?? profile['name'];

        if (userId != null && fullName != null) {
          await TokenService.saveLoginProfile(
            userId:
                userId is int ? userId : int.tryParse(userId.toString()) ?? 0,
            fullName: fullName.toString(),
          );
        }
        return profile;
      }
      return {};
    } catch (e) {
      // If profile fetch fails, fall back to token service
      return _getFallbackUserInfo();
    }
  }

  // Get user info with multiple fallback strategies
  Future<Map<String, dynamic>> getCurrentUserInfo() async {
    try {
      // 1. Try to get fresh profile from server
      final profile = await getCurrentUserProfile();
      if (profile.isNotEmpty) return profile;

      // 2. Fallback to token service stored info
      return await _getFallbackUserInfo();
    } catch (e) {
      return _getFallbackUserInfo();
    }
  }

  // Get fallback user info from TokenService
  Future<Map<String, dynamic>> _getFallbackUserInfo() async {
    final userId = await TokenService.getUserId();
    final userName = await TokenService.getUserFullName();

    return {
      'id': userId,
      'fullName': userName,
      // Add other fields you might need
    };
  }

  // Clear user info (on logout)
  Future<void> clearUserInfo() async {
    await TokenService.deleteToken();
  }

  Future<int> getMyId() async {
    if (_cachedUserId != null) return _cachedUserId!;
    final res = await get(ApiPaths.getProfile); // لازم Authorization
    final id = (res['data']?['id'] as num?)?.toInt();
    if (id == null) {
      throw Exception('لازم تسجيل دخول قبل استخدام المفضلة');
    }
    _cachedUserId = id;
    return id;
  }
}
