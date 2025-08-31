import 'dart:io';

import 'package:martfury/src/service/base_service.dart';

import 'endpoints.dart';

class ProfileService extends BaseService {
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

  Future<Map<String, dynamic>> getProfile() async {
    try {
      final response = await post(ApiPaths.getProfile, {}); // no body needed
      return _unwrap(response);
    } catch (e) {
      final msg = e.toString();
      if (msg.contains('Unauthorized')) {
        throw Exception('Session expired. Please sign in again.');
      }
      if (msg.contains('SocketException') || msg.contains('ClientException')) {
        throw Exception('No internet connection. Please check your network.');
      }
      if (msg.contains('Not Found')) {
        throw Exception('Profile not found.');
      }
      if (msg.contains('Server Error')) {
        throw Exception('Server error. Please try again later.');
      }
      throw Exception('Failed to load profile. Please try again.');
    }
  }

  Future<Map<String, dynamic>> updateProfile({
    String? fullName,
    String? password,
    String? email,
    String? phone,
    String? dob,
  }) async {
    try {
      final Map<String, Object> body = {};
      if (fullName != null && fullName.isNotEmpty) body['fullName'] = fullName;
      if (password != null && password.isNotEmpty) body['password'] = password;
      if (email != null && email.isNotEmpty) body['email'] = email;
      if (phone != null && phone.isNotEmpty) body['phone'] = phone;
      if (dob != null && dob.isNotEmpty) body['dob'] = dob;

      final response = await post(ApiPaths.updateMyProfile, body);
      return _unwrap(response);
    } catch (e) {
      // strip "Exception: "
      var msg = e.toString();
      if (msg.startsWith('Exception: ')) msg = msg.substring(11);
      throw Exception('Failed to update profile: $msg');
    }
  }

  /// Not available in your current API (keep stubbed / fail fast)
  Future<Map<String, dynamic>> updateAvatar(File avatarFile) async {
    throw Exception('Avatar upload endpoint is not available in this API.');
  }

  Future<Map<String, dynamic>> updateSettings({bool? biometricEnabled}) async {
    throw Exception('Settings update endpoint is not available in this API.');
  }

  Future<Map<String, dynamic>> updatePassword({
    required String currentPassword,
    required String newPassword,
    required String passwordConfirmation,
  }) async {
    throw Exception('Password update endpoint is not available in this API.');
  }
}
