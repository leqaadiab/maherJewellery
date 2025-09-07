import 'dart:async';
import 'dart:convert';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:martfury/core/app_config.dart';
import 'package:martfury/src/service/cart_service.dart';
import 'package:martfury/src/service/currency_change_service.dart';
import 'package:martfury/src/service/language_change_service.dart';
import 'package:martfury/src/service/token_service.dart';
import 'package:martfury/src/theme/app_colors.dart';
import 'package:martfury/src/theme/app_fonts.dart';
import 'package:martfury/src/view/screen/checkout_screen.dart';
import 'package:martfury/src/view/screen/search_screen.dart';
import 'package:martfury/src/view/screen/sign_in_screen.dart';
import 'package:martfury/src/view/screen/wishlist_screen.dart';

class CartScreen extends StatefulWidget {
  const CartScreen({super.key});

  @override
  State<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends State<CartScreen> {
  final TextEditingController _promoCodeController = TextEditingController();
  bool _isLoading = true;
  bool _isUpdatingQuantity = false;
  String _error = '';
  List<dynamic> _cartItems = [];
  double _cartTotal = 0;
  int _itemCount = 0;

  final CartService _cartService = CartService();
  StreamSubscription<int>? _cartCountSubscription;
  StreamSubscription<String>? _currencyChangeSubscription;
  StreamSubscription<String>? _languageChangeSubscription;
  int _lastCartCount = 0;
  final Set<String> _deletingItems = <String>{};

  @override
  void initState() {
    super.initState();
    _initializeCartData();
    _setupCartCountListener();
    _setupCurrencyChangeListener();
    _setupLanguageChangeListener();
    _loadCart();
  }

  String _buildImageUrl(String imageFilename) {
    if (imageFilename.isEmpty) return '';
    if (imageFilename.startsWith('http://') ||
        imageFilename.startsWith('https://')) {
      return imageFilename;
    }
    const base = 'https://maherjewellery.com.sa:4000';
    return '$base/uploads/${imageFilename.replaceAll('"', '').trim()}';
  }

  List<String> _extractImages(dynamic imagesData) {
    if (imagesData == null) return [];
    try {
      if (imagesData is String) {
        final List<dynamic> parsed = jsonDecode(imagesData);
        return parsed.map((e) => _buildImageUrl(e.toString())).toList();
      }
      if (imagesData is List) {
        return imagesData.map((e) => _buildImageUrl(e.toString())).toList();
      }
    } catch (_) {}
    return [];
  }

  Future<void> _loadCart() async {
    if (!mounted) return; // لو الشاشة مش موجودة خلاص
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
      });
    } catch (e) {
      debugPrint("Error loading cart: $e");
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to load cart: $e', style: kAppTextStyle()),
            backgroundColor: AppColors.error,
          ),
        );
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
      if (mounted) _loadCart(); // <= was _loadCartItems(...)
    });
  }

  void _setupCurrencyChangeListener() {
    _currencyChangeSubscription = CurrencyChangeService.currencyChangeStream
        .listen((_) {
          if (mounted) _loadCart(); // <= was _loadCartItems(...)
        });
  }

  void _setupLanguageChangeListener() {
    _languageChangeSubscription = LanguageChangeService.languageChangeStream
        .listen((_) {
          if (mounted) _loadCart(); // <= was _loadCartItems(...)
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
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.getBackgroundColor(context),
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new, color: Colors.black),
          onPressed: () => Navigator.pop(context, true),
        ),
        title: Text(
          'cart.cart'.tr(),
          style: kAppTextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: Colors.black,
          ),
        ),
        centerTitle: false,
        actions: [
          IconButton(
            icon: const Icon(Icons.search, color: Colors.black),
            onPressed:
                () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (context) => const SearchScreen()),
                ),
          ),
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
            onPressed:
                () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const WishlistScreen(),
                  ),
                ),
          ),
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.black),
            onPressed: _loadCart,
          ),
        ],
      ),
      body:
          _isLoading
              ? _buildLoadingState()
              : _error.isNotEmpty
              ? _buildErrorState()
              : _cartItems.isEmpty
              ? _buildEmptyState()
              : _buildCartContent(),
    );
  }

  Widget _buildErrorState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            'cart.error_loading'.tr(),
            style: kAppTextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w500,
              color: AppColors.error,
            ),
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
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: _loadCartItems,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(6),
              ),
              elevation: 0,
            ),
            child: Text(
              'common.retry'.tr(),
              style: kAppTextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: Colors.black,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: AppColors.getSurfaceColor(context),
              shape: BoxShape.circle,
            ),
            child: SvgPicture.asset(
              'assets/images/icons/cart.svg',
              width: 48,
              height: 48,
              colorFilter: ColorFilter.mode(
                AppColors.getHintTextColor(context),
                BlendMode.srcIn,
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'cart.empty_cart'.tr(),
            style: kAppTextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: AppColors.getPrimaryTextColor(context),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'cart.continue_shopping'.tr(),
            style: kAppTextStyle(
              fontSize: 14,
              color: AppColors.getSecondaryTextColor(context),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCartContent() {
    return Column(
      children: [
        // Free shipping banner
        Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: AppColors.getPrimaryTextColor(context),
            borderRadius: const BorderRadius.only(
              bottomLeft: Radius.circular(10),
              bottomRight: Radius.circular(10),
            ),
          ),
          child: Column(
            children: [
              Container(
                height: 10,
                decoration: const BoxDecoration(
                  color: AppColors.primary,
                  borderRadius: BorderRadius.only(
                    bottomLeft: Radius.circular(10),
                    bottomRight: Radius.circular(10),
                  ),
                ),
              ),
              if (_translationExists('cart.free_shipping')) ...[
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.local_shipping_outlined,
                      color: AppColors.getCardBackgroundColor(context),
                      size: 18,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'cart.free_shipping'.tr(),
                      style: kAppTextStyle(
                        color: AppColors.getCardBackgroundColor(context),
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
              ],
            ],
          ),
        ),

        // Cart items list
        Expanded(
          child: Column(
            children: [
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: _cartItems.length,
                  itemBuilder: (context, index) {
                    final item = _cartItems[index];
                    final product = item['productsId'] ?? {};

                    return Column(
                      children: [
                        _buildCartItem(item, product),
                        const SizedBox(height: 12),
                      ],
                    );
                  },
                ),
              ),

              // Bottom section with totals and checkout
              _buildBottomSection(),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCartItem(dynamic item, dynamic product) {
    final rowId = item['id']?.toString() ?? '';
    final productId = product['id']?.toString() ?? '';
    final name = product['name']?.toString() ?? 'Unknown Product';
    final price = item['price']?.toString() ?? '0';
    final quantity = item['quantity'] as int? ?? 1;

    // final imageUrl = _getFirstImage(imagesData);
    final variant = _buildVariantText(product);
    final priceFormatted = _formatPrice(price);
    // final product = item['productsId'] as Map<String, dynamic>? ?? {};
    final images = _extractImages(product['images']);
    final imageUrl = images.isNotEmpty ? images.first : '';
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.getCardBackgroundColor(context),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.getBorderColor(context)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Product image
          Container(
            width: 70,
            height: 70,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(6),
              color: AppColors.getSurfaceColor(context),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Image.network(
                imageUrl,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) {
                  return Icon(
                    Icons.image_not_supported_outlined,
                    color: AppColors.getHintTextColor(context),
                    size: 24,
                  );
                },
              ),
            ),
          ),
          const SizedBox(width: 10),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: kAppTextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                    color: AppColors.getPrimaryTextColor(context),
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),

                if (variant.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.getSurfaceColor(context),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      variant,
                      style: kAppTextStyle(
                        fontSize: 12,
                        color: AppColors.getSecondaryTextColor(context),
                      ),
                    ),
                  ),
                ],

                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            priceFormatted,
                            style: kAppTextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: AppColors.primary,
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Quantity controls
                    Container(
                      height: 30,
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: AppColors.getBorderColor(context),
                        ),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // Decrease button
                          SizedBox(
                            width: 30,
                            height: 30,
                            child: IconButton(
                              icon: const Icon(Icons.remove, size: 16),
                              onPressed:
                                  () => _handleQuantityChange(
                                    rowId,
                                    productId,
                                    quantity,
                                    quantity - 1,
                                  ),

                              padding: EdgeInsets.zero,
                            ),
                          ),

                          // Quantity display
                          Container(
                            width: 40,
                            alignment: Alignment.center,
                            child: Text(
                              quantity.toString(),
                              style: kAppTextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),

                          // Increase button
                          SizedBox(
                            width: 30,
                            height: 30,
                            child: IconButton(
                              icon: const Icon(Icons.add, size: 16),
                              onPressed:
                                  () => _handleQuantityChange(
                                    rowId,
                                    productId,
                                    quantity,
                                    quantity + 1,
                                  ),

                              padding: EdgeInsets.zero,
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

          // Delete button
          SizedBox(
            width: 36,
            height: 36,
            child: IconButton(
              icon:
                  _deletingItems.contains(rowId)
                      ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            AppColors.error,
                          ),
                        ),
                      )
                      : const Icon(
                        Icons.delete_outline,
                        color: AppColors.error,
                        size: 18,
                      ),
              onPressed:
                  _deletingItems.contains(rowId)
                      ? null
                      : () => _showRemoveItemConfirmation(rowId, productId),
              padding: EdgeInsets.zero,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomSection() {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.getBackgroundColor(context),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.1),
            blurRadius: 8,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
        child: Column(
          children: [
            // Totals section
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.getCardBackgroundColor(context),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.getBorderColor(context)),
              ),
              child: Column(
                children: [
                  // Subtotal
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'cart.subtotal'.tr(
                          namedArgs: {'count': _itemCount.toString()},
                        ),
                        style: kAppTextStyle(
                          fontSize: 16,
                          color: AppColors.getSecondaryTextColor(context),
                        ),
                      ),
                      Text(
                        _formatPrice(_cartTotal.toString()),
                        style: kAppTextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                          color: AppColors.getPrimaryTextColor(context),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 8),
                  const Divider(),
                  const SizedBox(height: 8),

                  // Total
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'cart.total'.tr(),
                        style: kAppTextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: AppColors.getPrimaryTextColor(context),
                        ),
                      ),
                      Text(
                        _formatPrice(_cartTotal.toString()),
                        style: kAppTextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                          color: AppColors.primary,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // Checkout button
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: !_isUpdatingQuantity ? _handleCheckoutPressed : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  elevation: 0,
                ),
                child: Text(
                  'cart.proceed_to_checkout'.tr(),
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
    );
  }

  String _buildVariantText(dynamic product) {
    final List<String> variants = [];

    if (product is Map<String, dynamic>) {
      final caliber = product['calibersId'];
      if (caliber is Map<String, dynamic>) {
        final caliberName = caliber['name'];
        if (caliberName != null) {
          variants.add(caliberName.toString());
        }
      }

      final color = product['colorsId'];
      if (color is Map<String, dynamic>) {
        final colorName = color['name'];
        if (colorName != null) {
          variants.add(colorName.toString());
        }
      }

      final stones = product['stones'];
      if (stones is List<dynamic> && stones.isNotEmpty) {
        final firstStone = stones.first;
        if (firstStone is Map<String, dynamic>) {
          final stoneName = firstStone['name'];
          if (stoneName != null) {
            variants.add(stoneName.toString());
          }
        }
      }
    }

    return variants.join(' • ');
  }

  String _formatPrice(String price) {
    try {
      final amount = double.parse(price);
      return '${amount.toStringAsFixed(2)} SAR';
    } catch (e) {
      return '0.00 SAR';
    }
  }

  Future<void> _handleQuantityChange(
    String rowId,
    String productId,
    int currentQty,
    int newQty,
  ) async {
    if (newQty < 0) return;
    setState(() => _isUpdatingQuantity = true);

    try {
      await _cartService.setCartItemQuantityExact(
        cartItemId: int.parse(rowId),
        productId: int.parse(productId),
        currentQty: currentQty,
        newQty: newQty,
      );
      await _loadCart(); // refresh totals + items from server
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to update quantity: $e'),
          backgroundColor: AppColors.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _isUpdatingQuantity = false);
    }
  }

  Future<void> _showRemoveItemConfirmation(
    String rowId,
    String productId,
  ) async {
    final shouldRemove = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: AppColors.getCardBackgroundColor(context),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          title: Text(
            'cart.remove_item_confirm'.tr(),
            style: kAppTextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: AppColors.getPrimaryTextColor(context),
            ),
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
                  horizontal: 20,
                  vertical: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6),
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
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('cart.failed_to_remove'.tr(), style: kAppTextStyle()),
          backgroundColor: AppColors.error,
          duration: const Duration(milliseconds: 900),
        ),
      );
      return;
    }

    setState(() => _deletingItems.add(rowId));

    try {
      await _cartService.removeCartItem(
        cartItemId,
      ); // time-bounded + verify inside service
      await _cartService.syncBadgeWithServer(); // refresh badge (cheap)
      await _loadCart(); // refresh list

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('cart.item_removed'.tr(), style: kAppTextStyle()),
            backgroundColor: AppColors.success,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('cart.failed_to_remove'.tr(), style: kAppTextStyle()),
            backgroundColor: AppColors.error,
            duration: const Duration(milliseconds: 900),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _deletingItems.remove(rowId));
    }
  }

  Future<void> _handleCheckoutPressed() async {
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
      MaterialPageRoute(builder: (context) => CheckoutScreen(cartId: '')),
    );
  }

  Widget _buildLoadingState() {
    return Column(
      children: [
        _buildShippingBannerSkeleton(),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(12),
            children: [
              ..._buildCartItemsSkeletons(),
              const SizedBox(height: 20),
              _buildTotalSectionSkeleton(),
              const SizedBox(height: 20),
              _buildCheckoutButtonSkeleton(),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildShippingBannerSkeleton() {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: AppColors.getPrimaryTextColor(context),
        borderRadius: const BorderRadius.only(
          bottomLeft: Radius.circular(10),
          bottomRight: Radius.circular(10),
        ),
      ),
      child: Column(
        children: [
          Container(
            height: 10,
            decoration: const BoxDecoration(
              color: AppColors.primary,
              borderRadius: BorderRadius.only(
                bottomLeft: Radius.circular(10),
                bottomRight: Radius.circular(10),
              ),
            ),
          ),
          if (_translationExists('cart.free_shipping')) ...[
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(
                    color: AppColors.getSkeletonColor(context),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  width: 100,
                  height: 13,
                  decoration: BoxDecoration(
                    color: AppColors.getSkeletonColor(context),
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
          ],
        ],
      ),
    );
  }

  List<Widget> _buildCartItemsSkeletons() {
    return List.generate(
      3,
      (index) => Column(
        children: [_buildCartItemSkeleton(), const SizedBox(height: 12)],
      ),
    );
  }

  Widget _buildCartItemSkeleton() {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.getCardBackgroundColor(context),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.getBorderColor(context)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 70,
            height: 70,
            decoration: BoxDecoration(
              color: AppColors.getSkeletonColor(context),
              borderRadius: BorderRadius.circular(6),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: double.infinity,
                  height: 16,
                  decoration: BoxDecoration(
                    color: AppColors.getSkeletonColor(context),
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.getSurfaceColor(context),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Container(
                    width: 60,
                    height: 12,
                    decoration: BoxDecoration(
                      color: AppColors.getSkeletonColor(context),
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 80,
                            height: 16,
                            decoration: BoxDecoration(
                              color: AppColors.getSkeletonColor(context),
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      height: 30,
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: AppColors.getBorderColor(context),
                        ),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 26,
                            height: 26,
                            decoration: BoxDecoration(
                              color: AppColors.getSurfaceColor(context),
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                          Container(
                            width: 28,
                            height: 13,
                            margin: const EdgeInsets.symmetric(horizontal: 6),
                            decoration: BoxDecoration(
                              color: AppColors.getSkeletonColor(context),
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                          Container(
                            width: 26,
                            height: 26,
                            decoration: BoxDecoration(
                              color: AppColors.getSurfaceColor(context),
                              borderRadius: BorderRadius.circular(3),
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
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: AppColors.getSurfaceColor(context),
              borderRadius: BorderRadius.circular(18),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTotalSectionSkeleton() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.getCardBackgroundColor(context),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.getBorderColor(context)),
      ),
      child: Column(
        children: [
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
                width: 80,
                height: 16,
                decoration: BoxDecoration(
                  color: AppColors.getSkeletonColor(context),
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            height: 1,
            color: AppColors.getBorderColor(context),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                width: 40,
                height: 18,
                decoration: BoxDecoration(
                  color: AppColors.getSkeletonColor(context),
                  borderRadius: BorderRadius.circular(9),
                ),
              ),
              Container(
                width: 100,
                height: 24,
                decoration: BoxDecoration(
                  color: AppColors.getSkeletonColor(context),
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCheckoutButtonSkeleton() {
    return Container(
      width: double.infinity,
      height: 50,
      decoration: BoxDecoration(
        color: AppColors.getSkeletonColor(context),
        borderRadius: BorderRadius.circular(6),
      ),
    );
  }
}
