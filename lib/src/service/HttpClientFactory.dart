import 'dart:io';

import 'package:http/io_client.dart';

class HttpClientFactory {
  // One IOClient for the entire app (persists cookies/session)
  static final IOClient _shared = IOClient(_build());

  static IOClient get shared => _shared;

  static IOClient create() => IOClient(_build()); // keep if other code uses it

  static HttpClient _build() {
    final hc =
        HttpClient()
          ..badCertificateCallback = (cert, host, port) {
            // allow your dev host only; remove in prod
            return host == 'maherjewellery.com.sa' && port == 4000;
          };
    // HttpClient manages cookies automatically.
    return hc;
  }
}
