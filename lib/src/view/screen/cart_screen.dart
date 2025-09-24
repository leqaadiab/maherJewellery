import 'dart:async';
import 'dart:convert';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:martfury/core/app_config.dart';
import 'package:martfury/src/service/cart_service.dart';
import 'package:martfury/src/service/currency_change_service.dart';
import 'package:martfury/src/service/language_change_service.dart';
import 'package:martfury/src/service/token_service.dart';
import 'package:martfury/src/theme/app_colors.dart';
import 'package:martfury/src/theme/app_fonts.dart';
import 'package:martfury/src/view/screen/search_screen.dart';
import 'package:martfury/src/view/screen/sign_in_screen.dart';
import 'package:martfury/src/view/screen/wishlist_screen.dart';

import '../../utils/app_network_image.dart';
import 'checkout_screen.dart';

class CartScreen extends StatefulWidget {
  const CartScreen({super.key});

  @override
  State<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends State<CartScreen> with TickerProviderStateMixin {
  final TextEditingController _promoCodeController = TextEditingController();
  bool _isLoading = true;
  bool _isUpdatingQuantity = false;
  String _error = '';
  List<dynamic> _cartItems = [];
  double _cartTotal = 0;
  int _itemCount = 0;

  // Animation controllers
  late AnimationController _fadeController;
  late AnimationController _slideController;
  late AnimationController _scaleController;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;
  late Animation<double> _scaleAnimation;

  final CartService _cartService = CartService();
  StreamSubscription<int>? _cartCountSubscription;
  StreamSubscription<String>? _currencyChangeSubscription;
  StreamSubscription<String>? _languageChangeSubscription;
  int _lastCartCount = 0;
  final Set<String> _deletingItems = <String>{};

  // Promo code state
  bool _isPromoExpanded = false;
  bool _isApplyingPromo = false;
  String _promoMessage = '';
  bool _promoSuccess = false;

  @override
  void initState() {
    super.initState();
    _initializeAnimations();
    _initializeCartData();
    _setupCartCountListener();
    _setupCurrencyChangeListener();
    _setupLanguageChangeListener();
    _loadCart();
  }

  void _initializeAnimations() {
    _fadeController = AnimationController(
      duration: const Duration(milliseconds: 500),
      vsync: this,
    );
    _slideController = AnimationController(
      duration: const Duration(milliseconds: 600),
      vsync: this,
    );
    _scaleController = AnimationController(
      duration: const Duration(milliseconds: 400),
      vsync: this,
    );

    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _fadeController, curve: Curves.easeInOut),
    );
    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 0.3),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(parent: _slideController, curve: Curves.easeOutCubic),
    );
    _scaleAnimation = Tween<double>(begin: 0.8, end: 1.0).animate(
      CurvedAnimation(parent: _scaleController, curve: Curves.elasticOut),
    );
  }

  // ===== Images helpers (absolute/relative) =====
  String _toAbsolute(String? pathOrUrl) {
    if (pathOrUrl == null) return '';
    final v = pathOrUrl.trim().replaceAll('"', '');
    if (v.isEmpty) return '';
    final lo = v.toLowerCase();
    if (lo.startsWith('http://') || lo.startsWith('https://')) return v;

    // relative -> use imagesBaseUrl from AppConfig
    final normalized = v.startsWith('/') ? v.substring(1) : v;
    return '${AppConfig.imagesBaseUrl}/$normalized';
  }

  List<String> _extractImages(dynamic imagesData) {
    if (imagesData == null) return [];
    try {
      if (imagesData is String) {
        final parsed = jsonDecode(imagesData);
        if (parsed is List) {
          return parsed.map((e) => _toAbsolute(e.toString())).toList();
        }
        return [_toAbsolute(imagesData)];
      }
      if (imagesData is List) {
        return imagesData.map((e) => _toAbsolute(e.toString())).toList();
      }
    } catch (_) {
      return [_toAbsolute(imagesData.toString())];
    }
    return [];
  }

  Future<void> _loadCart() async {
    if (!mounted) return;
    setState(() => _isLoading = true);

    try {
      final cart = await _cartService.getMyCartSummary();
      final items = await _cartService.getMyCartItemsForUi();

      if (!mounted) return;
      setState(() {
        _cartItems = items;
        _itemCount = items.length;
        final totalStr = cart?['total']?.toString() ?? '0';
        _cartTotal = double.tryParse(totalStr) ?? 0.0;
        _error = '';
      });

      // Start animations
      _fadeController.forward();
      _slideController.forward();
      Future.delayed(const Duration(milliseconds: 200), () {
        _scaleController.forward();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _cartItems = [];
        _itemCount = 0;
        _cartTotal = 0.0;
        _error = e.toString();
      });
    } finally {
      if (!mounted) return;
      setState(() => _isLoading = false);
    }
  }

  Future<void> _loadCartItems({bool showLoading = true}) async {
    if (!mounted) return;
    if (showLoading) {
      setState(() {
        _isLoading = true;
        _error = '';
      });
    }

    try {
      final items = await _cartService.getMyCartItemsForUi();
      final cart = await _cartService.getMyCartSummary();

      if (!mounted) return;
      setState(() {
        _cartItems = items;
        _itemCount = items.length;
        final totalStr = cart?['total']?.toString() ?? '0';
        _cartTotal = double.tryParse(totalStr) ?? 0.0;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _isLoading = false;
        _cartItems = [];
        _cartTotal = 0.0;
        _itemCount = 0;
      });
      if (mounted) {
        _showErrorSnackBar('Failed to load cart: $e');
      }
    }
  }

  Future<void> _initializeCartData() async {
    _lastCartCount = await CartService.getCartCount();
    _loadCartItems();
  }

  void _setupCartCountListener() {
    _cartCountSubscription = CartService.cartCountStream.listen((newCount) {
      _lastCartCount = newCount;
      if (mounted) _loadCart();
    });
  }

  void _setupCurrencyChangeListener() {
    _currencyChangeSubscription = CurrencyChangeService.currencyChangeStream
        .listen((_) {
          if (mounted) _loadCart();
        });
  }

  void _setupLanguageChangeListener() {
    _languageChangeSubscription = LanguageChangeService.languageChangeStream
        .listen((_) {
          if (mounted) _loadCart();
        });
  }

  bool _translationExists(String key) {
    final translatedText = key.tr();
    return translatedText != key;
  }

  @override
  void dispose() {
    _promoCodeController.dispose();
    _cartCountSubscription?.cancel();
    _currencyChangeSubscription?.cancel();
    _languageChangeSubscription?.cancel();
    _fadeController.dispose();
    _slideController.dispose();
    _scaleController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.getBackgroundColor(context),
      body: CustomScrollView(
        slivers: [
          _buildModernAppBar(),
          if (_isLoading) _buildLoadingSliverState(),
          if (!_isLoading && _error.isNotEmpty) _buildErrorSliverState(),
          if (!_isLoading && _error.isEmpty && _cartItems.isEmpty)
            _buildEmptySliverState(),
          if (!_isLoading && _error.isEmpty && _cartItems.isNotEmpty) ...[
            _buildCartItemsSliver(),
            // _buildPromoCodeSliver(),
            _buildSummarySliver(),
          ],
        ],
      ),
      bottomNavigationBar:
          (!_isLoading && _cartItems.isNotEmpty)
              ? _buildModernBottomBar()
              : null,
    );
  }

  Widget _buildAppBar(bool isRtl) {
    return SliverAppBar(
      expandedHeight: 100,
      floating: false,
      pinned: true,
      backgroundColor: Colors.white,
      elevation: 0,
      leading: IconButton(
        icon: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Colors.grey[100],
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(
            isRtl ? Icons.arrow_forward_ios : Icons.arrow_back_ios_new,
            color: Colors.grey[700],
            size: 20,
          ),
        ),
        onPressed: () => Navigator.pop(context),
      ),
      flexibleSpace: FlexibleSpaceBar(
        titlePadding: const EdgeInsets.only(bottom: 16, right: 48, left: 48),
        title: FadeTransition(
          opacity: _fadeAnimation,
          child: Text(
            'إتمام الطلب',
            style: kAppTextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF1E293B),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildModernAppBar() {
    return SliverAppBar(
      expandedHeight: 80,
      floating: false,
      pinned: true,
      backgroundColor: Colors.white,
      elevation: 0,
      leading: IconButton(
        icon: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.2),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(
            Icons.arrow_forward_ios,
            color: Colors.grey[700],
            size: 20,
          ),
        ),
        onPressed: () => Navigator.pop(context),
      ),
      actions: [
        Container(
          margin: const EdgeInsets.only(right: 6, left: 6),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.2),
            borderRadius: BorderRadius.circular(12),
          ),
          child: IconButton(
            icon: const Icon(Icons.search, color: Colors.black),
            onPressed:
                () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (context) => const SearchScreen()),
                ),
          ),
        ),
        Container(
          margin: const EdgeInsets.only(right: 6, left: 6),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.2),
            borderRadius: BorderRadius.circular(12),
          ),
          child: IconButton(
            icon: SvgPicture.asset(
              'assets/images/icons/wishlist.svg',
              width: 20,
              height: 20,
              colorFilter: const ColorFilter.mode(
                Colors.black,
                BlendMode.srcIn,
              ),
            ),
            onPressed:
                () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const WishlistScreen(),
                  ),
                ),
          ),
        ),
        Container(
          margin: const EdgeInsets.only(right: 6, left: 6),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.2),
            borderRadius: BorderRadius.circular(12),
          ),
          child: IconButton(
            icon: const Icon(Icons.refresh, color: Colors.black),
            onPressed: _loadCart,
          ),
        ),
      ],
      flexibleSpace: FlexibleSpaceBar(
        expandedTitleScale: 1.2,
        centerTitle: false,
        titlePadding: const EdgeInsets.only(left: 60, right: 60, bottom: 16),
        title: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'cart.cart'.tr(),
              style: kAppTextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: AppColors.getPrimaryTextColor(context),
              ),
            ),
            if (_itemCount > 0)
              Text(
                tr(
                  'cart.items_count',
                  namedArgs: {'count': _itemCount.toString()},
                ),
                style: kAppTextStyle(
                  fontSize: 14,
                  color: AppColors.getPrimaryTextColor(context),
                ),
              ),
          ],
        ),
        background: Container(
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
      ),
    );
  }

  Widget _buildCartItemsSliver() {
    return SliverList(
      delegate: SliverChildBuilderDelegate((context, index) {
        final item = _cartItems[index];
        final product = item['productsId'] ?? {};
        return FadeTransition(
          opacity: _fadeAnimation,
          child: SlideTransition(
            position: _slideAnimation,
            child: Padding(
              padding: EdgeInsets.only(
                left: 16,
                right: 16,
                bottom: 16,
                top: index == 0 ? 16 : 0,
              ),
              child: _buildModernCartItem(item, product, index),
            ),
          ),
        );
      }, childCount: _cartItems.length),
    );
  }

  Widget _buildModernCartItem(dynamic item, dynamic product, int index) {
    final rowId = item['id']?.toString() ?? '';
    final productId = product['id']?.toString() ?? '';
    final name = product['name']?.toString() ?? 'Unknown Product';
    final price = item['price']?.toString() ?? '0';
    final quantity = item['quantity'] as int? ?? 1;

    final images = _extractImages(product['images']);
    final imageUrl = images.isNotEmpty ? images.first : '';

    final variant = _buildVariantText(product);
    final priceFormatted = _formatPrice(price);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: AppColors.getCardBackgroundColor(context),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Material(
          color: Colors.transparent,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Enhanced Product Image
                Hero(
                  tag: 'cart_item_$rowId',
                  child: Container(
                    width: 80,
                    height: 80,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      color: AppColors.getSurfaceColor(context),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.1),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: AppNetworkImage(
                        imageUrl,
                        fit: BoxFit.cover,
                        errorBuilder:
                            (context, error, stackTrace) => Container(
                              decoration: BoxDecoration(
                                color: Colors.grey[100],
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Icon(
                                Icons.image_not_supported_outlined,
                                color: AppColors.getHintTextColor(context),
                                size: 28,
                              ),
                            ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 16),

                // Product Details
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        style: kAppTextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: AppColors.getPrimaryTextColor(context),
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),

                      if (variant.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.primary.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            variant,
                            style: kAppTextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: AppColors.primary,
                            ),
                          ),
                        ),
                      ],

                      const SizedBox(height: 8),

                      // Price and Quantity Row
                      Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          // Price with Riyal Symbol
                          Directionality(
                            textDirection: Directionality.of(context),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  priceFormatted,
                                  style: kAppTextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.primary,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                SvgPicture.asset(
                                  'assets/svg/Saudi_Riyal_Symbol.svg',
                                  width: 16,
                                  height: 16,
                                  colorFilter: const ColorFilter.mode(
                                    AppColors.primary,
                                    BlendMode.srcIn,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 8),

                          // Modern Quantity Controls
                          Container(
                            decoration: BoxDecoration(
                              color: AppColors.getSurfaceColor(context),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: AppColors.getBorderColor(
                                  context,
                                ).withValues(alpha: 0.3),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _buildQuantityButton(
                                  icon: Icons.remove,
                                  onTap:
                                      () => _handleQuantityChange(
                                        rowId,
                                        productId,
                                        quantity,
                                        quantity - 1,
                                      ),
                                ),
                                Container(
                                  width: 50,
                                  height: 36,
                                  alignment: Alignment.center,
                                  child: Text(
                                    quantity.toString(),
                                    style: kAppTextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.getPrimaryTextColor(
                                        context,
                                      ),
                                    ),
                                  ),
                                ),
                                _buildQuantityButton(
                                  icon: Icons.add,
                                  onTap:
                                      () => _handleQuantityChange(
                                        rowId,
                                        productId,
                                        quantity,
                                        quantity + 1,
                                      ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                // Delete Button
                Container(
                  margin: const EdgeInsets.only(left: 8),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap:
                          _deletingItems.contains(rowId)
                              ? null
                              : () =>
                                  _showRemoveItemConfirmation(rowId, productId),
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: AppColors.error.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child:
                            _deletingItems.contains(rowId)
                                ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: Center(
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      valueColor: AlwaysStoppedAnimation<Color>(
                                        AppColors.error,
                                      ),
                                    ),
                                  ),
                                )
                                : const Icon(
                                  Icons.delete_outline,
                                  color: AppColors.error,
                                  size: 20,
                                ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildQuantityButton({
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(8)),
          child: Icon(
            icon,
            size: 18,
            color: AppColors.getPrimaryTextColor(context),
          ),
        ),
      ),
    );
  }

  // Widget _buildPromoCodeSliver() {
  //   return SliverToBoxAdapter(
  //     child: Padding(
  //       padding: const EdgeInsets.symmetric(horizontal: 16),
  //       child: ScaleTransition(
  //         scale: _scaleAnimation,
  //         child: AnimatedContainer(
  //           duration: const Duration(milliseconds: 300),
  //           margin: const EdgeInsets.only(bottom: 16),
  //           decoration: BoxDecoration(
  //             color: AppColors.getCardBackgroundColor(context),
  //             borderRadius: BorderRadius.circular(20),
  //             boxShadow: [
  //               BoxShadow(
  //                 color: Colors.black.withValues(alpha:0.05),
  //                 blurRadius: 10,
  //                 offset: const Offset(0, 2),
  //               ),
  //             ],
  //           ),
  //           child: Column(
  //             children: [
  //               Material(
  //                 color: Colors.transparent,
  //                 child: InkWell(
  //                   borderRadius: BorderRadius.circular(20),
  //                   onTap: () {
  //                     setState(() {
  //                       _isPromoExpanded = !_isPromoExpanded;
  //                     });
  //                   },
  //                   child: Padding(
  //                     padding: const EdgeInsets.all(16),
  //                     child: Row(
  //                       children: [
  //                         Container(
  //                           padding: const EdgeInsets.all(8),
  //                           decoration: BoxDecoration(
  //                             color: AppColors.primary.withValues(alpha:0.1),
  //                             borderRadius: BorderRadius.circular(8),
  //                           ),
  //                           child: Icon(
  //                             Icons.local_offer_outlined,
  //                             color: AppColors.primary,
  //                             size: 20,
  //                           ),
  //                         ),
  //                         const SizedBox(width: 12),
  //                         Expanded(
  //                           child: Text(
  //                             'cart.promo_code'.tr(),
  //                             style: kAppTextStyle(
  //                               fontSize: 16,
  //                               fontWeight: FontWeight.w600,
  //                               color: AppColors.getPrimaryTextColor(context),
  //                             ),
  //                           ),
  //                         ),
  //                         AnimatedRotation(
  //                           duration: const Duration(milliseconds: 200),
  //                           turns: _isPromoExpanded ? 0.5 : 0,
  //                           child: Icon(
  //                             Icons.keyboard_arrow_down,
  //                             color: AppColors.getSecondaryTextColor(context),
  //                           ),
  //                         ),
  //                       ],
  //                     ),
  //                   ),
  //                 ),
  //               ),
  //               AnimatedContainer(
  //                 duration: const Duration(milliseconds: 300),
  //                 height: _isPromoExpanded ? null : 0,
  //                 child:
  //                     _isPromoExpanded
  //                         ? Padding(
  //                           padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
  //                           child: Column(
  //                             children: [
  //                               Row(
  //                                 children: [
  //                                   Expanded(
  //                                     child: Container(
  //                                       decoration: BoxDecoration(
  //                                         color: AppColors.getSurfaceColor(
  //                                           context,
  //                                         ),
  //                                         borderRadius: BorderRadius.circular(
  //                                           12,
  //                                         ),
  //                                         border: Border.all(
  //                                           color: AppColors.getBorderColor(
  //                                             context,
  //                                           ).withValues(alpha:0.3),
  //                                         ),
  //                                       ),
  //                                       child: TextField(
  //                                         controller: _promoCodeController,
  //                                         decoration: InputDecoration(
  //                                           hintText:
  //                                               'cart.enter_promo_code'.tr(),
  //                                           border: InputBorder.none,
  //                                           contentPadding:
  //                                               const EdgeInsets.all(16),
  //                                           hintStyle: kAppTextStyle(
  //                                             color: AppColors.getHintTextColor(
  //                                               context,
  //                                             ),
  //                                           ),
  //                                         ),
  //                                         style: kAppTextStyle(
  //                                           fontSize: 16,
  //                                           color:
  //                                               AppColors.getPrimaryTextColor(
  //                                                 context,
  //                                               ),
  //                                         ),
  //                                       ),
  //                                     ),
  //                                   ),
  //                                   const SizedBox(width: 12),
  //                                   ElevatedButton(
  //                                     onPressed:
  //                                         _isApplyingPromo
  //                                             ? null
  //                                             : _applyPromoCode,
  //                                     style: ElevatedButton.styleFrom(
  //                                       backgroundColor: AppColors.primary,
  //                                       foregroundColor: Colors.black,
  //                                       padding: const EdgeInsets.symmetric(
  //                                         horizontal: 20,
  //                                         vertical: 16,
  //                                       ),
  //                                       shape: RoundedRectangleBorder(
  //                                         borderRadius: BorderRadius.circular(
  //                                           12,
  //                                         ),
  //                                       ),
  //                                       elevation: 0,
  //                                     ),
  //                                     child:
  //                                         _isApplyingPromo
  //                                             ? const SizedBox(
  //                                               width: 20,
  //                                               height: 20,
  //                                               child: CircularProgressIndicator(
  //                                                 strokeWidth: 2,
  //                                                 valueColor:
  //                                                     AlwaysStoppedAnimation<
  //                                                       Color
  //                                                     >(Colors.black),
  //                                               ),
  //                                             )
  //                                             : Text(
  //                                               'cart.apply'.tr(),
  //                                               style: kAppTextStyle(
  //                                                 fontSize: 14,
  //                                                 fontWeight: FontWeight.w600,
  //                                                 color: Colors.black,
  //                                               ),
  //                                             ),
  //                                   ),
  //                                 ],
  //                               ),
  //                               if (_promoMessage.isNotEmpty) ...[
  //                                 const SizedBox(height: 12),
  //                                 Container(
  //                                   padding: const EdgeInsets.all(12),
  //                                   decoration: BoxDecoration(
  //                                     color:
  //                                         _promoSuccess
  //                                             ? AppColors.success.withValues(alpha:
  //                                               0.1,
  //                                             )
  //                                             : AppColors.error.withValues(alpha:
  //                                               0.1,
  //                                             ),
  //                                     borderRadius: BorderRadius.circular(8),
  //                                   ),
  //                                   child: Row(
  //                                     children: [
  //                                       Icon(
  //                                         _promoSuccess
  //                                             ? Icons.check_circle_outline
  //                                             : Icons.error_outline,
  //                                         color:
  //                                             _promoSuccess
  //                                                 ? AppColors.success
  //                                                 : AppColors.error,
  //                                         size: 20,
  //                                       ),
  //                                       const SizedBox(width: 8),
  //                                       Expanded(
  //                                         child: Text(
  //                                           _promoMessage,
  //                                           style: kAppTextStyle(
  //                                             fontSize: 14,
  //                                             color:
  //                                                 _promoSuccess
  //                                                     ? AppColors.success
  //                                                     : AppColors.error,
  //                                           ),
  //                                         ),
  //                                       ),
  //                                     ],
  //                                   ),
  //                                 ),
  //                               ],
  //                             ],
  //                           ),
  //                         )
  //                         : null,
  //               ),
  //             ],
  //           ),
  //         ),
  //       ),
  //     ),
  //   );
  // }

  Widget _buildSummarySliver() {
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 100),
        child: ScaleTransition(
          scale: _scaleAnimation,
          child: Container(
            decoration: BoxDecoration(
              color: AppColors.getCardBackgroundColor(context),
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 15,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'cart.order_summary'.tr(),
                    style: kAppTextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: AppColors.getPrimaryTextColor(context),
                    ),
                  ),
                  const SizedBox(height: 16),

                  _buildSummaryRow(
                    'cart.subtotal'.tr(
                      namedArgs: {'count': _itemCount.toString()},
                    ),
                    _formatPrice(_cartTotal.toString()),
                    isSubtotal: true,
                  ),

                  // _buildSummaryRow(
                  //   'cart.shipping'.tr(),
                  //   'cart.free'.tr(),
                  //   color: AppColors.success,
                  // ),
                  const SizedBox(height: 12),
                  Divider(
                    color: AppColors.getBorderColor(
                      context,
                    ).withValues(alpha: 0.3),
                    thickness: 1,
                  ),
                  const SizedBox(height: 12),

                  _buildSummaryRow(
                    'cart.total'.tr(),
                    _formatPrice(_cartTotal.toString()),
                    isTotal: true,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSummaryRow(
    String title,
    String value, {
    bool isSubtotal = false,
    bool isTotal = false,
    Color? color,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Directionality(
        textDirection: Directionality.of(context),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              title,
              style: kAppTextStyle(
                fontSize: isTotal ? 16 : 14,
                fontWeight: isTotal ? FontWeight.bold : FontWeight.normal,
                color:
                    isTotal
                        ? AppColors.getPrimaryTextColor(context)
                        : AppColors.getSecondaryTextColor(context),
              ),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  value,
                  style: kAppTextStyle(
                    fontSize: isTotal ? 20 : 16,
                    fontWeight: isTotal ? FontWeight.bold : FontWeight.w600,
                    color:
                        color ??
                        (isTotal
                            ? AppColors.primary
                            : AppColors.getPrimaryTextColor(context)),
                  ),
                ),
                const SizedBox(width: 4),
                SvgPicture.asset(
                  'assets/svg/Saudi_Riyal_Symbol.svg',
                  width: isTotal ? 20 : 16, // Match text size
                  height: isTotal ? 20 : 16,
                  colorFilter: ColorFilter.mode(
                    color ??
                        (isTotal
                            ? AppColors.primary
                            : AppColors.getPrimaryTextColor(context)),
                    BlendMode.srcIn,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildModernBottomBar() {
    return Container(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        MediaQuery.of(context).padding.bottom + 16,
      ),
      decoration: BoxDecoration(
        color: AppColors.getCardBackgroundColor(context),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.1),
            blurRadius: 20,
            offset: const Offset(0, -5),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Quick total display
            Directionality(
              textDirection: Directionality.of(context),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'cart.total'.tr(),
                    style: kAppTextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                      color: AppColors.getSecondaryTextColor(context),
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _formatPrice(_cartTotal.toString()),
                        style: kAppTextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: AppColors.primary,
                        ),
                      ),
                      const SizedBox(width: 6),
                      SvgPicture.asset(
                        'assets/svg/Saudi_Riyal_Symbol.svg',
                        width: 20,
                        height: 20,
                        colorFilter: const ColorFilter.mode(
                          AppColors.primary,
                          BlendMode.srcIn,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Enhanced Checkout Button
            Container(
              width: double.infinity,
              height: 56,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    AppColors.primary,
                    AppColors.primary.withValues(alpha: 0.8),
                  ],
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                ),
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.primary.withValues(alpha: 0.3),
                    blurRadius: 15,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: !_isUpdatingQuantity ? _handleCheckoutPressed : null,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (_isUpdatingQuantity)
                          const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                Colors.black,
                              ),
                            ),
                          )
                        else ...[
                          const Icon(
                            Icons.shopping_bag_outlined,
                            color: Colors.black,
                            size: 24,
                          ),
                          const SizedBox(width: 12),
                          Text(
                            'cart.proceed_to_checkout'.tr(),
                            style: kAppTextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: Colors.black,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLoadingSliverState() {
    return SliverFillRemaining(
      child: Column(
        children: [
          const SizedBox(height: 20),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                ..._buildCartItemsSkeletons(),
                const SizedBox(height: 20),
                _buildTotalSectionSkeleton(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorSliverState() {
    return SliverFillRemaining(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: AppColors.error.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.error_outline,
                  size: 48,
                  color: AppColors.error,
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'cart.error_loading'.tr(),
                style: kAppTextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: AppColors.getPrimaryTextColor(context),
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                _error,
                style: kAppTextStyle(
                  fontSize: 14,
                  color: AppColors.getSecondaryTextColor(context),
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: _loadCartItems,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 32,
                    vertical: 16,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  elevation: 0,
                ),
                child: Text(
                  'common.retry'.tr(),
                  style: kAppTextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: Colors.black,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptySliverState() {
    return SliverFillRemaining(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(32),
                decoration: BoxDecoration(
                  color: AppColors.getSurfaceColor(context),
                  shape: BoxShape.circle,
                ),
                child: SvgPicture.asset(
                  'assets/images/icons/cart.svg',
                  width: 64,
                  height: 64,
                  colorFilter: ColorFilter.mode(
                    AppColors.getHintTextColor(context),
                    BlendMode.srcIn,
                  ),
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'cart.empty_cart'.tr(),
                style: kAppTextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: AppColors.getPrimaryTextColor(context),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'cart.continue_shopping'.tr(),
                style: kAppTextStyle(
                  fontSize: 16,
                  color: AppColors.getSecondaryTextColor(context),
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 32),
              ElevatedButton(
                onPressed: () => Navigator.pop(context),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 32,
                    vertical: 16,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  elevation: 0,
                ),
                child: Text(
                  'cart.start_shopping'.tr(),
                  style: kAppTextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: Colors.black,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ===== Helper Methods =====
  String _buildVariantText(dynamic product) {
    final List<String> variants = [];

    if (product is Map<String, dynamic>) {
      final caliber = product['calibersId'];
      if (caliber is Map<String, dynamic>) {
        final caliberName = caliber['name'];
        if (caliberName != null) variants.add('$caliberName');
      }

      final color = product['colorsId'];
      if (color is Map<String, dynamic>) {
        final colorName = color['name'];
        if (colorName != null) variants.add('$colorName');
      }

      final stones = product['stones'];
      if (stones is List && stones.isNotEmpty) {
        final firstStone = stones.first;
        if (firstStone is Map<String, dynamic>) {
          final stoneName = firstStone['name'];
          if (stoneName != null) variants.add('$stoneName');
        }
      }
    }

    return variants.join(' • ');
  }

  String _formatPrice(String price) {
    try {
      final amount = double.parse(price);
      final formatter = NumberFormat.currency(
        locale: 'en_US',
        symbol: '',
        decimalDigits: 2,
      );
      return formatter.format(amount);
    } catch (_) {
      return '0.00';
    }
  }

  void _showErrorSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, style: kAppTextStyle()),
        backgroundColor: AppColors.error,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  void _showSuccessSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, style: kAppTextStyle()),
        backgroundColor: AppColors.success,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  Future<void> _applyPromoCode() async {
    if (_promoCodeController.text.trim().isEmpty) {
      setState(() {
        _promoMessage = 'cart.enter_valid_promo'.tr();
        _promoSuccess = false;
      });
      return;
    }

    setState(() {
      _isApplyingPromo = true;
      _promoMessage = '';
    });

    // Add haptic feedback
    HapticFeedback.lightImpact();

    try {
      // Simulate API call - replace with your actual promo code service
      await Future.delayed(const Duration(seconds: 1));

      // Mock success/failure
      final success =
          _promoCodeController.text.trim().toLowerCase() == 'save10';

      setState(() {
        _promoMessage =
            success
                ? 'cart.promo_applied_successfully'.tr()
                : 'cart.invalid_promo_code'.tr();
        _promoSuccess = success;
      });

      if (success) {
        // Reload cart to show updated pricing
        _loadCart();
        HapticFeedback.mediumImpact();
      }
    } catch (e) {
      setState(() {
        _promoMessage = 'cart.promo_error'.tr();
        _promoSuccess = false;
      });
    } finally {
      setState(() => _isApplyingPromo = false);
    }
  }

  Future<void> _handleQuantityChange(
    String rowId,
    String productId,
    int currentQty,
    int newQty,
  ) async {
    if (newQty < 0) return;

    // Add haptic feedback
    HapticFeedback.selectionClick();

    setState(() => _isUpdatingQuantity = true);

    try {
      await _cartService.setCartItemQuantityExact(
        cartItemId: int.parse(rowId),
        productId: int.parse(productId),
        currentQty: currentQty,
        newQty: newQty,
      );
      await _loadCart();

      // Success haptic feedback
      HapticFeedback.lightImpact();
    } on AuthRequiredException {
      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const SignInScreen()),
      );
    } catch (e) {
      if (!mounted) return;
      _showErrorSnackBar('Failed to update quantity: $e');
    } finally {
      if (mounted) setState(() => _isUpdatingQuantity = false);
    }
  }

  Future<void> _showRemoveItemConfirmation(
    String rowId,
    String productId,
  ) async {
    // Add haptic feedback
    HapticFeedback.mediumImpact();

    final shouldRemove = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: AppColors.getCardBackgroundColor(context),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.error.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.delete_outline,
                  color: AppColors.error,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'cart.remove_item_confirm'.tr(),
                  style: kAppTextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: AppColors.getPrimaryTextColor(context),
                  ),
                ),
              ),
            ],
          ),
          content: Text(
            'cart.remove_item_confirm_message'.tr(),
            style: kAppTextStyle(
              fontSize: 16,
              color: AppColors.getSecondaryTextColor(context),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: Text(
                'common.cancel'.tr(),
                style: kAppTextStyle(
                  fontSize: 16,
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
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                elevation: 0,
              ),
              child: Text(
                'common.remove'.tr(),
                style: kAppTextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        );
      },
    );

    if (shouldRemove == true) {
      _removeCartItem(rowId, productId);
    }
  }

  Future<void> _removeCartItem(String rowId, String productId) async {
    final cartItemId = int.tryParse(rowId);
    if (cartItemId == null) {
      _showErrorSnackBar('cart.failed_to_remove'.tr());
      return;
    }

    setState(() => _deletingItems.add(rowId));

    try {
      await _cartService.removeCartItem(cartItemId);
      await _cartService.syncBadgeWithServer();
      await _loadCart();

      if (mounted) {
        _showSuccessSnackBar('cart.item_removed'.tr());
        // Success haptic feedback
        HapticFeedback.mediumImpact();
      }
    } on AuthRequiredException {
      if (mounted) {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (context) => const SignInScreen()),
        );
      }
    } catch (_) {
      if (mounted) {
        _showErrorSnackBar('cart.failed_to_remove'.tr());
      }
    } finally {
      if (mounted) setState(() => _deletingItems.remove(rowId));
    }
  }

  Future<void> _handleCheckoutPressed() async {
    // Add haptic feedback
    HapticFeedback.mediumImpact();

    if (AppConfig.enableGuestCheckout) {
      await _proceedToCheckout();
    } else {
      final token = await TokenService.getToken();
      if (token != null) {
        await _proceedToCheckout();
      } else {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (context) => const SignInScreen()),
        );
      }
    }
  }

  Future<void> _proceedToCheckout() async {
    final navigator = Navigator.of(context);
    navigator.push(
      MaterialPageRoute(builder: (context) => const CheckoutScreen()),
    );
  }

  // ===== Skeleton Loading Widgets =====
  List<Widget> _buildCartItemsSkeletons() {
    return List.generate(
      3,
      (index) => Column(
        children: [_buildCartItemSkeleton(), const SizedBox(height: 16)],
      ),
    );
  }

  Widget _buildCartItemSkeleton() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.getCardBackgroundColor(context),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              color: AppColors.getSkeletonColor(context),
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: double.infinity,
                  height: 18,
                  decoration: BoxDecoration(
                    color: AppColors.getSkeletonColor(context),
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  width: 100,
                  height: 24,
                  decoration: BoxDecoration(
                    color: AppColors.getSkeletonColor(context),
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  width: 80,
                  height: 20,
                  decoration: BoxDecoration(
                    color: AppColors.getSkeletonColor(context),
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                const SizedBox(height: 8),

                Container(
                  height: 36,
                  width: 122,
                  decoration: BoxDecoration(
                    color: AppColors.getSkeletonColor(context),
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppColors.getSkeletonColor(context),
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTotalSectionSkeleton() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.getCardBackgroundColor(context),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 15,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 120,
            height: 20,
            decoration: BoxDecoration(
              color: AppColors.getSkeletonColor(context),
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                width: 80,
                height: 16,
                decoration: BoxDecoration(
                  color: AppColors.getSkeletonColor(context),
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              Container(
                width: 100,
                height: 16,
                decoration: BoxDecoration(
                  color: AppColors.getSkeletonColor(context),
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                width: 60,
                height: 16,
                decoration: BoxDecoration(
                  color: AppColors.getSkeletonColor(context),
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              Container(
                width: 50,
                height: 16,
                decoration: BoxDecoration(
                  color: AppColors.getSkeletonColor(context),
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Container(
            width: double.infinity,
            height: 24,
            decoration: BoxDecoration(
              color: AppColors.getSkeletonColor(context),
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ],
      ),
    );
  }
}
