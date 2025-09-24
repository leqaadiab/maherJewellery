import 'dart:convert';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:martfury/src/service/cart_service.dart';
import 'package:martfury/src/service/product_service.dart';
import 'package:martfury/src/service/wishlist_service.dart';
import 'package:martfury/src/theme/app_colors.dart';
import 'package:martfury/src/theme/app_fonts.dart';
import 'package:martfury/src/view/screen/product_detail_screen.dart';

import '../../utils/app_network_image.dart';

class WishlistScreen extends StatefulWidget {
  const WishlistScreen({super.key});

  @override
  State<WishlistScreen> createState() => _WishlistScreenState();
}

class _WishlistScreenState extends State<WishlistScreen>
    with TickerProviderStateMixin {
  final WishlistService _wishlistService = WishlistService();
  final CartService _cartService = CartService();
  final ProductService _productService = ProductService();

  List<Map<String, dynamic>> _wishlistItems = [];
  bool _isLoading = true;
  bool _isGridView = true;

  // Rating cache and guards
  final Map<int, double> _ratingAvg = {};
  final Map<int, int> _ratingCount = {};
  final Set<int> _loadingRatings = <int>{};

  // Add to cart state
  final Set<String> _addingNow = <String>{};
  final Set<String> _removingNow = <String>{};

  // Animation controllers
  late AnimationController _headerAnimationController;
  late AnimationController _itemAnimationController;
  late Animation<double> _headerSlideAnimation;
  late Animation<double> _fadeAnimation;

  @override
  void initState() {
    super.initState();
    _initializeAnimations();
    _loadWishlist();
  }

  void _initializeAnimations() {
    _headerAnimationController = AnimationController(
      duration: const Duration(milliseconds: 600),
      vsync: this,
    );

    _itemAnimationController = AnimationController(
      duration: const Duration(milliseconds: 800),
      vsync: this,
    );

    _headerSlideAnimation = Tween<double>(begin: -50.0, end: 0.0).animate(
      CurvedAnimation(
        parent: _headerAnimationController,
        curve: Curves.easeOutBack,
      ),
    );

    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _itemAnimationController,
        curve: Curves.easeOutCubic,
      ),
    );
  }

  @override
  void dispose() {
    _headerAnimationController.dispose();
    _itemAnimationController.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (mounted && _wishlistItems.isEmpty && !_isLoading) {
      _loadWishlist();
    }
  }

  bool _isAdding(String pid) => _addingNow.contains(pid);
  bool _isRemoving(String pid) => _removingNow.contains(pid);

  Future<void> _addToCart(String productId) async {
    final id = int.tryParse(productId.trim());
    if (id == null || id <= 0) {
      _showModernSnackBar(
        'wishlist.failed_to_add_item_to_cart'.tr(),
        AppColors.error,
        Icons.error_outline_rounded,
      );
      return;
    }
    if (_isAdding(productId)) return;

    HapticFeedback.mediumImpact();
    setState(() => _addingNow.add(productId));

    try {
      await _cartService.addToCart(productId: id, quantity: 1);
      await _cartService.syncBadgeWithServer();
      if (mounted) {
        _showModernSnackBar(
          'wishlist.item_added_to_cart'.tr(),
          AppColors.success,
          Icons.shopping_cart_rounded,
        );
      }
    } catch (_) {
      if (mounted) {
        _showModernSnackBar(
          'wishlist.failed_to_add_item_to_cart'.tr(),
          AppColors.error,
          Icons.error_outline_rounded,
        );
      }
    } finally {
      if (mounted) setState(() => _addingNow.remove(productId));
    }
  }

  // API Operations
  Future<void> _loadWishlist() async {
    setState(() => _isLoading = true);

    try {
      final response = await _wishlistService.getWishlist();
      final items = response['items'] as List<dynamic>? ?? [];

      setState(() {
        _wishlistItems =
            items.map((item) {
              final product =
                  item['product'] is Map
                      ? item['product'] as Map<String, dynamic>
                      : item;
              return Map<String, dynamic>.from(product);
            }).toList();
      });

      // Start animations after data loads
      _headerAnimationController.forward();
      _itemAnimationController.forward();

      _hydrateRatingsForAll();
    } catch (e) {
      if (kDebugMode) {
        print('Error loading wishlist: $e');
      }
      setState(() => _wishlistItems = []);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _hydrateRatingsForAll() async {
    final futures = <Future<void>>[];
    for (final item in _wishlistItems) {
      final pidStr = _getProductId(item);
      final pid = int.tryParse(pidStr);
      if (pid == null) continue;

      if (_ratingAvg.containsKey(pid) && _ratingCount.containsKey(pid)) {
        continue;
      }
      if (_loadingRatings.contains(pid)) continue;

      final data = _getProductData(item);
      final modelAvg = _readNum(data['reviews_avg'] ?? data['reviewsAvg']);
      final modelCount = _readInt(
        data['reviews_count'] ?? data['reviewsCount'],
      );
      if ((modelAvg ?? 0) > 0 && (modelCount ?? 0) > 0) {
        _ratingAvg[pid] = modelAvg!.toDouble();
        _ratingCount[pid] = modelCount!;
        continue;
      }

      _loadingRatings.add(pid);
      futures.add(
        _productService
            .getRatingForProductCached(pid)
            .then((r) {
              if (!mounted || r == null) return;
              setState(() {
                _ratingAvg[pid] = (r['avg'] as num).toDouble();
                _ratingCount[pid] = (r['count'] as num).toInt();
              });
            })
            .whenComplete(() => _loadingRatings.remove(pid)),
      );
    }
    if (futures.isNotEmpty) await Future.wait(futures);
  }

  num? _readNum(dynamic v) {
    if (v == null) return null;
    if (v is num) return v;
    return num.tryParse(v.toString());
  }

  int? _readInt(dynamic v) {
    if (v == null) return null;
    if (v is int) return v;
    return int.tryParse(v.toString());
  }

  Future<void> _removeFromWishlist(
    String wishlistItemId, {
    String? productId,
  }) async {
    if (wishlistItemId.isEmpty) return;
    if (_isRemoving(wishlistItemId)) return;

    HapticFeedback.mediumImpact();
    setState(() => _removingNow.add(wishlistItemId));

    try {
      final ok = await _wishlistService.removeFromWishlist(
        int.parse(wishlistItemId),
      );
      if (ok) {
        setState(() {
          _wishlistItems.removeWhere(
            (e) => (_getWishlistItemId(e) == wishlistItemId),
          );
        });
        _showModernSnackBar(
          'wishlist.item_removed_from_wishlist'.tr(),
          AppColors.success,
          Icons.favorite_border_rounded,
        );
      } else {
        throw Exception('Failed');
      }
    } catch (_) {
      _showModernSnackBar(
        'wishlist.failed_to_remove_item'.tr(),
        AppColors.error,
        Icons.error_outline_rounded,
      );
    } finally {
      if (mounted) setState(() => _removingNow.remove(wishlistItemId));
    }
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
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, color: Colors.white, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                message,
                style: kAppTextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
        backgroundColor: backgroundColor,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.all(16),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  // Data helpers
  Map<String, dynamic> _getProductData(Map<String, dynamic> wishlistItem) {
    return wishlistItem['productsId'] is Map<String, dynamic>
        ? wishlistItem['productsId'] as Map<String, dynamic>
        : wishlistItem;
  }

  String _getProductId(Map<String, dynamic> item) {
    final productData = _getProductData(item);
    final dynamic id = productData['id'];
    if (id == null) return '';
    return id.toString();
  }

  String _getWishlistItemId(Map<String, dynamic> item) {
    final dynamic id = item['id'];
    if (id == null) return '';
    return id.toString();
  }

  double _parsePrice(dynamic priceValue) {
    if (priceValue == null) return 0.0;
    try {
      if (priceValue is num) return priceValue.toDouble();
      if (priceValue is String) return double.tryParse(priceValue) ?? 0.0;
    } catch (e) {
      if (kDebugMode) print('Error parsing price: $e');
    }
    return 0.0;
  }

  double? _parseOriginalPrice(Map<String, dynamic> productData) {
    final dynamic originalPriceValue =
        productData['originalPrice'] ?? productData['original_price'];
    if (originalPriceValue == null) return null;

    final double parsedPrice = _parsePrice(originalPriceValue);
    final double currentPrice = _parsePrice(productData['price']);

    return parsedPrice > 0 && (parsedPrice - currentPrice).abs() > 0.01
        ? parsedPrice
        : null;
  }

  List<String> _extractImages(dynamic imagesData) {
    if (imagesData == null) return [];
    try {
      List<String> filenames = [];
      if (imagesData is String) {
        final parsed = json.decode(imagesData) as List<dynamic>;
        filenames = parsed.map((e) => e.toString()).toList();
      } else if (imagesData is List) {
        filenames = imagesData.map((e) => e.toString()).toList();
      }
      return filenames.map(_buildImageUrl).toList();
    } catch (e) {
      if (kDebugMode) print('Error parsing images: $e');
      return [];
    }
  }

  String _buildImageUrl(String imageFilename) {
    if (imageFilename.isEmpty) return '';
    if (imageFilename.startsWith('http://') ||
        imageFilename.startsWith('https://')) {
      return imageFilename;
    }
    const String baseUrl = 'https://maherjewellery.com.sa:4000';
    return '$baseUrl/uploads/${imageFilename.replaceAll('"', '').trim()}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.getBackgroundColor(context),
      body: CustomScrollView(
        slivers: [
          _buildModernAppBar(),
          if (_isLoading)
            SliverToBoxAdapter(child: _buildLoadingState())
          else if (_wishlistItems.isEmpty)
            SliverToBoxAdapter(child: _buildEmptyState())
          else ...[
            _buildControlsBar(),
            _isGridView ? _buildGridView() : _buildListView(),
          ],
        ],
      ),
    );
  }

  Widget _buildModernAppBar() {
    return SliverAppBar(
      expandedHeight: 80,
      floating: false,
      pinned: true,
      backgroundColor: AppColors.primary,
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
      leading: Container(
        margin: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.2),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white.withValues(alpha: 0.3)),
        ),
        child: IconButton(
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            color: Colors.white,
            size: 20,
          ),
          onPressed: () {
            HapticFeedback.lightImpact();
            Navigator.pop(context);
          },
        ),
      ),
      title: AnimatedBuilder(
        animation: _headerSlideAnimation,
        builder: (context, child) {
          return Transform.translate(
            offset: Offset(0, _headerSlideAnimation.value),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'wishlist.wishlist'.tr(),
                  style: kAppTextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                if (!_isLoading && _wishlistItems.isNotEmpty)
                  Text(
                    '${_wishlistItems.length} ${_wishlistItems.length == 1 ? "common.item".tr() : "common.items".tr()}',
                    style: kAppTextStyle(
                      fontSize: 14,
                      color: Colors.white.withValues(alpha: 0.8),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
              ],
            ),
          );
        },
      ),
      actions: [
        if (!_isLoading && _wishlistItems.isNotEmpty) ...[
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 4),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white.withValues(alpha: 0.3)),
            ),
            child: IconButton(
              icon: Icon(
                _isGridView ? Icons.view_list_rounded : Icons.grid_view_rounded,
                color: Colors.white,
                size: 22,
              ),
              onPressed: () {
                HapticFeedback.selectionClick();
                setState(() => _isGridView = !_isGridView);
              },
            ),
          ),
        ],
        const SizedBox(width: 8),
      ],
    );
  }

  Widget _buildControlsBar() {
    return SliverToBoxAdapter(
      child: FadeTransition(
        opacity: _fadeAnimation,
        child: Container(
          margin: const EdgeInsets.all(16),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.getCardBackgroundColor(context),
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: AppColors.getBorderColor(context).withValues(alpha: 0.1),
                blurRadius: 10,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            children: [
              const Icon(
                Icons.favorite_rounded,
                color: AppColors.primary,
                size: 20,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'your_favorite_items_are_saved_here'.tr(),
                  style: kAppTextStyle(
                    fontSize: 14,
                    color: AppColors.getSecondaryTextColor(context),
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              if (_wishlistItems.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '${_wishlistItems.length}',
                    style: kAppTextStyle(
                      fontSize: 12,
                      color: AppColors.primary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLoadingState() {
    return Container(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          for (int i = 0; i < 6; i++) ...[
            _buildShimmerCard(),
            const SizedBox(height: 16),
          ],
        ],
      ),
    );
  }

  Widget _buildShimmerCard() {
    return Container(
      height: _isGridView ? 300 : 140,
      decoration: BoxDecoration(
        color: AppColors.getCardBackgroundColor(context),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppColors.getBorderColor(context).withValues(alpha: 0.1),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: _isGridView ? _buildGridShimmer() : _buildListShimmer(),
      ),
    );
  }

  Widget _buildGridShimmer() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 3,
          child: Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: AppColors.getSkeletonColor(context),
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Container(
          height: 14,
          width: double.infinity,
          decoration: BoxDecoration(
            color: AppColors.getSkeletonColor(context),
            borderRadius: BorderRadius.circular(7),
          ),
        ),
        const SizedBox(height: 8),
        Container(
          height: 12,
          width: 100,
          decoration: BoxDecoration(
            color: AppColors.getSkeletonColor(context),
            borderRadius: BorderRadius.circular(6),
          ),
        ),
        const SizedBox(height: 8),
        Container(
          height: 16,
          width: 80,
          decoration: BoxDecoration(
            color: AppColors.getSkeletonColor(context),
            borderRadius: BorderRadius.circular(8),
          ),
        ),
      ],
    );
  }

  Widget _buildListShimmer() {
    return Row(
      children: [
        Container(
          width: 100,
          height: 100,
          decoration: BoxDecoration(
            color: AppColors.getSkeletonColor(context),
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                height: 16,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: AppColors.getSkeletonColor(context),
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              const SizedBox(height: 8),
              Container(
                height: 12,
                width: 120,
                decoration: BoxDecoration(
                  color: AppColors.getSkeletonColor(context),
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              const SizedBox(height: 8),
              Container(
                height: 18,
                width: 100,
                decoration: BoxDecoration(
                  color: AppColors.getSkeletonColor(context),
                  borderRadius: BorderRadius.circular(9),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyState() {
    return Container(
      height: MediaQuery.of(context).size.height * 0.6,
      padding: const EdgeInsets.all(32),
      child: FadeTransition(
        opacity: _fadeAnimation,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(32),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.favorite_border_rounded,
                size: 64,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: 32),
            Text(
              'wishlist.empty_wishlist'.tr(),
              style: kAppTextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: AppColors.getPrimaryTextColor(context),
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            Text(
              'wishlist.add_products_to_wishlist'.tr(),
              style: kAppTextStyle(
                fontSize: 16,
                color: AppColors.getSecondaryTextColor(context),
                height: 1.5,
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
    );
  }

  Widget _buildGridView() {
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      sliver: SliverGrid(
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          childAspectRatio: 0.55,
          crossAxisSpacing: 8,
          mainAxisSpacing: 8,
        ),
        delegate: SliverChildBuilderDelegate((context, index) {
          return FadeTransition(
            opacity: _fadeAnimation,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, 0.5),
                end: Offset.zero,
              ).animate(
                CurvedAnimation(
                  parent: _itemAnimationController,
                  curve: Interval(
                    (index * 0.1).clamp(0.0, 1.0),
                    ((index * 0.1) + 0.3).clamp(0.0, 1.0),
                    curve: Curves.easeOutCubic,
                  ),
                ),
              ),
              child: _buildWishlistCard(_wishlistItems[index], isGrid: true),
            ),
          );
        }, childCount: _wishlistItems.length),
      ),
    );
  }

  Widget _buildListView() {
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      sliver: SliverList(
        delegate: SliverChildBuilderDelegate((context, index) {
          return FadeTransition(
            opacity: _fadeAnimation,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0.5, 0),
                end: Offset.zero,
              ).animate(
                CurvedAnimation(
                  parent: _itemAnimationController,
                  curve: Interval(
                    (index * 0.1).clamp(0.0, 1.0),
                    ((index * 0.1) + 0.3).clamp(0.0, 1.0),
                    curve: Curves.easeOutCubic,
                  ),
                ),
              ),
              child: Container(
                margin: const EdgeInsets.only(bottom: 16),
                child: _buildWishlistCard(_wishlistItems[index], isGrid: false),
              ),
            ),
          );
        }, childCount: _wishlistItems.length),
      ),
    );
  }

  Widget _buildWishlistCard(Map<String, dynamic> item, {required bool isGrid}) {
    final productData = _getProductData(item);
    final wishlistItemId = _getWishlistItemId(item);
    final productId = _getProductId(item);

    final images = _extractImages(productData['images']);
    final imageUrl = images.isNotEmpty ? images[0] : '';

    final title =
        productData['name']?.toString() ??
        productData['nameEn']?.toString() ??
        '';
    final price = _parsePrice(productData['price']);
    final originalPrice = _parseOriginalPrice(productData);

    final seller =
        (productData['store'] is Map)
            ? productData['store']['name']?.toString()
            : null;

    final pid = int.tryParse(productId);
    final cachedAvg = (pid != null) ? _ratingAvg[pid] : null;
    final cachedCount = (pid != null) ? _ratingCount[pid] : null;

    final modelAvg = _readNum(
      productData['reviews_avg'] ?? productData['reviewsAvg'],
    );
    final modelCount = _readInt(
      productData['reviews_count'] ?? productData['reviewsCount'],
    );

    final double? ratingForCard = (cachedAvg ?? modelAvg)?.toDouble();
    final int? countForCard = cachedCount ?? modelCount;

    final bool isAddingToCart = _isAdding(productId);
    final bool isRemovingFromWishlist = _isRemoving(wishlistItemId);

    return Container(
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
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => _navigateToProductDetail(productData),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child:
                isGrid
                    ? _buildGridCardContent(
                      productData,
                      imageUrl,
                      title,
                      price,
                      originalPrice,
                      seller,
                      ratingForCard,
                      countForCard,
                      wishlistItemId,
                      productId,
                      isAddingToCart,
                      isRemovingFromWishlist,
                    )
                    : _buildListCardContent(
                      productData,
                      imageUrl,
                      title,
                      price,
                      originalPrice,
                      seller,
                      ratingForCard,
                      countForCard,
                      wishlistItemId,
                      productId,
                      isAddingToCart,
                      isRemovingFromWishlist,
                    ),
          ),
        ),
      ),
    );
  }

  Widget _buildGridCardContent(
    Map<String, dynamic> productData,
    String imageUrl,
    String title,
    double price,
    double? originalPrice,
    String? seller,
    double? rating,
    int? reviewsCount,
    String wishlistItemId,
    String productId,
    bool isAddingToCart,
    bool isRemovingFromWishlist,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Product image with favorite button overlay
        Expanded(
          flex: 3,
          child: Stack(
            children: [
              Hero(
                tag: 'wishlist_image_${productData['id']}',
                child: Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    color: AppColors.getSkeletonColor(context),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: AppNetworkImage(
                      imageUrl,
                      fit: BoxFit.cover,
                      progressIndicatorBuilder: (
                        context,
                        child,
                        loadingProgress,
                      ) {
                        return Container(
                          decoration: BoxDecoration(
                            color: AppColors.getSkeletonColor(context),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Center(
                            child: CircularProgressIndicator(
                              value:
                                  loadingProgress.totalSize != null
                                      ? loadingProgress.progress
                                      : null,

                              strokeWidth: 2,
                              valueColor: const AlwaysStoppedAnimation<Color>(
                                AppColors.primary,
                              ),
                            ),
                          ),
                        );
                      },
                      errorBuilder: (context, error, stackTrace) {
                        return Container(
                          decoration: BoxDecoration(
                            color: AppColors.getSkeletonColor(context),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            Icons.image_not_supported_outlined,
                            color: AppColors.getHintTextColor(context),
                            size: 40,
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
              // Remove from wishlist button
              Positioned(
                top: 8,
                right: 8,
                child: Container(
                  decoration: BoxDecoration(
                    color: AppColors.getCardBackgroundColor(
                      context,
                    ).withValues(alpha: 0.9),
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.1),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap:
                          isRemovingFromWishlist
                              ? null
                              : () => _removeFromWishlist(wishlistItemId),
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child:
                            isRemovingFromWishlist
                                ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    valueColor: AlwaysStoppedAnimation<Color>(
                                      AppColors.error,
                                    ),
                                  ),
                                )
                                : const Icon(
                                  Icons.favorite_rounded,
                                  color: AppColors.error,
                                  size: 16,
                                ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 12),

        // Product details
        Expanded(
          flex: 2,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Product name
              Text(
                title,
                style: kAppTextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.getPrimaryTextColor(context),
                  height: 1.3,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),

              const SizedBox(height: 4),

              // Rating
              if (rating != null && rating > 0)
                Row(
                  children: [
                    const Icon(
                      Icons.star_rounded,
                      color: Colors.amber,
                      size: 14,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      rating.toStringAsFixed(1),
                      style: kAppTextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: AppColors.getSecondaryTextColor(context),
                      ),
                    ),
                    if (reviewsCount != null && reviewsCount > 0) ...[
                      const SizedBox(width: 4),
                      Text(
                        '($reviewsCount)',
                        style: kAppTextStyle(
                          fontSize: 11,
                          color: AppColors.getHintTextColor(context),
                        ),
                      ),
                    ],
                  ],
                ),

              const Spacer(),

              // Price
              Directionality(
                textDirection: Directionality.of(context),
                child: Row(
                  children: [
                    // Main Price with Riyal Symbol
                    Row(
                      children: [
                        Text(
                          productData['price_formatted']?.toString() ??
                              price.toStringAsFixed(
                                2,
                              ), // Remove SAR from fallback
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
                          colorFilter: ColorFilter.mode(
                            AppColors.primary,
                            BlendMode.srcIn,
                          ),
                        ),
                      ],
                    ),

                    // Original Price with Riyal Symbol (if exists)
                    if (originalPrice != null && originalPrice > price) ...[
                      const SizedBox(width: 8),
                      Row(
                        children: [
                          Text(
                            productData['original_price_formatted']
                                    ?.toString() ??
                                originalPrice.toStringAsFixed(
                                  2,
                                ), // Remove SAR from fallback
                            style: kAppTextStyle(
                              fontSize: 12,
                              color: AppColors.getHintTextColor(context),
                              decoration: TextDecoration.lineThrough,
                            ),
                          ),
                          const SizedBox(width: 4),
                          SvgPicture.asset(
                            'assets/svg/Saudi_Riyal_Symbol.svg',
                            width: 12,
                            height: 12,
                            colorFilter: ColorFilter.mode(
                              AppColors.getHintTextColor(context),
                              BlendMode.srcIn,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),

              // Store name
              if (seller != null) ...[
                const SizedBox(height: 4),
                Text(
                  seller,
                  style: kAppTextStyle(
                    fontSize: 11,
                    color: AppColors.getHintTextColor(context),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],

              const SizedBox(height: 6),

              // Add to cart button
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed:
                      isAddingToCart ? null : () => _addToCart(productId),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    elevation: 0,
                  ),
                  icon:
                      isAddingToCart
                          ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                Colors.white,
                              ),
                            ),
                          )
                          : SvgPicture.asset(
                            'assets/images/icons/cart.svg',
                            width: 16,
                            height: 16,
                            colorFilter: const ColorFilter.mode(
                              Colors.white,
                              BlendMode.srcIn,
                            ),
                          ),
                  label: Text(
                    isAddingToCart
                        ? 'Adding...'.tr()
                        : 'product.add_to_cart'.tr(),
                    style: kAppTextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildListCardContent(
    Map<String, dynamic> productData,
    String imageUrl,
    String title,
    double price,
    double? originalPrice,
    String? seller,
    double? rating,
    int? reviewsCount,
    String wishlistItemId,
    String productId,
    bool isAddingToCart,
    bool isRemovingFromWishlist,
  ) {
    return Row(
      children: [
        // Product image
        Hero(
          tag: 'wishlist_image_${productData['id']}',
          child: Container(
            width: 120,
            height: 120,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              color: AppColors.getSkeletonColor(context),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: AppNetworkImage(
                imageUrl,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) {
                  return Container(
                    color: AppColors.getSkeletonColor(context),
                    child: Icon(
                      Icons.image_not_supported_outlined,
                      color: AppColors.getHintTextColor(context),
                      size: 40,
                    ),
                  );
                },
              ),
            ),
          ),
        ),

        const SizedBox(width: 16),

        // Product details
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: kAppTextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: AppColors.getPrimaryTextColor(context),
                        height: 1.3,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  // Remove button
                  Container(
                    decoration: BoxDecoration(
                      color: AppColors.error.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap:
                            isRemovingFromWishlist
                                ? null
                                : () => _removeFromWishlist(wishlistItemId),
                        child: Padding(
                          padding: const EdgeInsets.all(6),
                          child:
                              isRemovingFromWishlist
                                  ? const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      valueColor: AlwaysStoppedAnimation<Color>(
                                        AppColors.error,
                                      ),
                                    ),
                                  )
                                  : const Icon(
                                    Icons.close_rounded,
                                    color: AppColors.error,
                                    size: 14,
                                  ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 8),

              // Rating
              if (rating != null && rating > 0)
                Row(
                  children: [
                    const Icon(
                      Icons.star_rounded,
                      color: Colors.amber,
                      size: 16,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      rating.toStringAsFixed(1),
                      style: kAppTextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: AppColors.getSecondaryTextColor(context),
                      ),
                    ),
                    if (reviewsCount != null && reviewsCount > 0) ...[
                      const SizedBox(width: 4),
                      Text(
                        '( $reviewsCount )',
                        style: kAppTextStyle(
                          fontSize: 12,
                          color: AppColors.getHintTextColor(context),
                        ),
                      ),
                    ],
                  ],
                ),

              const SizedBox(height: 8),

              // Price
              Directionality(
                textDirection: Directionality.of(context),
                child: Row(
                  children: [
                    // Main Price with Riyal Symbol
                    Row(
                      children: [
                        Text(
                          productData['price_formatted']?.toString() ??
                              price.toStringAsFixed(2), // Remove SAR from fallback
                          style: kAppTextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: AppColors.primary,
                          ),
                        ),
                        const SizedBox(width: 4),
                        SvgPicture.asset(
                          'assets/svg/Saudi_Riyal_Symbol.svg',
                          width: 18,
                          height: 18,
                          colorFilter: ColorFilter.mode(
                            AppColors.primary,
                            BlendMode.srcIn,
                          ),
                        ),
                      ],
                    ),

                    // Original Price with Riyal Symbol (if exists)
                    if (originalPrice != null && originalPrice > price) ...[
                      const SizedBox(width: 12),
                      Row(
                        children: [
                          Text(
                            productData['original_price_formatted']?.toString() ??
                                originalPrice.toStringAsFixed(2), // Remove SAR from fallback
                            style: kAppTextStyle(
                              fontSize: 14,
                              color: AppColors.getHintTextColor(context),
                              decoration: TextDecoration.lineThrough,
                            ),
                          ),
                          const SizedBox(width: 4),
                          SvgPicture.asset(
                            'assets/svg/Saudi_Riyal_Symbol.svg',
                            width: 14,
                            height: 14,
                            colorFilter: ColorFilter.mode(
                              AppColors.getHintTextColor(context),
                              BlendMode.srcIn,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),

              // Store name
              if (seller != null) ...[
                const SizedBox(height: 4),
                Text(
                  'Sold by $seller',
                  style: kAppTextStyle(
                    fontSize: 12,
                    color: AppColors.getHintTextColor(context),
                  ),
                ),
              ],

              const SizedBox(height: 12),

              // Add to cart button
              SizedBox(
                width: 140,
                child: ElevatedButton.icon(
                  onPressed:
                      isAddingToCart ? null : () => _addToCart(productId),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    elevation: 0,
                  ),
                  icon:
                      isAddingToCart
                          ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                Colors.white,
                              ),
                            ),
                          )
                          : SvgPicture.asset(
                            'assets/images/icons/cart.svg',
                            width: 14,
                            height: 14,
                            colorFilter: const ColorFilter.mode(
                              Colors.white,
                              BlendMode.srcIn,
                            ),
                          ),
                  label: Text(
                    isAddingToCart
                        ? 'Adding...'.tr()
                        : 'product.add_to_cart'.tr(),
                    style: kAppTextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _navigateToProductDetail(Map<String, dynamic> productData) async {
    HapticFeedback.lightImpact();
    final slug =
        productData['slug']?.toString() ?? productData['id']?.toString() ?? '';
    if (slug.isEmpty) return;

    final result = await Navigator.push(
      context,
      PageRouteBuilder(
        pageBuilder:
            (context, animation, secondaryAnimation) => ProductDetailScreen(
              product: {'slug': slug, 'id': productData['id']},
            ),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          const begin = Offset(1.0, 0.0);
          const end = Offset.zero;
          const curve = Curves.easeOutCubic;

          var tween = Tween(
            begin: begin,
            end: end,
          ).chain(CurveTween(curve: curve));

          return SlideTransition(
            position: animation.drive(tween),
            child: child,
          );
        },
        transitionDuration: const Duration(milliseconds: 300),
      ),
    );

    final pid =
        (productData['id'] is int)
            ? productData['id'] as int
            : int.tryParse('${productData['id']}');
    if (pid != null) {
      if (result is Map && result['pid'] == pid && mounted) {
        final avg = (result['avg'] as num?)?.toDouble();
        final count = (result['count'] as num?)?.toInt();
        if (avg != null && count != null) {
          setState(() {
            _ratingAvg[pid] = avg;
            _ratingCount[pid] = count;
          });
          return;
        }
      }
      if (!_loadingRatings.contains(pid)) {
        _loadingRatings.add(pid);
        final r = await _productService.getRatingForProductCached(pid);
        if (r != null && mounted) {
          setState(() {
            _ratingAvg[pid] = (r['avg'] as num).toDouble();
            _ratingCount[pid] = (r['count'] as num).toInt();
          });
        }
        _loadingRatings.remove(pid);
      }
    }
  }
}
