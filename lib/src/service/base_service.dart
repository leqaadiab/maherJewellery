import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:martfury/core/app_config.dart';
import 'package:martfury/src/service/currency_service.dart';
import 'package:martfury/src/service/http_client_factory.dart';
import 'package:martfury/src/service/language_service.dart';
import 'package:martfury/src/service/token_service.dart';
import 'package:martfury/src/view/screen/maintenance_screen.dart';
import 'package:martfury/src/view/screen/server_error_screen.dart';
import 'package:martfury/src/view/screen/start_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class BaseService {
  static String get baseUrl => AppConfig.apiBaseUrl;

  static Future<bool> hasToken() async {
    final t = await TokenService.getToken();
    return t != null && t.isNotEmpty;
  }

  final http.Client _client = HttpClientFactory.create();

  Future<Map<String, String>> _getHeaders({bool includeAuth = true}) async {
    final prefs = await SharedPreferences.getInstance();
    final currency = json.decode(
      prefs.getString(CurrencyService.selectedCurrencyKey) ?? '{}',
    );
    final language = json.decode(
      prefs.getString(LanguageService.selectedLanguageKey) ?? '{}',
    );

    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      'Connection': 'close',
      'Accept-Encoding': 'identity',
      'X-CURRENCY': (currency?['title'] ?? '').toString(),
      'X-LANGUAGE': (language?['lang_locale'] ?? '').toString(),
      'X-API-KEY': AppConfig.apiKey,
    };

    if (includeAuth) {
      final token = await TokenService.getToken();
      if (token != null && token.isNotEmpty) {
        headers['Authorization'] = 'Bearer $token';
      }
    }
    return headers;
  }

  Future<dynamic> _handleResponse(
    http.Response response, {
    required String method,
    required bool hadAuthHeader,
  }) async {
    if (response.statusCode == 401) {
      if (method.toUpperCase() == 'GET' && !hadAuthHeader) {
        return {'data': []};
      }
      final token = await TokenService.getToken();
      if (token != null && token.isNotEmpty) {
        await TokenService.deleteToken();
        Get.offAll(() => const StartScreen());
      }
      throw Exception('Unauthorized');
    }

    if (response.statusCode == 502) {
      Get.offAll(
        () => ServerErrorScreen(
          onRetry: () => Get.offAll(() => const StartScreen()),
        ),
      );
      throw Exception('Bad Gateway - Server Error');
    }

    if (response.statusCode == 503) {
      Get.offAll(
        () => MaintenanceScreen(
          onRetry: () => Get.offAll(() => const StartScreen()),
        ),
      );
      throw Exception('Service Unavailable - Maintenance Mode');
    }

    if (response.statusCode == 404) {
      throw Exception('Not Found - Resource Not Available');
    }

    if (response.statusCode == 500) {
      String errorMessage = 'Internal Server Error';
      try {
        final errorBody = json.decode(response.body);
        errorMessage =
            errorBody['message'] ?? errorBody['error'] ?? errorMessage;
      } catch (_) {
        if (response.body.length < 200) errorMessage = response.body;
      }
      throw Exception('Server Error: $errorMessage');
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      try {
        return json.decode(response.body);
      } on FormatException {
        return response.body;
      }
    } else {
      try {
        final errorBody = json.decode(response.body);
        final errorMessage =
            errorBody['message'] ??
            errorBody['error'] ??
            errorBody['errors']?.toString() ??
            'An error occurred';
        throw Exception(errorMessage);
      } on FormatException {
        throw Exception('An error occurred (${response.statusCode})');
      }
    }
  }

  // ================== Retry + Timeout ==================
  Future<http.Response> _withRetry(
    Future<http.Response> Function() send,
  ) async {
    try {
      // أقصى وقت 12 ثانية بدل 20 عشان الأداء
      final res = await send().timeout(const Duration(seconds: 12));
      return res;
    } on TimeoutException {
      throw Exception("Connection timed out. Please try again.");
    } on http.ClientException catch (e) {
      final msg = e.message.toLowerCase();
      if (msg.contains('connection closed before full header was received')) {
        final retry = await send().timeout(const Duration(seconds: 12));
        return retry;
      }
      rethrow;
    } on SocketException {
      final retry = await send().timeout(const Duration(seconds: 12));
      return retry;
    }
  }

  // ================== Endpoints ==================
  Future<dynamic> get(String endpoint) async {
    final headers = await _getHeaders();
    final hadAuthHeader = headers.containsKey('Authorization');
    final uri = Uri.parse('$baseUrl$endpoint');
    final response = await _withRetry(() => _client.get(uri, headers: headers));
    return _handleResponse(
      response,
      method: 'GET',
      hadAuthHeader: hadAuthHeader,
    );
  }

  Future<dynamic> post(String endpoint, Map<String, dynamic> body) async {
    final headers = await _getHeaders();
    final hadAuthHeader = headers.containsKey('Authorization');
    final uri = Uri.parse('$baseUrl$endpoint');
    final response = await _withRetry(
      () => _client.post(uri, headers: headers, body: json.encode(body)),
    );
    return _handleResponse(
      response,
      method: 'POST',
      hadAuthHeader: hadAuthHeader,
    );
  }

  Future<dynamic> put(String endpoint, Map<String, dynamic> body) async {
    final headers = await _getHeaders();
    final hadAuthHeader = headers.containsKey('Authorization');
    final uri = Uri.parse('$baseUrl$endpoint');
    final response = await _withRetry(
      () => _client.put(uri, headers: headers, body: json.encode(body)),
    );
    return _handleResponse(
      response,
      method: 'PUT',
      hadAuthHeader: hadAuthHeader,
    );
  }

  Future<dynamic> delete(String endpoint, [Map<String, dynamic>? body]) async {
    final headers = await _getHeaders();
    final hadAuthHeader = headers.containsKey('Authorization');
    final uri = Uri.parse('$baseUrl$endpoint');
    final response = await _withRetry(
      () => _client.delete(
        uri,
        headers: headers,
        body: body == null ? null : json.encode(body),
      ),
    );
    return _handleResponse(
      response,
      method: 'DELETE',
      hadAuthHeader: hadAuthHeader,
    );
  }

  Future<dynamic> postAuth(String endpoint, Map<String, dynamic> body) async {
    final headers = await _getHeaders(includeAuth: false);
    final uri = Uri.parse('$baseUrl$endpoint');
    final response = await _withRetry(
      () => _client.post(uri, headers: headers, body: json.encode(body)),
    );
    return _handleResponse(response, method: 'POST', hadAuthHeader: false);
  }
}
