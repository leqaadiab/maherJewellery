import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:martfury/core/app_config.dart';
import 'package:martfury/src/controller/theme_controller.dart';
import 'package:martfury/src/theme/app_theme.dart';
import 'package:martfury/src/view/screen/splash_screen.dart';

class _PermissiveHttpOverrides extends HttpOverrides {
  final String host;
  final int port;
  _PermissiveHttpOverrides({required this.host, required this.port});
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    final c = super.createHttpClient(context);
    c.badCertificateCallback = (cert, h, p) => (h == host && p == port);
    return c;
  }
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await AppConfig.load();
  await EasyLocalization.ensureInitialized();

  final uri = Uri.parse(AppConfig.apiBaseUrl);
  final host = uri.host;
  final port = uri.hasPort ? uri.port : 443;

  final shouldUsePermissive =
      AppConfig.useGlobalHttpOverrides ||
      (!kReleaseMode && AppConfig.allowInsecureSslForDev);

  if (shouldUsePermissive) {
    HttpOverrides.global = _PermissiveHttpOverrides(host: host, port: port);

    print('[HTTP OVERRIDES] Permissive SSL enabled for $host:$port');
  } else {
    // ignore: avoid_print
    print('[HTTP OVERRIDES] Default SSL (no overrides)');
  }

  Get.put(ThemeController());

  runApp(
    EasyLocalization(
      supportedLocales: const [Locale('en'), Locale('ar')],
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
