import 'dart:io';

import 'package:http/io_client.dart';

class HttpClientFactory {
  // IOClient وحيد للتطبيق كله (يحافظ على الـ cookies/الجلسة)
  static final IOClient _shared = IOClient(_build());

  static IOClient get shared => _shared;

  // احتياطي لو فيه كود تاني محتاج إنشاء عميل جديد
  static IOClient create() => IOClient(_build());

  static HttpClient _build() {
    final hc =
        HttpClient()
          // ⬅️ مهلة إنشاء الاتصال TCP/TLS (DNS + TLS handshake)
          ..connectionTimeout = const Duration(seconds: 10)
          // ⬅️ مهلة إبقاء الاتصال الخامل قبل غلقه تلقائياً
          ..idleTimeout = const Duration(seconds: 15)
          // ⬅️ الحد الأقصى للاتصالات المتزامنة لكل مضيف (تجنّب التشبّع)
          ..maxConnectionsPerHost = 8
          // ⬅️ عطّل فك الضغط التلقائي لأننا نرسل Accept-Encoding: identity
          ..autoUncompress = false
          // ⬅️ لا تستخدم بروكسي من متغيرات البيئة بالخطأ
          ..findProxy = null
          // ⬅️ User-Agent افتراضي (مفيد لبعض الـ WAFs)
          ..userAgent = 'MartFury-App/1.0 (Flutter; dart:io)';

    // ⚠️ لا تستخدم هذا في الإنتاج. اتركه فقط لبيئة التطوير/الشهادة الذاتية.
    hc.badCertificateCallback = (cert, host, port) {
      return host == 'maherjewellery.com.sa' && port == 4000;
    };

    // ملاحظة: HttpClient يُفعّل keep-alive افتراضيًا (persistent connections).
    // لو السيرفر ما بيحبّذش keep-alive، تقدر تغيّره من رؤوس الطلب في BaseService
    // (أنت أصلًا حاطط 'Connection: close') أو تعمل:
    // hc.connectionFactory = (uri, proxyHost, proxyPort) async {
    //   final conn = await Socket.startConnect(uri.host, uri.port);
    //   conn.setOption(SocketOption.tcpNoDelay, true);
    //   return conn;
    // };

    return hc;
  }
}
