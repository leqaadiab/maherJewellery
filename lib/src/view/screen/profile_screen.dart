import 'dart:async';
import 'dart:ui' as ui;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:get/get.dart' hide Trans;
import 'package:martfury/core/app_config.dart';
import 'package:martfury/src/controller/theme_controller.dart';
import 'package:martfury/src/model/currency.dart';
import 'package:martfury/src/service/auth_service.dart';
import 'package:martfury/src/service/biometric_service.dart';
import 'package:martfury/src/service/compare_service.dart';
import 'package:martfury/src/service/currency_change_service.dart';
import 'package:martfury/src/service/currency_service.dart';
import 'package:martfury/src/service/profile_service.dart';
import 'package:martfury/src/service/token_service.dart';
import 'package:martfury/src/theme/app_colors.dart';
import 'package:martfury/src/theme/app_fonts.dart';
import 'package:martfury/src/view/screen/edit_profile_screen.dart';
import 'package:martfury/src/view/screen/manage_address_screen.dart';
import 'package:martfury/src/view/screen/orders_screen.dart';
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

class _ProfileScreenState extends State<ProfileScreen>
    with TickerProviderStateMixin {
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

  // Animation controllers
  late AnimationController _headerAnimationController;
  late AnimationController _contentAnimationController;
  late Animation<double> _headerSlideAnimation;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;

  @override
  void initState() {
    super.initState();
    _initializeAnimations();
    _loadProfile();
    _loadCompareCount();
    _loadWishlistCount();
    _setupCompareCountListener();
    _setupWishlistCountListener();
  }

  void _initializeAnimations() {
    _headerAnimationController = AnimationController(
      duration: const Duration(milliseconds: 800),
      vsync: this,
    );

    _contentAnimationController = AnimationController(
      duration: const Duration(milliseconds: 600),
      vsync: this,
    );

    _headerSlideAnimation = Tween<double>(begin: -100.0, end: 0.0).animate(
      CurvedAnimation(
        parent: _headerAnimationController,
        curve: Curves.easeOutBack,
      ),
    );

    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _contentAnimationController,
        curve: Curves.easeOutCubic,
      ),
    );

    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 0.3),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _contentAnimationController,
        curve: Curves.easeOutCubic,
      ),
    );
  }

  @override
  void dispose() {
    _headerAnimationController.dispose();
    _contentAnimationController.dispose();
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

      // Profile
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
        // Start animations after loading
        _headerAnimationController.forward();
        _contentAnimationController.forward();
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
    HapticFeedback.mediumImpact();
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

      _showModernLoadingDialog('profile.updating_currency'.tr());

      try {
        await _refreshAppWithNewCurrency();
        if (!mounted) return;
        Navigator.of(context).pop();
        _showModernSnackBar(
          'profile.currency_updated_successfully'.tr(),
          AppColors.success,
          Icons.check_circle_rounded,
        );
      } catch (e) {
        if (!mounted) return;
        Navigator.of(context).pop();
        _showModernSnackBar(
          e.toString(),
          AppColors.error,
          Icons.error_outline_rounded,
        );
      }
    }
  }

  Future<void> _refreshAppWithNewCurrency() async {
    CurrencyChangeService.notifyCurrencyChanged(_selectedCurrency?.title ?? '');
    await CurrencyChangeService.refreshAppData();
    if (mounted) setState(() {});
  }

  Future<void> _showLanguageSelection() async {
    HapticFeedback.mediumImpact();
    final current = context.locale;

    await showModalBottomSheet<Locale>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (context) => _buildModernBottomSheet(
            title: 'profile.select_language'.tr(),
            children: [
              _buildLanguageOption(
                context: context,
                title: 'profile.english'.tr(),
                icon: Icons.language_rounded,
                locale: const Locale('en'),
                isSelected: current.languageCode == 'en',
              ),
              _buildLanguageOption(
                context: context,
                title: 'profile.arabic'.tr(),
                icon: Icons.language_rounded,
                locale: const Locale('ar'),
                isSelected: current.languageCode == 'ar',
              ),
            ],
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
    return _buildOptionTile(
      title: title,
      icon: icon,
      isSelected: isSelected,
      onTap: () async {
        HapticFeedback.selectionClick();
        Navigator.of(context).pop();
        await context.setLocale(locale);
        Get.updateLocale(locale);

        if (mounted) {
          _showModernSnackBar(
            'profile.language_updated_successfully'.tr(),
            AppColors.success,
            Icons.check_circle_rounded,
          );
          setState(() {});
        }
      },
    );
  }

  String _currentLanguageName(BuildContext context) =>
      context.locale.languageCode == 'ar'
          ? 'profile.arabic'.tr()
          : 'profile.english'.tr();

  Future<void> _showThemeSelection() async {
    HapticFeedback.mediumImpact();
    final themeController = Get.find<ThemeController>();

    await showModalBottomSheet<ThemeMode>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (context) => _buildModernBottomSheet(
            title: 'profile.select_theme'.tr(),
            children: [
              _buildThemeOption(
                'profile.theme_light'.tr(),
                Icons.light_mode_rounded,
                ThemeMode.light,
                themeController.themeMode == ThemeMode.light,
              ),
              _buildThemeOption(
                'profile.theme_dark'.tr(),
                Icons.dark_mode_rounded,
                ThemeMode.dark,
                themeController.themeMode == ThemeMode.dark,
              ),
              _buildThemeOption(
                'profile.theme_system'.tr(),
                Icons.brightness_auto_rounded,
                ThemeMode.system,
                themeController.themeMode == ThemeMode.system,
              ),
            ],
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

    return _buildOptionTile(
      title: title,
      icon: icon,
      isSelected: isSelected,
      onTap: () async {
        HapticFeedback.selectionClick();
        await themeController.setThemeMode(mode);
        if (mounted) {
          Navigator.of(context).pop();
        }
      },
    );
  }

  Widget _buildModernBottomSheet({
    required String title,
    required List<Widget> children,
  }) {
    return Container(
      margin: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.getCardBackgroundColor(context),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.1),
            blurRadius: 20,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Handle bar
          Container(
            margin: const EdgeInsets.only(top: 12),
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: AppColors.getHintTextColor(context),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          // Title
          Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              title,
              style: kAppTextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: AppColors.getPrimaryTextColor(context),
              ),
            ),
          ),
          // Divider
          Container(
            height: 1,
            color: AppColors.getBorderColor(context),
            margin: const EdgeInsets.symmetric(horizontal: 24),
          ),
          // Options
          ...children,
          SizedBox(height: MediaQuery.of(context).padding.bottom + 16),
        ],
      ),
    );
  }

  Widget _buildOptionTile({
    required String title,
    required IconData icon,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          decoration: BoxDecoration(
            color:
                isSelected
                    ? AppColors.primary.withValues(alpha: 0.1)
                    : Colors.transparent,
            borderRadius: BorderRadius.circular(16),
            border:
                isSelected
                    ? Border.all(
                      color: AppColors.primary.withValues(alpha: 0.3),
                    )
                    : null,
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color:
                      isSelected
                          ? AppColors.primary.withValues(alpha: 0.2)
                          : AppColors.getHintTextColor(
                            context,
                          ).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  icon,
                  color:
                      isSelected
                          ? AppColors.primary
                          : AppColors.getSecondaryTextColor(context),
                  size: 20,
                ),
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
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.check_rounded,
                    color: Colors.white,
                    size: 16,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _showModernLoadingDialog(String message) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder:
          (context) => AlertDialog(
            backgroundColor: AppColors.getCardBackgroundColor(context),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            content: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.1),
                      shape: BoxShape.circle,
                    ),
                    child: const CircularProgressIndicator(
                      valueColor: AlwaysStoppedAnimation<Color>(
                        AppColors.primary,
                      ),
                      strokeWidth: 3,
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    message,
                    style: kAppTextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                      color: AppColors.getPrimaryTextColor(context),
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
    );
  }

  void _showModernSnackBar(
    String message,
    Color backgroundColor,
    IconData icon,
  ) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: Colors.white, size: 20),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                message,
                style: kAppTextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w500,
                  fontSize: 14,
                ),
              ),
            ),
          ],
        ),
        backgroundColor: backgroundColor,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        margin: const EdgeInsets.all(16),
        duration: const Duration(seconds: 3),
        elevation: 0,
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
        body: _buildErrorState(),
      );
    }

    final isLoggedIn = _profileData != null;
    final isRtl = Directionality.of(context) == ui.TextDirection.rtl;

    return Scaffold(
      backgroundColor: AppColors.getBackgroundColor(context),
      body: CustomScrollView(
        slivers: [
          _buildModernAppBar(isLoggedIn, isRtl),
          SliverToBoxAdapter(
            child: FadeTransition(
              opacity: _fadeAnimation,
              child: SlideTransition(
                position: _slideAnimation,
                child: Column(
                  children: [
                    if (!isLoggedIn) ...[
                      const SizedBox(height: 18),
                      _buildSignInPrompt(),
                    ],
                    if (isLoggedIn) ...[
                      const SizedBox(height: 12),
                      _buildMyOrdersSection(),
                      const SizedBox(height: 12),
                      _buildAccountSection(isLoggedIn),
                    ],
                    const SizedBox(height: 12),
                    _buildSupportSection(),
                    const SizedBox(height: 12),
                    _buildSettingsSection(isLoggedIn),
                    if (isLoggedIn) ...[
                      const SizedBox(height: 18),
                      _buildSignOutButton(),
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

  Widget _buildModernAppBar(bool isLoggedIn, bool isRtl) {
    return SliverAppBar(
      expandedHeight: 160,
      floating: false,
      pinned: true,
      backgroundColor: AppColors.primary,
      automaticallyImplyLeading: false,
      flexibleSpace: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              AppColors.primary,
              AppColors.primary.withValues(alpha: 0.8),
            ],
          ),
        ),
      ),
      title: AnimatedBuilder(
        animation: _headerSlideAnimation,
        builder: (context, child) {
          return Transform.translate(
            offset: Offset(0, _headerSlideAnimation.value),
            child: Text(
              'nav.profile.profile'.tr(),
              style: kAppTextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: AppColors.getPrimaryTextColor(context),
              ),
            ),
          );
        },
      ),
      actions: [
        // Wishlist button with modern badge
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 4),
          child: Stack(
            children: [
              Container(
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.3),
                  ),
                ),
                child: IconButton(
                  icon: SvgPicture.asset(
                    'assets/images/icons/wishlist.svg',
                    width: 22,
                    height: 22,
                    colorFilter: const ColorFilter.mode(
                      Colors.white,
                      BlendMode.srcIn,
                    ),
                  ),
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const WishlistScreen(),
                      ),
                    );
                  },
                ),
              ),
              if (_wishlistCount > 0)
                Positioned(
                  right: isRtl ? null : 4,
                  left: isRtl ? 4 : null,
                  top: 4,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Colors.red, Colors.redAccent],
                      ),
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.red.withValues(alpha: 0.3),
                          blurRadius: 4,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    constraints: const BoxConstraints(
                      minWidth: 20,
                      minHeight: 20,
                    ),
                    child: Text(
                      _wishlistCount > 99 ? '99+' : _wishlistCount.toString(),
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
        ),
        const SizedBox(width: 8),
      ],
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(80),
        child: AnimatedBuilder(
          animation: _headerSlideAnimation,
          builder: (context, child) {
            return Transform.translate(
              offset: Offset(0, _headerSlideAnimation.value * 0.5),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                child:
                    isLoggedIn
                        ? _buildLoggedInHeader(isRtl)
                        : _buildLoggedOutHeader(),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildLoggedInHeader(bool isRtl) {
    return Row(
      children: [
        // // Profile avatar with modern design
        // Container(
        //   width: 60,
        //   height: 60,
        //   decoration: BoxDecoration(
        //     shape: BoxShape.circle,
        //     gradient: LinearGradient(
        //       colors: [
        //         Colors.white.withValues(alpha:0.3),
        //         Colors.white.withValues(alpha:0.1),
        //       ],
        //     ),
        //     border: Border.all(color: Colors.white.withValues(alpha:0.5), width: 2),
        //   ),
        //   child: ClipOval(
        //     child:
        //         _profileData?['avatar'] != null &&
        //                 _profileData!['avatar'].isNotEmpty
        //             ? AppNetworkImage(
        //               _profileData!['avatar'],
        //               fit: BoxFit.cover,
        //
        //             ),
        //    ),
        // ),
        // const SizedBox(width: 16),

        // User info
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _profileData?['fullName'] ?? 'profile.user'.tr(),
                style: kAppTextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                _profileData?['email'] ?? '',
                style: kAppTextStyle(
                  fontSize: 14,
                  color: Colors.white.withValues(alpha: 0.8),
                ),
              ),
            ],
          ),
        ),

        // Edit button
        Container(
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.2),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white.withValues(alpha: 0.3)),
          ),
          child: IconButton(
            icon: const Icon(Icons.edit_rounded, color: Colors.white, size: 20),
            // Replace your current navigation code with this:
            onPressed: () async {
              if (_profileData != null) {
                final result = await Navigator.push<Map<String, dynamic>>(
                  context,
                  MaterialPageRoute(
                    builder:
                        (context) =>
                            EditProfileScreen(profileData: _profileData!),
                  ),
                );

                // Update profile data if changes were made
                if (result != null && mounted) {
                  setState(() {
                    _profileData = result; // This updates the UI immediately
                  });
                }
              }
            },
            // onPressed: () async {
            //   HapticFeedback.lightImpact();
            //   final updatedData = await Navigator.push(
            //     context,
            //     MaterialPageRoute(
            //       builder:
            //           (context) =>
            //               EditProfileScreen(profileData: _profileData!),
            //     ),
            //   );
            //   if (updatedData != null && mounted) {
            //     setState(() {
            //       _profileData = updatedData;
            //     });
            //   }
            // },
          ),
        ),
      ],
    );
  }

  // Widget _buildDefaultAvatar() {
  //   return Container(
  //     decoration: BoxDecoration(
  //       gradient: LinearGradient(
  //         colors: [
  //           AppColors.primary.withValues(alpha:0.3),
  //           AppColors.primary.withValues(alpha:0.1),
  //         ],
  //       ),
  //       shape: BoxShape.circle,
  //     ),
  //     child: const Icon(Icons.person_rounded, color: Colors.white, size: 28),
  //   );
  // }

  Widget _buildLoggedOutHeader() {
    return Row(
      children: [
        Container(
          width: 60,
          height: 60,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.2),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white.withValues(alpha: 0.3)),
          ),
          padding: const EdgeInsets.all(12),
          child: SvgPicture.asset(
            'assets/svg/iconLogo.svg',
            colorFilter: const ColorFilter.mode(Colors.white, BlendMode.srcIn),
          ),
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
                  color: AppColors.getPrimaryTextColor(context),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'profile.sign_in_to_continue'.tr(),
                style: kAppTextStyle(
                  fontSize: 14,
                  color: AppColors.getPrimaryTextColor(context),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSignInPrompt() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppColors.getCardBackgroundColor(context),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppColors.getBorderColor(context).withValues(alpha: 0.1),
            blurRadius: 15,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          // Container(
          //   padding: const EdgeInsets.all(20),
          //   decoration: BoxDecoration(
          //     color: AppColors.primary.withValues(alpha:0.1),
          //     shape: BoxShape.circle,
          //   ),
          //   child: Icon(
          //     Icons.account_circle_rounded,
          //     color: AppColors.primary,
          //     size: 32,
          //   ),
          // ),
          // const SizedBox(height: 24),
          Text(
            'profile.sign_in_to_access_all_features'.tr(),
            style: kAppTextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: AppColors.getPrimaryTextColor(context),
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          Text(
            'profile.get_access_to_your_orders_wishlist_and_more'.tr(),
            textAlign: TextAlign.center,
            style: kAppTextStyle(
              fontSize: 14,
              color: AppColors.getSecondaryTextColor(context),
              height: 1.5,
            ),
          ),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () {
                HapticFeedback.lightImpact();
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (context) => const SignInScreen()),
                );
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              icon: const Icon(Icons.login_rounded),
              label: Text(
                'common.sign_in'.tr(),
                style: kAppTextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMyOrdersSection() {
    return _buildSection(
      title: 'profile.my_orders'.tr(),
      actionText: 'common.view_all'.tr(),
      onActionTap:
          () => Navigator.push(
            context,
            MaterialPageRoute(builder: (context) => const OrdersScreen()),
          ),
      child: Row(
        children: [
          Expanded(
            child: _buildOrderStatusCard(
              'orders.ongoing'.tr(),
              Icons.access_time_rounded,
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
          const SizedBox(width: 16),
          Expanded(
            child: _buildOrderStatusCard(
              'orders.completed'.tr(),
              Icons.check_circle_outline_rounded,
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
        ],
      ),
    );
  }

  Widget _buildAccountSection(bool isLoggedIn) {
    if (!isLoggedIn) return const SizedBox.shrink();

    return _buildSection(
      title: 'Account',
      child: Column(
        children: [
          _buildModernMenuItem(
            'profile.manage_address'.tr(),
            Icons.location_on_rounded,
            onTap: (context) {
              final userId = _extractUserId(_profileData);
              if (userId == null) {
                _showModernSnackBar(
                  'لم يتم العثور على رقم المستخدم',
                  AppColors.error,
                  Icons.error_outline_rounded,
                );
                return;
              }
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => ManageAddressScreen(usersId: userId),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildSupportSection() {
    return _buildSection(
      title: 'profile.support'.tr(),
      child: Column(
        children: [
          _buildModernMenuItem(
            'profile.about_us'.tr(),
            Icons.info_outline_rounded,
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
          _buildModernMenuItem(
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
          _buildModernMenuItem(
            'profile.terms_and_conditions'.tr(),
            Icons.description_outlined,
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
        ],
      ),
    );
  }

  Widget _buildSettingsSection(bool isLoggedIn) {
    return _buildSection(
      title: 'profile.settings'.tr(),
      child: Column(
        children: [
          _buildModernMenuItem(
            _currentLanguageName(context),
            Icons.language_rounded,
            onTap: (context) => _showLanguageSelection(),
          ),
          Obx(() {
            final themeController = Get.find<ThemeController>();
            return _buildModernMenuItem(
              themeController.currentThemeName,
              Icons.brightness_6_rounded,
              onTap: (context) => _showThemeSelection(),
            );
          }),
          // if (isLoggedIn)
          //   _buildModernMenuItem(
          //     'profile.security'.tr(),
          //     Icons.settings_rounded,
          //     onTap:
          //         (context) => Navigator.push(
          //           context,
          //           MaterialPageRoute(
          //             builder: (context) => const SettingsScreen(),
          //           ),
          //         ),
          //   ),
        ],
      ),
    );
  }

  Widget _buildSection({
    required String title,
    String? actionText,
    VoidCallback? onActionTap,
    required Widget child,
  }) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.getCardBackgroundColor(context),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppColors.getBorderColor(context).withValues(alpha: 0.1),
            blurRadius: 15,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                title,
                style: kAppTextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: AppColors.getPrimaryTextColor(context),
                ),
              ),
              if (actionText != null && onActionTap != null)
                GestureDetector(
                  onTap: () {
                    HapticFeedback.lightImpact();
                    onActionTap();
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      actionText,
                      style: kAppTextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 20),
          child,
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
      onTap: () {
        HapticFeedback.lightImpact();
        onTap();
      },
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              AppColors.primary.withValues(alpha: 0.1),
              AppColors.primary.withValues(alpha: 0.05),
            ],
          ),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.primary.withValues(alpha: 0.2)),
        ),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: AppColors.primary, size: 24),
            ),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: kAppTextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppColors.getPrimaryTextColor(context),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildModernMenuItem(
    String title,
    IconData icon, {
    Color? color,
    void Function(BuildContext)? onTap,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap:
              onTap != null
                  ? () {
                    HapticFeedback.lightImpact();
                    onTap(context);
                  }
                  : null,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.getSurfaceColor(context).withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: AppColors.getBorderColor(context).withValues(alpha: 0.1),
              ),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: (color ?? AppColors.primary).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    icon,
                    color: color ?? AppColors.primary,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    title,
                    style: kAppTextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                      color: color ?? AppColors.getPrimaryTextColor(context),
                    ),
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  color: AppColors.getHintTextColor(context),
                  size: 20,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSignOutButton() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20),
      child: SizedBox(
        width: double.infinity,
        child: ElevatedButton.icon(
          onPressed: () async {
            HapticFeedback.mediumImpact();
            final shouldSignOut = await showDialog<bool>(
              context: context,
              builder:
                  (context) => AlertDialog(
                    backgroundColor: AppColors.getCardBackgroundColor(context),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    title: Text(
                      'profile.sign_out_confirmation_title'.tr(),
                      style: kAppTextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: AppColors.getPrimaryTextColor(context),
                      ),
                    ),
                    content: Text(
                      'profile.sign_out_confirmation_message'.tr(),
                      style: kAppTextStyle(
                        fontSize: 14,
                        color: AppColors.getSecondaryTextColor(context),
                        height: 1.5,
                      ),
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(false),
                        child: Text(
                          'common.cancel'.tr(),
                          style: kAppTextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: AppColors.getSecondaryTextColor(context),
                          ),
                        ),
                      ),
                      ElevatedButton(
                        onPressed: () => Navigator.of(context).pop(true),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.error,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        child: Text(
                          'profile.sign_out'.tr(),
                          style: kAppTextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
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
            backgroundColor: Colors.transparent,
            foregroundColor: AppColors.error,
            elevation: 0,
            padding: const EdgeInsets.symmetric(vertical: 16),
            side: BorderSide(color: AppColors.error.withValues(alpha: 0.3)),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          icon: const Icon(Icons.logout_rounded),
          label: Text(
            'profile.sign_out'.tr(),
            style: kAppTextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: AppColors.error,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildErrorState() {
    return Center(
      child: Container(
        margin: const EdgeInsets.all(24),
        padding: const EdgeInsets.all(32),
        decoration: BoxDecoration(
          color: AppColors.getCardBackgroundColor(context),
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: AppColors.getBorderColor(context).withValues(alpha: 0.1),
              blurRadius: 15,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppColors.error.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.error_outline_rounded,
                size: 48,
                color: AppColors.error,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'profile.error_loading'.tr(),
              style: kAppTextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: AppColors.getPrimaryTextColor(context),
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            Text(
              _error!,
              style: kAppTextStyle(
                fontSize: 14,
                color: AppColors.getSecondaryTextColor(context),
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: () {
                HapticFeedback.lightImpact();
                _loadProfile();
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: const Icon(Icons.refresh_rounded),
              label: Text('common.retry'.tr()),
            ),
          ],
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
                  _buildSkeletonSection(),
                  const SizedBox(height: 24),
                  _buildSkeletonSection(),
                  const SizedBox(height: 24),
                  _buildSkeletonSection(),
                  const SizedBox(height: 24),
                  _buildSkeletonSection(),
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
    return Container(
      height: 220,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.primary, AppColors.primary.withValues(alpha: 0.8)],
        ),
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              Row(
                children: [
                  Container(
                    width: 80,
                    height: 20,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ],
              ),
              const Spacer(),
              Row(
                children: [
                  Container(
                    width: 60,
                    height: 60,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.3),
                      shape: BoxShape.circle,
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
                            color: Colors.white.withValues(alpha: 0.3),
                            borderRadius: BorderRadius.circular(9),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          width: 180,
                          height: 14,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(7),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSkeletonSection() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppColors.getCardBackgroundColor(context),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppColors.getBorderColor(context).withValues(alpha: 0.1),
            blurRadius: 15,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                width: 120,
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
          const SizedBox(height: 20),
          for (int i = 0; i < 3; i++) ...[
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.getSkeletonColor(
                  context,
                ).withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: AppColors.getSkeletonColor(context),
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Container(
                      height: 16,
                      decoration: BoxDecoration(
                        color: AppColors.getSkeletonColor(context),
                        borderRadius: BorderRadius.circular(8),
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
            ),
          ],
        ],
      ),
    );
  }
}
