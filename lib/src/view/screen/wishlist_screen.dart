import 'dart:convert';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:martfury/src/service/cart_service.dart';
import 'package:martfury/src/service/product_service.dart'; // ⬅️ جديد
import 'package:martfury/src/service/wishlist_service.dart';
import 'package:martfury/src/theme/app_colors.dart';
import 'package:martfury/src/theme/app_fonts.dart';
import 'package:martfury/src/view/screen/product_detail_screen.dart';
import 'package:martfury/src/view/widget/product_card.dart';

class WishlistScreen extends StatefulWidget {
  const WishlistScreen({super.key});

  @override
  State<WishlistScreen> createState() => WishlistScreenState();
}

class WishlistScreenState extends State<WishlistScreen> {
  final WishlistService _wishlistService = WishlistService();
  final CartService _cartService = CartService();
  final ProductService _productService = ProductService(); // ⬅️ جديد

  List<Map<String, dynamic>> _wishlistItems = [];
  bool _isLoading = true;

  // كاش للتقييمات + guard لعدم تكرار الطلب
  final Map<int, double> _ratingAvg = {};
  final Map<int, int> _ratingCount = {};
  final Set<int> _loadingRatings = <int>{};

  @override
  void initState() {
    super.initState();
    _loadWishlist();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (mounted && _wishlistItems.isEmpty) {
      _loadWishlist();
    }
  }

  // ======== Add to cart state ========
  final Set<String> _addingNow = <String>{};
  bool _isAdding(String pid) => _addingNow.contains(pid);

  Future<void> _addToCart(String productId) async {
    final id = int.tryParse(productId.trim());
    if (id == null || id <= 0) {
      _showSnackBar(
        'wishlist.failed_to_add_item_to_cart'.tr(),
        AppColors.error,
      );
      return;
    }
    if (_isAdding(productId)) return;

    setState(() => _addingNow.add(productId));

    try {
      await _cartService.addToCart(productId: id, quantity: 1);
      await _cartService.syncBadgeWithServer();
      if (mounted) {
        _showSnackBar('wishlist.item_added_to_cart'.tr(), AppColors.success);
      }
    } catch (_) {
      if (mounted) {
        _showSnackBar(
          'wishlist.failed_to_add_item_to_cart'.tr(),
          AppColors.error,
        );
      }
    } finally {
      if (mounted) setState(() => _addingNow.remove(productId));
    }
  }

  // ==================== API Operations ====================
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

      // هيدرايت التقييمات لكل المنتجات الظاهرة
      // ignore: unawaited_futures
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
        continue; // already cached
      }
      if (_loadingRatings.contains(pid)) continue;

      // لو الداتا نفسها فيها avg/count صالحين، خزّنهم وخلاص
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
        _showSnackBar(
          'wishlist.item_removed_from_wishlist'.tr(),
          AppColors.success,
        );
      } else {
        throw Exception('Failed');
      }
    } catch (_) {
      _showSnackBar('wishlist.failed_to_remove_item'.tr(), AppColors.error);
    }
  }

  void _showSnackBar(String message, Color backgroundColor) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, style: kAppTextStyle()),
        backgroundColor: backgroundColor,
      ),
    );
  }

  // ==================== Data helpers ====================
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

  // ==================== UI ====================
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.getBackgroundColor(context),
      appBar: _buildAppBar(),
      body: _buildBody(),
    );
  }

  AppBar _buildAppBar() {
    return AppBar(
      backgroundColor: AppColors.primary,
      title: Text(
        'wishlist.wishlist'.tr(),
        style: kAppTextStyle(
          fontSize: 18,
          fontWeight: FontWeight.bold,
          color: Colors.black,
        ),
      ),
    );
  }

  Widget _buildBody() {
    return Column(
      children: [
        Expanded(
          child: RefreshIndicator(
            onRefresh: _loadWishlist,
            child:
                _isLoading
                    ? _buildLoadingState()
                    : _wishlistItems.isEmpty
                    ? _buildEmptyState()
                    : _buildWishlistGrid(),
          ),
        ),
      ],
    );
  }

  Widget _buildLoadingState() =>
      const Center(child: CircularProgressIndicator());

  Widget _buildEmptyState() {
    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: SizedBox(
            height: constraints.maxHeight,
            child: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.favorite_border,
                    size: 64,
                    color: AppColors.getSecondaryTextColor(context),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'wishlist.empty_wishlist'.tr(),
                    style: kAppTextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: AppColors.getPrimaryTextColor(context),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'wishlist.add_products_to_wishlist'.tr(),
                    style: kAppTextStyle(
                      fontSize: 14,
                      color: AppColors.getSecondaryTextColor(context),
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildWishlistGrid() {
    return GridView.builder(
      padding: const EdgeInsets.all(16),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        childAspectRatio: 0.55,
        crossAxisSpacing: 16,
        mainAxisSpacing: 18,
      ),
      itemCount: _wishlistItems.length,
      itemBuilder:
          (context, index) => _buildWishlistItem(_wishlistItems[index]),
    );
  }

  Widget _buildWishlistItem(Map<String, dynamic> item) {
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

    // seller name (اختياري)
    final seller =
        (productData['store'] is Map)
            ? productData['store']['name']?.toString()
            : null;

    // استخرج/اقرأ الـ rating & count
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

    return Column(
      children: [
        Expanded(
          child: ProductCard(
            imageUrl: imageUrl,
            title: title,
            price: price,
            originalPrice: originalPrice,
            priceFormatted: productData['price_formatted']?.toString(),
            originalPriceFormatted:
                productData['original_price_formatted']?.toString(),
            seller: seller,
            // مهم: لو 0 اعتبرها null عشان يخفي صف النجوم
            rating:
                (ratingForCard != null && ratingForCard > 0)
                    ? ratingForCard
                    : null,
            reviewsCount:
                (countForCard != null && countForCard > 0)
                    ? countForCard
                    : null,
            onTap: () => _navigateToProductDetail(productData),
          ),
        ),
        const SizedBox(height: 8),
        _buildActionButtons(wishlistItemId, productId),
      ],
    );
  }

  void _navigateToProductDetail(Map<String, dynamic> productData) async {
    final slug =
        productData['slug']?.toString() ?? productData['id']?.toString() ?? '';
    if (slug.isEmpty) return;

    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder:
            (context) => ProductDetailScreen(
              product: {'slug': slug, 'id': productData['id']},
            ),
      ),
    );

    // لو رجعنا بتقييمات محدثة أو حتى بدونها: اعمل هيدرايت للمنتج ده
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

  Widget _buildActionButtons(String wishlistItemId, String productId) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: () => _removeFromWishlist(wishlistItemId),
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: AppColors.getBorderColor(context)),
                backgroundColor: AppColors.getSurfaceColor(context),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: Text(
                'wishlist.remove'.tr(),
                style: kAppTextStyle(
                  color: AppColors.getPrimaryTextColor(context),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          ElevatedButton(
            onPressed: () => _addToCart(productId),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              padding: const EdgeInsets.all(12),
            ),
            child: SvgPicture.asset(
              'assets/images/icons/cart.svg',
              width: 24,
              height: 24,
            ),
          ),
        ],
      ),
    );
  }
}
