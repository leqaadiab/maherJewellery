import 'package:flutter_dotenv/flutter_dotenv.dart';

class AppConfig {
  // Base API
  static String get apiBaseUrl =>
      dotenv.env['API_BASE_URL'] ?? 'https://ecommerce-api.botble.com';

  static String get apiKey => dotenv.env['API_KEY'] ?? '1234567890';
  static String appName = dotenv.env['APP_NAME'] ?? 'MaherJewellery';
  static String appEnv = dotenv.env['APP_ENV'] ?? 'development';
  static String testEmail = dotenv.env['TEST_EMAIL'] ?? 'test@example.com';
  static String testPassword = dotenv.env['TEST_PASSWORD'] ?? 'password123';

  static List<String>? adKeys = dotenv.env['AD_KEYS']?.split(',');

  /// 🔹 مسار الملفات القديم (لو في أماكن تانية لسه بتستخدمه)
  static String filesBaseUrl = '$apiBaseUrl/uploads/';

  /// 🔹 مسار الصور المعتمد
  /// نقرأ IMAGES_BASE_PATH من .env لو موجود، وإلا نستخدم /uploads
  static String get imagesBaseUrl {
    final path = dotenv.env['IMAGES_BASE_PATH'] ?? '/uploads';
    final normalized =
        path.startsWith('/') ? path.substring(1) : path; // remove leading '/'
    return '$apiBaseUrl/$normalized';
  }

  /// ✅ فلاج لتجاوز SSL في التطوير فقط (يتاخد من .env)
  static bool get allowInsecureSslForDev {
    final v = dotenv.env['ALLOW_INSECURE_SSL_FOR_DEV']?.toLowerCase();
    return v == 'true';
  }

  static String helpCenterUrl =
      dotenv.env['HELP_CENTER_URL'] ??
      'https://ecommerce-api.botble.com/contact';
  static String customerSupportUrl =
      dotenv.env['CUSTOMER_SUPPORT_URL'] ??
      'https://ecommerce-api.botble.com/contact';
  static String blogUrl =
      dotenv.env['BLOG_URL'] ?? 'https://ecommerce-api.botble.com/blog';

  // Language Configuration
  static String get defaultLanguage =>
      dotenv.env['DEFAULT_LANGUAGE']?.toLowerCase() ?? 'en';
  static String get defaultLanguageDirection =>
      dotenv.env['DEFAULT_LANGUAGE_DIRECTION']?.toLowerCase() ?? 'ltr';

  // Theme Configuration
  static String get defaultThemeMode =>
      dotenv.env['DEFAULT_THEME_MODE']?.toLowerCase() ?? 'system';

  // RTL language mapping
  static const Map<String, bool> _rtlLanguages = {
    'ar': true,
    'he': true,
    'fa': true,
    'ur': true,
    'ku': true,
    'ps': true,
    'sd': true,
    'yi': true,
  };

  static bool isLanguageRtl(String languageCode) {
    return _rtlLanguages[languageCode.toLowerCase()] ?? false;
  }

  static bool get isDefaultLanguageRtl {
    if (dotenv.env['DEFAULT_LANGUAGE_DIRECTION'] != null) {
      return defaultLanguageDirection == 'rtl';
    }
    return isLanguageRtl(defaultLanguage);
  }

  // Twitter
  static String? twitterConsumerKey = dotenv.env['TWITTER_CONSUMER_KEY'];
  static String? twitterConsumerSecret = dotenv.env['TWITTER_CONSUMER_SECRET'];
  static String twitterRedirectUri =
      dotenv.env['TWITTER_REDIRECT_URI'] ?? 'martfury://twitter-auth';

  // Google
  static String? googleClientId = dotenv.env['GOOGLE_CLIENT_ID'];
  static String? googleServerClientId = dotenv.env['GOOGLE_SERVER_CLIENT_ID'];

  // Facebook
  static String? facebookAppId = dotenv.env['FACEBOOK_APP_ID'];
  static String? facebookClientToken = dotenv.env['FACEBOOK_CLIENT_TOKEN'];

  // Social Login Configuration
  static bool get enableAppleSignIn =>
      dotenv.env['ENABLE_APPLE_SIGN_IN']?.toLowerCase() == 'true' &&
      appleServiceId?.isNotEmpty == true &&
      appleTeamId?.isNotEmpty == true;

  static bool get enableGoogleSignIn =>
      dotenv.env['ENABLE_GOOGLE_SIGN_IN']?.toLowerCase() == 'true' &&
      googleClientId?.isNotEmpty == true &&
      googleServerClientId?.isNotEmpty == true;

  static bool get enableFacebookSignIn =>
      dotenv.env['ENABLE_FACEBOOK_SIGN_IN']?.toLowerCase() == 'true' &&
      facebookAppId?.isNotEmpty == true &&
      facebookClientToken?.isNotEmpty == true;

  static bool get enableTwitterSignIn =>
      dotenv.env['ENABLE_TWITTER_SIGN_IN']?.toLowerCase() == 'true' &&
      twitterConsumerKey?.isNotEmpty == true &&
      twitterConsumerSecret?.isNotEmpty == true;

  static bool get hasAnySocialLoginEnabled =>
      enableAppleSignIn ||
      enableGoogleSignIn ||
      enableFacebookSignIn ||
      enableTwitterSignIn;

  // Order Upload Proof Configuration
  static bool get enableOrderUploadProof =>
      dotenv.env['ENABLE_ORDER_UPLOAD_PROOF']?.toLowerCase() != 'false';

  // Guest Checkout Configuration
  static bool get enableGuestCheckout =>
      dotenv.env['ENABLE_GUEST_CHECKOUT']?.toLowerCase() == 'true';

  // Product Image Configuration
  static String get productImageThumbnailSize =>
      dotenv.env['PRODUCT_IMAGE_THUMBNAIL_SIZE']?.toLowerCase() ?? 'small';

  static String? appleServiceId = dotenv.env['APPLE_SERVICE_ID'];
  static String? appleTeamId = dotenv.env['APPLE_TEAM_ID'];

  static Future<void> load() async {
    await dotenv.load(fileName: '.env');
  }
}
