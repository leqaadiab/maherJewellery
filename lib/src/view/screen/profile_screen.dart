import 'dart:async';
import 'dart:ui' as ui;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:get/get.dart' hide Trans;
import 'package:martfury/core/app_config.dart';
import 'package:martfury/src/controller/theme_controller.dart';
import 'package:martfury/src/model/currency.dart';
// تم حذف: import 'package:martfury/src/model/language.dart';
import 'package:martfury/src/service/auth_service.dart';
import 'package:martfury/src/service/biometric_service.dart';
import 'package:martfury/src/service/compare_service.dart';
import 'package:martfury/src/service/currency_change_service.dart';
import 'package:martfury/src/service/currency_service.dart';
// تم حذف: import 'package:martfury/src/service/language_change_service.dart';
// تم حذف: import 'package:martfury/src/service/language_service.dart';
import 'package:martfury/src/service/profile_service.dart';
import 'package:martfury/src/service/token_service.dart';
import 'package:martfury/src/theme/app_colors.dart';
import 'package:martfury/src/theme/app_fonts.dart';
// تم حذف: import 'package:martfury/src/utils/restart_widget.dart';
import 'package:martfury/src/view/screen/edit_profile_screen.dart';
import 'package:martfury/src/view/screen/manage_address_screen.dart';
import 'package:martfury/src/view/screen/orders_screen.dart';
import 'package:martfury/src/view/screen/settings_screen.dart';
import 'package:martfury/src/view/screen/sign_in_screen.dart';
import 'package:martfury/src/view/screen/webview_screen.dart';
import 'package:martfury/src/view/screen/wishlist_screen.dart';
import 'package:martfury/src/view/widget/currency_selection_modal.dart';

