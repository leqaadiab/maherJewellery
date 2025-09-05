// // lib/src/service/http_client_factory.dart
// import 'dart:io';
//
// import 'package:flutter/foundation.dart';
// import 'package:http/http.dart' as http;
// import 'package:http/io_client.dart';
// import 'package:martfury/core/app_config.dart';
//
// /// Returns an http.Client that ignores invalid SSL **only** in non-production builds.
// /// DO NOT SHIP THIS BEHAVIOR TO PRODUCTION.
// class HttpClientFactory {
//   static http.Client create() {
//     final isProd = AppConfig.appEnv.toLowerCase() == 'production';
//
//     // In production: use strict client (no bypass)
//     if (kReleaseMode || isProd) {
//       return http.Client();
//     }
//
//     // Dev / Staging: allow self-signed / invalid certs (for testing only)
//     final HttpClient raw =
//         HttpClient()
//           ..badCertificateCallback = (
//             X509Certificate cert,
//             String host,
//             int port,
//           ) {
//             debugPrint(
//               '⚠️ Ignoring SSL certificate for $host:$port (DEV ONLY)',
//             );
//             return true;
//           };
//
//     return IOClient(raw);
//   }
// }
