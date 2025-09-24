import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:get/get.dart';
import 'package:martfury/core/app_config.dart';
import 'package:martfury/src/controller/theme_controller.dart';
import 'package:martfury/src/theme/app_theme.dart';
import 'package:martfury/src/view/screen/splash_screen.dart';

class TunedHttpOverrides extends HttpOverrides {
  final String host;
  final int port;
  final bool allowBadCertInDev;

  TunedHttpOverrides({
    required this.host,
    required this.port,
    required this.allowBadCertInDev,
  });

  @override
  HttpClient createHttpClient(SecurityContext? context) {
    final c = super.createHttpClient(context);

    c.connectionTimeout = const Duration(seconds: 15);
    c.idleTimeout = const Duration(seconds: 10);
    c.maxConnectionsPerHost = 8;
    c.autoUncompress = true;

    // Allow bad certificates for your domain
    if (allowBadCertInDev) {
      c.badCertificateCallback = (cert, h, p) => (h == host && p == port);
    }

    return c;
  }
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await AppConfig.load();
  await EasyLocalization.ensureInitialized();

  PaintingBinding.instance.imageCache.maximumSize = 250;
  PaintingBinding.instance.imageCache.maximumSizeBytes = 300 << 20;

  GestureBinding.instance.resamplingEnabled = true;
  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
    if (kReleaseMode) {
    } else {
      debugPrint(details.exceptionAsString());
    }
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    if (!kReleaseMode) {
      debugPrint('Uncaught: $error');
    }
    return true;
  };

  final uri = Uri.parse(AppConfig.apiBaseUrl);
  final host = uri.host;
  final port = uri.hasPort ? uri.port : 443;

  final allowBadCertInDev = !kReleaseMode && AppConfig.allowInsecureSslForDev;
  HttpOverrides.global = TunedHttpOverrides(
    host: host,
    port: port,
    allowBadCertInDev: allowBadCertInDev,
  );

  if (allowBadCertInDev) {
    print('[HTTP] Tuned client + DEV badCert for $host:$port');
  } else {
    print('[HTTP] Tuned client (no badCert) for $host:$port');
  }

  SchedulerBinding.instance.scheduleWarmUpFrame();

  Get.put(ThemeController());

  runApp(
    EasyLocalization(
      supportedLocales: const [ Locale('ar'),Locale('en'),],
      path: 'assets/translations',
      fallbackLocale: const Locale('ar'),
      saveLocale: true,
      child: const MyApp(),
    ),
  );
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});
  @override
  Widget build(BuildContext context) {
    final theme = Get.find<ThemeController>();
    return GetMaterialApp(
      navigatorKey: Get.key,
      title: AppConfig.appName,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: theme.themeMode,
      localizationsDelegates: context.localizationDelegates,
      supportedLocales: context.supportedLocales,
      locale: context.locale,
      debugShowCheckedModeBanner: false,
      home: const SplashScreen(),
    );
  }
}