import '../../service/wishlist_service.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _isLoading = true;
  String? _error;
  Map<String, dynamic>? _profileData;
  Currency? _selectedCurrency;
  int _compareCount = 0;
  int _wishlistCount = 0;
  StreamSubscription<int>? _compareCountSubscription;
  StreamSubscription<int>? _wishlistCountSubscription;
  final CurrencyService _currencyService = CurrencyService();
  final ProfileService _profileService = ProfileService();

  @override
  void initState() {
    super.initState();
    _loadProfile();
    _loadCompareCount();
    _loadWishlistCount();
    _setupCompareCountListener();
    _setupWishlistCountListener();
  }

  @override
  void dispose() {
    _compareCountSubscription?.cancel();
    _wishlistCountSubscription?.cancel();
    super.dispose();
  }

  int? _extractUserId(Map<String, dynamic>? data) {
    if (data == null) return null;
    if (data['id'] is int) return data['id'] as int;
    if (data['user'] is Map && (data['user']['id'] is int)) {
      return data['user']['id'] as int;
    }
    if (data['data'] is Map && (data['data']['id'] is int)) {
      return data['data']['id'] as int;
    }
    return null;
  }

  Future<void> _loadCompareCount() async {
    final count = await CompareService.getCompareCount();
    if (mounted) {
      setState(() {
        _compareCount = count;
      });
    }
  }

  void _setupCompareCountListener() {
    _compareCountSubscription = CompareService.compareCountStream.listen((
      count,
    ) {
      if (mounted) {
        setState(() {
          _compareCount = count;
        });
      }
    });
  }

  Future<void> _loadWishlistCount() async {
    final count = await WishlistService.getWishlistCount();
    if (mounted) {
      setState(() {
        _wishlistCount = count;
      });
    }
  }

  void _setupWishlistCountListener() {
    _wishlistCountSubscription = WishlistService.wishlistCountStream.listen((
      count,
    ) {
      if (mounted) {
        setState(() {
          _wishlistCount = count;
        });
      }
    });
  }

  Future<void> _loadProfile() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      // Currency
      try {
        _selectedCurrency = await CurrencyService.getSelectedCurrency();
        if (_selectedCurrency == null) {
          final currencies = await _currencyService.getCurrencies();
          if (currencies.isNotEmpty) {
            _selectedCurrency = currencies.firstWhere(
              (Currency currency) => currency.isDefault,
              orElse: () => currencies.first,
            );
          }
        }
      } catch (_) {}

      // Profile (لو فيه توكن)
      final token = await TokenService.getToken();
      if (token != null && token.isNotEmpty) {
        try {
          final data = await _profileService.getProfile();
          if (mounted) {
            setState(() {
              _profileData = data;
            });
          }

          if (data['settings'] is Map) {
            final settings = data['settings'] as Map<String, dynamic>;
            if (settings.containsKey('biometric_enabled')) {
              final apibiometricEnabled = settings['biometric_enabled'] == true;
              final localBiometricEnabled =
                  await BiometricService.isBiometricLoginEnabled();
              if (apibiometricEnabled != localBiometricEnabled) {
                await BiometricService.setBiometricLoginEnabled(
                  apibiometricEnabled,
                );
                if (apibiometricEnabled) {
                  await BiometricService.setBiometricToken(token);
                }
              }
            }
          }
        } catch (_) {}
      }

      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _showCurrencySelection() async {
    final currencies = await _currencyService.getCurrencies();
    if (!mounted) return;

    final selectedCurrency = await showModalBottomSheet<Currency>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (context) => CurrencySelectionModal(
            currencies: currencies,
            selectedCurrency: _selectedCurrency,
          ),
    );

    if (selectedCurrency != null && mounted) {
      if (_selectedCurrency?.id == selectedCurrency.id) return;

      setState(() {
        _selectedCurrency = selectedCurrency;
      });
      await CurrencyService.saveSelectedCurrency(selectedCurrency);

      showDialog(
        context: context,
        barrierDismissible: false,
        builder:
            (context) => AlertDialog(
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircularProgressIndicator(),
                  const SizedBox(height: 16),
                  Text('profile.updating_currency'.tr()),
                ],
              ),
            ),
      );

      try {
        await _refreshAppWithNewCurrency();
        if (!mounted) return;
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('profile.currency_updated_successfully'.tr()),
            backgroundColor: Colors.green,
          ),
        );
      } catch (e) {
        if (!mounted) return;
        Navigator.of(context).pop();
        // fallback بسيط بدون Restart
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  Future<void> _refreshAppWithNewCurrency() async {
    CurrencyChangeService.notifyCurrencyChanged(_selectedCurrency?.title ?? '');
    await CurrencyChangeService.refreshAppData();
    if (mounted) setState(() {});
  }

  Future<void> _showLanguageSelection() async {
    final current = context.locale;

    await showModalBottomSheet<Locale>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (context) => Container(
            margin: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.getSurfaceColor(context),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(24),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Handle bar
                Container(
                  margin: const EdgeInsets.only(top: 12),
                  width: 40,
                  height: 5,
                  decoration: BoxDecoration(
                    color: AppColors.getSecondaryTextColor(
                      context,
                    ).withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(2.5),
                  ),
                ),
                // Title
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    'profile.select_language'.tr(),
                    style: kAppTextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: AppColors.getPrimaryTextColor(context),
                    ),
                  ),
                ),
                const Divider(height: 1),

                // Options (same look & feel as theme options)
                _buildLanguageOption(
                  context: context,
                  title: 'profile.english'.tr(),
                  icon: Icons.language,
                  locale: const Locale('en'),
                  isSelected: current.languageCode == 'en',
                ),
                _buildLanguageOption(
                  context: context,
                  title: 'profile.arabic'.tr(),
                  icon: Icons.language,
                  locale: const Locale('ar'),
                  isSelected: current.languageCode == 'ar',
                ),

                SizedBox(height: MediaQuery.of(context).padding.bottom + 16),
              ],
            ),
          ),
    );
  }

  Widget _buildLanguageOption({
    required BuildContext context,
    required String title,
    required IconData icon,
    required Locale locale,
    required bool isSelected,
  }) {
    return InkWell(
      onTap: () async {
        // close sheet first for snappier UX
        Navigator.of(context).pop();

        // change locale immediately (no app restart)
        await context.setLocale(locale);
        Get.updateLocale(locale); // if any GetX widgets rely on it

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'profile.language_updated_successfully'.tr(),
                style: kAppTextStyle(),
              ),
            ),
          );
          setState(() {}); // refresh current screen texts if needed
        }
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Icon(
              icon,
              color:
                  isSelected
                      ? AppColors.primary
                      : AppColors.getSecondaryTextColor(context),
              size: 24,
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                title,
                style: kAppTextStyle(
                  fontSize: 16,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                  color:
                      isSelected
                          ? AppColors.primary
                          : AppColors.getPrimaryTextColor(context),
                ),
              ),
            ),
            if (isSelected)
              const Icon(Icons.check, color: AppColors.primary, size: 20),
          ],
        ),
      ),
    );
  }

  String _currentLanguageName(BuildContext context) =>
      context.locale.languageCode == 'ar'
          ? 'profile.arabic'.tr()
          : 'profile.english'.tr();

  Future<void> _showThemeSelection() async {
    final themeController = Get.find<ThemeController>();

    await showModalBottomSheet<ThemeMode>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (context) => Container(
            margin: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.getSurfaceColor(context),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(24),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Handle bar
                Container(
                  margin: const EdgeInsets.only(top: 12),
                  width: 40,
                  height: 5,
                  decoration: BoxDecoration(
                    color: AppColors.getSecondaryTextColor(
                      context,
                    ).withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(2.5),
                  ),
                ),
                // Title
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    'profile.select_theme'.tr(),
                    style: kAppTextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: AppColors.getPrimaryTextColor(context),
                    ),
                  ),
                ),
                const Divider(height: 1),
                _buildThemeOption(
                  'profile.theme_light'.tr(),
                  Icons.light_mode,
                  ThemeMode.light,
                  themeController.themeMode == ThemeMode.light,
                ),
                _buildThemeOption(
                  'profile.theme_dark'.tr(),
                  Icons.dark_mode,
                  ThemeMode.dark,
                  themeController.themeMode == ThemeMode.dark,
                ),
                _buildThemeOption(
                  'profile.theme_system'.tr(),
                  Icons.brightness_auto,
                  ThemeMode.system,
                  themeController.themeMode == ThemeMode.system,
                ),
                SizedBox(height: MediaQuery.of(context).padding.bottom + 16),
              ],
            ),
          ),
    );
  }

  Widget _buildThemeOption(
    String title,
    IconData icon,
    ThemeMode mode,
    bool isSelected,
  ) {
    final themeController = Get.find<ThemeController>();

    return InkWell(
      onTap: () async {
        await themeController.setThemeMode(mode);
        if (mounted) {
          Navigator.of(context).pop();
        }
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Icon(
              icon,
              color:
                  isSelected
                      ? AppColors.primary
                      : AppColors.getSecondaryTextColor(context),
              size: 24,
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                title,
                style: kAppTextStyle(
                  fontSize: 16,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                  color:
                      isSelected
                          ? AppColors.primary
                          : AppColors.getPrimaryTextColor(context),
                ),
              ),
            ),
            if (isSelected)
              const Icon(Icons.check, color: AppColors.primary, size: 20),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return _buildLoadingState();
    }

    if (_error != null) {
      return Scaffold(
        backgroundColor: AppColors.getBackgroundColor(context),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                'profile.error_loading'.tr(),
                style: kAppTextStyle(fontSize: 16, color: AppColors.error),
              ),
              const SizedBox(height: 8),
              ElevatedButton(
                onPressed: _loadProfile,
                child: Text('common.retry'.tr()),
              ),
            ],
          ),
        ),
      );
    }

    final isLoggedIn = _profileData != null;
    final isRtl = Directionality.of(context) == ui.TextDirection.rtl;

    return Scaffold(
      backgroundColor: AppColors.getBackgroundColor(context),
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        elevation: 0,
        automaticallyImplyLeading: false,
        title: Text(
          'nav.profile.profile'.tr(),
          style: kAppTextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: Colors.black,
          ),
        ),
        centerTitle: false,
        actions: [
          // Wishlist button with badge
          Stack(
            children: [
              IconButton(
                icon: SvgPicture.asset(
                  'assets/images/icons/wishlist.svg',
                  width: 24,
                  height: 24,
                  colorFilter: const ColorFilter.mode(
                    Colors.black,
                    BlendMode.srcIn,
                  ),
                ),
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const WishlistScreen(),
                    ),
                  );
                },
              ),
              if (_wishlistCount > 0)
                Positioned(
                  right: isRtl ? null : 6,
                  left: isRtl ? 6 : null,
                  top: 6,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: const BoxDecoration(
                      color: Colors.black,
                      shape: BoxShape.circle,
                    ),
                    constraints: const BoxConstraints(
                      minWidth: 18,
                      minHeight: 18,
                    ),
                    child: Text(
                      _wishlistCount.toString(),
                      style: kAppTextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
            ],
          ),
          // Compare button with badge
          Stack(
            children: [
              if (_compareCount > 0)
                Positioned(
                  right: isRtl ? null : 6,
                  left: isRtl ? 6 : null,
                  top: 6,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: const BoxDecoration(
                      color: Colors.black,
                      shape: BoxShape.circle,
                    ),
                    constraints: const BoxConstraints(
                      minWidth: 18,
                      minHeight: 18,
                    ),
                    child: Text(
                      _compareCount.toString(),
                      style: kAppTextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(
        children: [
          // Profile header section
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: const BoxDecoration(
              color: AppColors.primary,
              borderRadius: BorderRadius.only(
                bottomLeft: Radius.circular(16),
                bottomRight: Radius.circular(16),
              ),
            ),
            child:
                isLoggedIn
                    ? _buildLoggedInHeader(isRtl)
                    : _buildLoggedOutHeader(),
          ),
          // Menu items
          Expanded(
            child: RefreshIndicator(
              onRefresh: _loadProfile,
              color: AppColors.primary,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                child: Column(
                  children: [
                    if (!isLoggedIn) ...[
                      const SizedBox(height: 32),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: Column(
                          children: [
                            Text(
                              'profile.sign_in_to_access_all_features'.tr(),
                              style: kAppTextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: AppColors.getPrimaryTextColor(context),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'profile.get_access_to_your_orders_wishlist_and_more'
                                  .tr(),
                              textAlign: TextAlign.center,
                              style: kAppTextStyle(
                                fontSize: 14,
                                color: AppColors.getSecondaryTextColor(context),
                              ),
                            ),
                            const SizedBox(height: 24),
                            SizedBox(
                              width: double.infinity,
                              height: 56,
                              child: ElevatedButton(
                                onPressed:
                                    () => Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder:
                                            (context) => const SignInScreen(),
                                      ),
                                    ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.primary,
                                  foregroundColor: Colors.black,
                                  elevation: 0,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                ),
                                child: Text(
                                  'common.sign_in'.tr(),
                                  style: kAppTextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.black,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    if (isLoggedIn) ...[
                      const SizedBox(height: 24),
                      _buildMyOrdersSection(),
                      const SizedBox(height: 24),
                      _buildMenuItem(
                        'profile.manage_address'.tr(),
                        Icons.location_on_outlined,
                        onTap: (context) {
                          final userId = _extractUserId(_profileData);
                          if (userId == null) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('لم يتم العثور على رقم المستخدم'),
                              ),
                            );
                            return;
                          }
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder:
                                  (context) =>
                                      ManageAddressScreen(usersId: userId),
                            ),
                          );
                        },
                      ),
                    ],
                    // _buildMenuItem(
                    //   'orders.track_order'.tr(),
                    //   Icons.local_shipping_outlined,
                    //   onTap:
                    //       (context) => Navigator.push(
                    //         context,
                    //         MaterialPageRoute(
                    //           builder: (context) => const TrackingOrderScreen(),
                    //         ),
                    //       ),
                    // ),
                    const Divider(height: 32),
                    Padding(
                      padding: const EdgeInsets.only(left: 16, bottom: 8),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'profile.support'.tr(),
                          style: kAppTextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: AppColors.getPrimaryTextColor(context),
                          ),
                        ),
                      ),
                    ),

                    _buildMenuItem(
                      'profile.about_us'.tr(),
                      Icons.headset_mic_outlined,
                      onTap:
                          (context) => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder:
                                  (context) => WebViewScreen(
                                    url: AppConfig.aboutUs,
                                    title: 'profile.about_us'.tr(),
                                  ),
                            ),
                          ),
                    ),
                    _buildMenuItem(
                      'profile.sizing_guide'.tr(),
                      Icons.article_outlined,
                      onTap:
                          (context) => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder:
                                  (context) => WebViewScreen(
                                    url: AppConfig.sizingGuide,
                                    title: 'profile.sizing_guide'.tr(),
                                  ),
                            ),
                          ),
                    ),
                    _buildMenuItem(
                      'profile.terms_and_conditions'.tr(),
                      Icons.help_outline,
                      onTap:
                          (context) => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder:
                                  (context) => WebViewScreen(
                                    url: AppConfig.termsAndConditions,
                                    title: 'profile.terms_and_conditions'.tr(),
                                  ),
                            ),
                          ),
                    ),
                    const Divider(height: 32),
                    Padding(
                      padding: const EdgeInsets.only(left: 16, bottom: 8),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'profile.settings'.tr(),
                          style: kAppTextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: AppColors.getPrimaryTextColor(context),
                          ),
                        ),
                      ),
                    ),
                    // _buildMenuItem(
                    //   _selectedCurrency?.title ?? 'profile.currencies'.tr(),
                    //   Icons.currency_exchange,
                    //   onTap: (context) => _showCurrencySelection(),
                    // ),
                    _buildMenuItem(
                      _currentLanguageName(context),
                      Icons.language,
                      onTap: (context) => _showLanguageSelection(),
                    ),

                    Obx(() {
                      final themeController = Get.find<ThemeController>();
                      return _buildMenuItem(
                        themeController.currentThemeName,
                        Icons.brightness_6,
                        onTap: (context) => _showThemeSelection(),
                      );
                    }),
                    if (isLoggedIn)
                      _buildMenuItem(
                        'profile.settings'.tr(),
                        Icons.settings,
                        onTap:
                            (context) => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => const SettingsScreen(),
                              ),
                            ),
                      ),
                    if (isLoggedIn) ...[
                      const SizedBox(height: 32),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: SizedBox(
                          width: double.infinity,
                          child: ElevatedButton(
                            onPressed: () async {
                              final shouldSignOut = await showDialog<bool>(
                                context: context,
                                builder:
                                    (context) => AlertDialog(
                                      backgroundColor:
                                          AppColors.getBackgroundColor(context),
                                      title: Text(
                                        'profile.sign_out_confirmation_title'
                                            .tr(),
                                        style: kAppTextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      content: Text(
                                        'profile.sign_out_confirmation_message'
                                            .tr(),
                                        style: kAppTextStyle(
                                          fontSize: 14,
                                          color:
                                              AppColors.getSecondaryTextColor(
                                                context,
                                              ),
                                        ),
                                      ),
                                      actions: [
                                        TextButton(
                                          onPressed:
                                              () => Navigator.of(
                                                context,
                                              ).pop(false),
                                          child: Text(
                                            'common.cancel'.tr(),
                                            style: kAppTextStyle(
                                              fontSize: 14,
                                              color:
                                                  AppColors.getPrimaryTextColor(
                                                    context,
                                                  ),
                                            ),
                                          ),
                                        ),
                                        TextButton(
                                          onPressed:
                                              () => Navigator.of(
                                                context,
                                              ).pop(true),
                                          child: Text(
                                            'profile.sign_out'.tr(),
                                            style: kAppTextStyle(
                                              fontSize: 14,
                                              color: AppColors.error,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                              );
                              if (shouldSignOut == true) {
                                final authService = AuthService();
                                await authService.signOut();
                              }
                            },

                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.getSurfaceColor(
                                context,
                              ),
                              foregroundColor: AppColors.getPrimaryTextColor(
                                context,
                              ),
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(vertical: 18),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                                side: BorderSide(
                                  color: AppColors.getSecondaryTextColor(
                                    context,
                                  ).withValues(alpha: 0.3),
                                  width: 1,
                                ),
                              ),
                            ),
                            child: Text(
                              'profile.sign_out'.tr(),
                              style: kAppTextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: AppColors.getPrimaryTextColor(context),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                    SizedBox(
                      height: MediaQuery.of(context).padding.bottom + 32,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLoggedInHeader(bool isRtl) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _profileData?['fullName'] ?? 'profile.user'.tr(),
                style: kAppTextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.black,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                _profileData?['email'] ?? '',
                style: kAppTextStyle(
                  fontSize: 14,
                  color: Colors.black.withValues(alpha: 0.8),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 16),

        GestureDetector(
          onTap: () async {
            final updatedData = await Navigator.push(
              context,
              MaterialPageRoute(
                builder:
                    (context) => EditProfileScreen(profileData: _profileData!),
              ),
            );
            if (updatedData != null && mounted) {
              setState(() {
                _profileData = updatedData;
              });
            }
          },
          child: Container(
            padding: const EdgeInsets.all(5),
            decoration: const BoxDecoration(
              color: Colors.black,
              borderRadius: BorderRadius.all(Radius.circular(6)),
            ),
            child: const Icon(Icons.edit, color: Colors.white, size: 18),
          ),
          // Stack(
          //   children: [
          //     Container(
          //       width: 56,
          //       height: 56,
          //       decoration: BoxDecoration(
          //         shape: BoxShape.circle,
          //         border: Border.all(color: Colors.white, width: 2),
          //         color: Colors.white,
          //       ),
          //       child: ClipOval(
          //         child:
          //             _profileData?['avatar'] != null &&
          //                     _profileData!['avatar'].isNotEmpty
          //                 ? Image.network(
          //                   _profileData!['avatar'],
          //                   fit: BoxFit.cover,
          //                   errorBuilder: (context, error, stackTrace) {
          //                     return _buildDefaultAvatar();
          //                   },
          //                   loadingBuilder: (context, child, loadingProgress) {
          //                     if (loadingProgress == null) return child;
          //                     return _buildDefaultAvatar();
          //                   },
          //                 )
          //                 : _buildDefaultAvatar(),
          //       ),
          //     ),
          //     Positioned(
          //       right: isRtl ? null : 0,
          //       left: isRtl ? 0 : null,
          //       bottom: 0,
          //       child: Container(
          //         padding: const EdgeInsets.all(4),
          //         decoration: const BoxDecoration(
          //           color: Colors.black,
          //           shape: BoxShape.circle,
          //         ),
          //         child: const Icon(Icons.edit, color: Colors.white, size: 14),
          //       ),
          //     ),
          //   ],
          // ),
        ),
      ],
    );
  }

  // Widget _buildDefaultAvatar() {
  //   return Container(
  //     width: 56,
  //     height: 56,
  //     decoration: const BoxDecoration(
  //       color: Colors.grey,
  //       shape: BoxShape.circle,
  //     ),
  //     child: const Icon(Icons.person, color: Colors.white, size: 28),
  //   );
  // }

  Widget _buildLoggedOutHeader() {
    return Row(
      children: [
        Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
          ),
          padding: const EdgeInsets.all(8),
          child: SvgPicture.asset('assets/svg/iconLogo.svg'),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'profile.welcome'.tr(),
                style: kAppTextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.black,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'profile.sign_in_to_continue'.tr(),
                style: kAppTextStyle(
                  fontSize: 14,
                  color: Colors.black.withValues(alpha: 0.8),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMyOrdersSection() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'profile.my_orders'.tr(),
                style: kAppTextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: AppColors.getPrimaryTextColor(context),
                ),
              ),
              GestureDetector(
                onTap:
                    () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const OrdersScreen(),
                      ),
                    ),
                child: Text(
                  'common.view_all'.tr(),
                  style: kAppTextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          // cards
          Row(
            children: [
              Expanded(
                child: _buildOrderStatusCard(
                  'orders.ongoing'.tr(),
                  Icons.access_time,
                  () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder:
                          (context) =>
                              const OrdersScreen(initialFilter: 'processing'),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildOrderStatusCard(
                  'orders.completed'.tr(),
                  Icons.check_circle_outline,
                  () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder:
                          (context) =>
                              const OrdersScreen(initialFilter: 'completed'),
                    ),
                  ),
                ),
              ),
              // const SizedBox(width: 12),
              // Expanded(
              //   child: _buildOrderStatusCard(
              //     'common.reviews'.tr(),
              //     Icons.star_outline,
              //     () => Navigator.push(
              //       context,
              //       MaterialPageRoute(
              //         builder: (context) => const ReviewsScreen(),
              //       ),
              //     ),
              //   ),
              // ),
              // const SizedBox(width: 12),
              // Expanded(
              //   child: _buildOrderStatusCard(
              //     'orders.returns'.tr(),
              //     Icons.keyboard_return,
              //     () => Navigator.push(
              //       context,
              //       MaterialPageRoute(
              //         builder:
              //             (context) =>
              //                 const OrdersScreen(initialFilter: 'cancelled'),
              //       ),
              //     ),
              //   ),
              // ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildOrderStatusCard(
    String title,
    IconData icon,
    VoidCallback onTap,
  ) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
        decoration: BoxDecoration(
          color:
              Theme.of(context).brightness == Brightness.dark
                  ? AppColors.darkCardBackground
                  : const Color(0xFFFFF8E1),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: AppColors.getSurfaceColor(context),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, color: AppColors.primary, size: 24),
            ),
            const SizedBox(height: 8),
            Text(
              title,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: kAppTextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: AppColors.getPrimaryTextColor(context),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMenuItem(
    String title,
    IconData icon, {
    Color? color,
    void Function(BuildContext)? onTap,
  }) {
    return Builder(
      builder:
          (context) => InkWell(
            onTap: onTap != null ? () => onTap(context) : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  Icon(icon, color: color ?? AppColors.primary, size: 24),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Text(
                      title,
                      style: kAppTextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: color ?? AppColors.getPrimaryTextColor(context),
                      ),
                    ),
                  ),
                  Icon(
                    Icons.chevron_right,
                    color: AppColors.getSecondaryTextColor(context),
                    size: 20,
                  ),
                ],
              ),
            ),
          ),
    );
  }

  Widget _buildLoadingState() {
    return Scaffold(
      backgroundColor: AppColors.getBackgroundColor(context),
      body: Column(
        children: [
          _buildHeaderSkeleton(),
          Expanded(
            child: SingleChildScrollView(
              physics: const NeverScrollableScrollPhysics(),
              child: Column(
                children: [
                  const SizedBox(height: 32),
                  _buildSignInSectionSkeleton(),
                  const SizedBox(height: 24),
                  _buildOrdersSectionSkeleton(),
                  const SizedBox(height: 24),
                  _buildMenuItemsSkeleton(itemCount: 2),
                  const SizedBox(height: 32),
                  _buildSectionHeaderSkeleton(),
                  _buildMenuItemsSkeleton(itemCount: 3),
                  const SizedBox(height: 32),
                  _buildSectionHeaderSkeleton(),
                  _buildMenuItemsSkeleton(itemCount: 2),
                  SizedBox(height: MediaQuery.of(context).padding.bottom + 32),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeaderSkeleton() {
    return Column(
      children: [
        Container(
          height: kToolbarHeight,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: const BoxDecoration(color: AppColors.primary),
          child: Row(
            children: [
              Container(
                width: 80,
                height: 18,
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(9),
                ),
              ),
            ],
          ),
        ),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: const BoxDecoration(
            color: AppColors.primary,
            borderRadius: BorderRadius.only(
              bottomLeft: Radius.circular(16),
              bottomRight: Radius.circular(16),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.3),
                  border: Border.all(color: Colors.white, width: 2),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 140,
                      height: 18,
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(9),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      width: 180,
                      height: 14,
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(7),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSignInSectionSkeleton() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        children: [
          Container(
            width: double.infinity,
            height: 18,
            decoration: BoxDecoration(
              color: AppColors.getSkeletonColor(context),
              borderRadius: BorderRadius.circular(9),
            ),
          ),
          const SizedBox(height: 8),
          Container(
            width: 250,
            height: 14,
            decoration: BoxDecoration(
              color: AppColors.getSkeletonColor(context),
              borderRadius: BorderRadius.circular(7),
            ),
          ),
          const SizedBox(height: 4),
          Container(
            width: 200,
            height: 14,
            decoration: BoxDecoration(
              color: AppColors.getSkeletonColor(context),
              borderRadius: BorderRadius.circular(7),
            ),
          ),
          const SizedBox(height: 24),
          Container(
            width: double.infinity,
            height: 56,
            decoration: BoxDecoration(
              color: AppColors.getSkeletonColor(context),
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOrdersSectionSkeleton() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                width: 100,
                height: 18,
                decoration: BoxDecoration(
                  color: AppColors.getSkeletonColor(context),
                  borderRadius: BorderRadius.circular(9),
                ),
              ),
              Container(
                width: 60,
                height: 14,
                decoration: BoxDecoration(
                  color: AppColors.getSkeletonColor(context),
                  borderRadius: BorderRadius.circular(7),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(child: _buildOrderStatusCardSkeleton()),
              const SizedBox(width: 12),
              Expanded(child: _buildOrderStatusCardSkeleton()),
              const SizedBox(width: 12),
              Expanded(child: _buildOrderStatusCardSkeleton()),
              const SizedBox(width: 12),
              Expanded(child: _buildOrderStatusCardSkeleton()),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildOrderStatusCardSkeleton() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
      decoration: BoxDecoration(
        color: AppColors.getSkeletonColor(context).withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppColors.getSkeletonColor(context),
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          const SizedBox(height: 8),
          Container(
            width: 50,
            height: 12,
            decoration: BoxDecoration(
              color: AppColors.getSkeletonColor(context),
              borderRadius: BorderRadius.circular(6),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeaderSkeleton() {
    return Padding(
      padding: const EdgeInsets.only(left: 16, bottom: 8),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          width: 100,
          height: 16,
          decoration: BoxDecoration(
            color: AppColors.getSkeletonColor(context),
            borderRadius: BorderRadius.circular(8),
          ),
        ),
      ),
    );
  }

  Widget _buildMenuItemsSkeleton({int itemCount = 5}) {
    return Column(
      children: List.generate(itemCount, (index) => _buildMenuItemSkeleton()),
    );
  }

  Widget _buildMenuItemSkeleton() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              color: AppColors.getSkeletonColor(context),
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Container(
              width: double.infinity,
              height: 14,
              decoration: BoxDecoration(
                color: AppColors.getSkeletonColor(context),
                borderRadius: BorderRadius.circular(7),
              ),
            ),
          ),
          const SizedBox(width: 16),
          Container(
            width: 20,
            height: 20,
            decoration: BoxDecoration(
              color: AppColors.getSkeletonColor(context),
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        ],
      ),
    );
  }
}
