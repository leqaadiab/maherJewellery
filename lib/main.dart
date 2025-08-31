import 'dart:io';
import 'dart:ui' as ui;

import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:martfury/core/app_config.dart';
import 'package:martfury/src/controller/theme_controller.dart';
import 'package:martfury/src/service/cart_service.dart';
import 'package:martfury/src/service/compare_service.dart';
import 'package:martfury/src/service/custom_translation_loader.dart';
import 'package:martfury/src/service/language_service.dart';
import 'package:martfury/src/service/notification_service.dart';
import 'package:martfury/src/service/token_service.dart';
import 'package:martfury/src/service/wishlist_service.dart';
import 'package:martfury/src/theme/app_theme.dart';
import 'package:martfury/src/utils/restart_widget.dart';
import 'package:martfury/src/view/screen/splash_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await AppConfig.load();

  if (!kReleaseMode && AppConfig.allowInsecureSslForDev) {
    HttpOverrides.global = _DevHttpOverrides(
      allowedHost: Uri.parse(AppConfig.apiBaseUrl).host,
      allowedPort:
          Uri.parse(AppConfig.apiBaseUrl).hasPort
              ? Uri.parse(AppConfig.apiBaseUrl).port
              : 443,
    );
  }

  if (kReleaseMode) {
    debugPrint = (String? message, {int? wrapWidth}) => '';
  }

  // Initialize Firebase with error handling
  bool firebaseInitialized = false;
  try {
    await Firebase.initializeApp();
    firebaseInitialized = true;
  } catch (e) {
    debugPrint('Firebase initialization failed: $e');
  }

  await EasyLocalization.ensureInitialized();

  // Check if API URL has changed and clear cart, wishlist, and compare data if needed
  await Future.wait([
    CartService.checkAndClearCartOnApiChange(),
    WishlistService.checkAndClearWishlistOnApiChange(),
    CompareService.checkAndClearCompareOnApiChange(),
  ]);
  final token = await TokenService.getToken();
  if (token != null && token.isNotEmpty) {
    await WishlistService.cacheUserIdFromProfile(); // NEW
  }
  // Initialize FCM push notifications only if Firebase is available
  if (firebaseInitialized) {
    try {
      await NotificationService.initialize();
    } catch (e) {
      debugPrint('Notification service initialization failed: $e');
    }
  } else {
    debugPrint(
      'Firebase not initialized - notifications will not be available',
    );
  }

  final defaultLanguageCode = AppConfig.defaultLanguage;
  final defaultLocale = Locale(defaultLanguageCode);

  Get.put(ThemeController());

  runApp(
    EasyLocalization(
      supportedLocales: const [
        Locale('en'),
        Locale('vi'),
        Locale('ar'),
        Locale('bn'),
        Locale('es'),
        Locale('fr'),
        Locale('hi'),
        Locale('id'),
      ],
      path: 'unused',
      assetLoader: const CustomTranslationLoader(),
      fallbackLocale: const Locale('en'),
      startLocale: defaultLocale,
      child: const RestartWidget(child: MyApp()),
    ),
  );
}

class _DevHttpOverrides extends HttpOverrides {
  final String allowedHost;
  final int allowedPort;
  _DevHttpOverrides({required this.allowedHost, required this.allowedPort});

  @override
  HttpClient createHttpClient(SecurityContext? context) {
    final client = super.createHttpClient(context);
    client.badCertificateCallback = (
      X509Certificate cert,
      String host,
      int port,
    ) {
      return host == allowedHost && port == allowedPort;
    };
    return client;
  }
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  ui.TextDirection _textDirection = ui.TextDirection.ltr;

  @override
  void initState() {
    super.initState();
    _loadTextDirection();
  }

  Future<void> _loadTextDirection() async {
    final textDirection = await LanguageService.getTextDirection();
    if (mounted) {
      setState(() {
        _textDirection = textDirection;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeController = Get.find<ThemeController>();

    return Directionality(
      textDirection: _textDirection,
      child: Obx(
        () => GetMaterialApp(
          title: AppConfig.appName,
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: themeController.themeMode,
          localizationsDelegates: context.localizationDelegates,
          supportedLocales: context.supportedLocales,
          locale: context.locale,
          home: const SplashScreen(),
          debugShowCheckedModeBanner: false,
        ),
      ),
    );
  }
}
