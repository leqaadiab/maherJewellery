import 'dart:async';
import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_widget_from_html/flutter_widget_from_html.dart';
import 'package:image_picker/image_picker.dart';
import 'package:martfury/src/model/product.dart';
import 'package:martfury/src/model/review.dart';
import 'package:martfury/src/service/cart_service.dart';
import 'package:martfury/src/service/compare_service.dart';
import 'package:martfury/src/service/currency_change_service.dart';
import 'package:martfury/src/service/language_change_service.dart';
import 'package:martfury/src/service/product_service.dart';
import 'package:martfury/src/service/token_service.dart';
import 'package:martfury/src/service/wishlist_service.dart';
import 'package:martfury/src/theme/app_colors.dart';
import 'package:martfury/src/theme/app_fonts.dart';
import 'package:martfury/src/view/screen/cart_screen.dart';
import 'package:martfury/src/view/screen/main_screen.dart';
import 'package:martfury/src/view/screen/product_screen.dart';
import 'package:martfury/src/view/screen/sign_in_screen.dart';
import 'package:photo_view/photo_view.dart';
import 'package:photo_view/photo_view_gallery.dart';
import 'package:share_plus/share_plus.dart';

import '../../utils/app_network_image.dart';

class ProductDetailScreen extends StatefulWidget {
  final dynamic product;

  const ProductDetailScreen({super.key, required this.product});

  @override
  State<ProductDetailScreen> createState() => _ProductDetailScreenState();
}

class _ProductDetailScreenState extends State<ProductDetailScreen> {
  // Core state
  bool _isAddingToCart = false;
  final WishlistService _wishlistService = WishlistService();
  bool _isWishlisted = false;
  bool _isAddingToWishlist = false;
  bool _isRemovingFromWishlist = false;

  // Quantity management
  int _quantity = 1;
  final TextEditingController _quantityController = TextEditingController();
  final FocusNode _quantityFocusNode = FocusNode();
  bool _isEditingQuantity = false;

  // Image gallery
  int _selectedImageIndex = 0;
  final PageController _pageController = PageController();

  // Review state
  int _selectedRating = 0;
  final ScrollController _scrollController = ScrollController();
  final GlobalKey _reviewsKey = GlobalKey();
  bool _isScrolled = false;

  // Loading states - Separated for progressive loading
  bool _isLoadingProduct = true;
  bool _isLoadingReviews = false;
  bool _isLoadingRelatedProducts = false;
  bool _isSubmittingReview = false;
  bool _isLoggedIn = false;

  // Data
  Product? _product;
  Map<String, dynamic> _productDetail = {};
  List<dynamic> _attributeSets = [];
  final Map<String, Map<String, dynamic>> _selectedAttributes = {};
  List<String> _productImages = [];
  Map<String, String> _attributeErrors = {};
  List<Map<String, dynamic>> _relatedProducts = [];
  String _error = '';
  int _cartCount = 0;
  List<int> _unavailableAttributeIds = [];

  // Subscriptions
  StreamSubscription<String>? _currencyChangeSubscription;
  StreamSubscription<String>? _languageChangeSubscription;
  StreamSubscription<Set<int>>? _wishlistSub;

  bool _isValidatingAttributes = false;
  final ProductService _productService = ProductService();

  List<Review> _reviews = [];
  bool _hasReviewed = false;
  String? _reviewError;
  final CartService _cartService = CartService();
  final CompareService _compareService = CompareService();
  final List<File> _selectedImages = [];
  final ImagePicker _imagePicker = ImagePicker();

  int? _productId;

  // Cache for computed values
  double? _cachedReviewsAvg;
  int? _cachedReviewsCount;

  final TextEditingController _reviewCommentController =
      TextEditingController();

  // =================== Lifecycle ===================
  @override
  void initState() {
    super.initState();

    _productId = _extractProductIdFromWidget();
    _scrollController.addListener(_onScroll);
    _quantityController.text = _quantity.toString();
    _quantityFocusNode.addListener(_onQuantityFocusChanged);

    // Initialize wishlist asynchronously
    _initializeWishlist();

    // Load data progressively
    _loadDataProgressive();

    // Check login and cart count in parallel
    _checkLoginStatus();
    _loadCartCount();

    // Setup listeners
    _setupCurrencyChangeListener();
    _setupLanguageChangeListener();
  }

  void _initializeWishlist() async {
    await WishlistService.checkAndClearWishlistOnApiChange();
    await WishlistService.bootstrap();

    // Check initial wishlist status for the product ID
    final initialProductId = _productId ?? _extractProductIdFromWidget();
    if (mounted && initialProductId != null) {
      setState(() {
        _isWishlisted = WishlistService.isWishlisted(initialProductId);
      });
    }

    // Listen for wishlist changes
    _wishlistSub = WishlistService.changes.listen((ids) {
      if (!mounted) return;

      // Use current product ID which might have been updated after loading
      final currentId = _productId ?? _currentProductId();
      if (currentId == null) return;

      final now = ids.contains(currentId);
      if (now != _isWishlisted) {
        setState(() => _isWishlisted = now);
      }
    });
  }

  void _loadDataProgressive() async {
    // Load product details first
    await _loadProductDetail();

    // Then load reviews and related products in parallel
    if (mounted && _error.isEmpty) {
      _loadReviewsAsync();
      _loadRelatedProductsAsync();
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    _scrollController.dispose();
    _quantityController.dispose();
    _quantityFocusNode.dispose();
    _reviewCommentController.dispose();
    _currencyChangeSubscription?.cancel();
    _languageChangeSubscription?.cancel();
    _wishlistSub?.cancel();
    super.dispose();
  }

  // =================== Localization & Helpers ===================

  bool _isArabicLocale(BuildContext ctx) =>
      ctx.locale.languageCode.toLowerCase().startsWith('ar');

  String _locField({
    required BuildContext ctx,
    required Map<String, dynamic> data,
    required String base,
  }) {
    final isAr = _isArabicLocale(ctx);

    String? pick(List<String> keys) {
      for (final k in keys) {
        final v = data[k];
        if (v != null && v.toString().trim().isNotEmpty) {
          return v.toString().trim();
        }
      }
      return null;
    }

    final arVal = pick([base, '${base}Ar', '${base}_ar']);
    final enVal = pick(['${base}En', '${base}EN', '${base}_en', base]);

    final chosen = isAr ? (arVal ?? enVal) : (enVal ?? arVal);
    return chosen ?? '';
  }

  String _productTitle(BuildContext ctx) {
    if (_product != null) {
      return _product!.nameFor(ctx.locale);
    }
    return _locField(ctx: ctx, data: _productDetail, base: 'name');
  }

  String _shortDescription(BuildContext ctx) {
    if (_product != null) {
      return _product!.descriptionFor(ctx.locale) ?? '';
    }
    return _locField(
      ctx: ctx,
      data: _productDetail,
      base: 'short_description',
    ).ifEmpty(
      () => _locField(ctx: ctx, data: _productDetail, base: 'description'),
    );
  }

  String _longDescription(BuildContext ctx) =>
      _locField(ctx: ctx, data: _productDetail, base: 'content').ifEmpty(
        () => _locField(ctx: ctx, data: _productDetail, base: 'description'),
      );

  String _relatedProductTitle(BuildContext ctx, Map<String, dynamic> m) =>
      _locField(ctx: ctx, data: m, base: 'name');

  String _websiteDate(String iso) {
    if (iso.isEmpty) return '';
    try {
      final dt = DateTime.parse(iso);
      return DateFormat('dd/MM/yyyy').format(dt.toLocal());
    } catch (_) {
      final onlyDate = iso.split('T').first;
      final parts = onlyDate.split('-');
      return (parts.length == 3) ? '${parts[2]}/${parts[1]}/${parts[0]}' : iso;
    }
  }

  @override
  void didUpdateWidget(ProductDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);

    // Check if the product has changed
    final oldProductId = _extractProductIdFromWidget(oldWidget.product);
    final newProductId = _extractProductIdFromWidget(widget.product);

    if (oldProductId != newProductId) {
      // Product has changed, update everything
      _productId = newProductId;

      // Update wishlist status for new product
      if (_productId != null) {
        setState(() {
          _isWishlisted = WishlistService.isWishlisted(_productId!);
        });
      }

      // Reload product data
      _loadDataProgressive();
    }
  }

  int? _extractProductIdFromWidget([dynamic product]) {
    final p = product ?? widget.product;
    if (p is Map<String, dynamic>) {
      // Try multiple possible ID fields
      final v = p['id'] ?? p['productsId'] ?? p['productId'];
      if (v != null) {
        if (v is int) return v;
        final parsed = int.tryParse(v.toString());
        if (parsed != null) return parsed;
      }

      // Try parsing from slug as last resort
      final slug = p['slug']?.toString();
      if (slug != null) {
        final parsed = int.tryParse(slug);
        if (parsed != null) return parsed;
      }
    }
    return null;
  }

  int? _currentProductId() {
    // First priority: explicitly set product ID
    if (_productId != null) return _productId;

    // Second priority: from loaded product model
    if (_product != null) return _product!.id;

    // Third priority: from product detail data
    final v1 = _productDetail['id'];
    if (v1 is int) return v1;
    if (v1 != null) {
      final parsed = int.tryParse(v1.toString());
      if (parsed != null) return parsed;
    }

    // Last resort: from widget
    return _extractProductIdFromWidget();
  }

  // =================== Notifiers & Listeners ===================

  void _setupCurrencyChangeListener() {
    _currencyChangeSubscription = CurrencyChangeService.currencyChangeStream
        .listen((_) {
          if (mounted) _loadProductDetail();
        });
  }

  void _setupLanguageChangeListener() {
    _languageChangeSubscription = LanguageChangeService.languageChangeStream
        .listen((_) {
          if (mounted) _loadProductDetail();
        });
  }

  void _onScroll() {
    final scrolled = _scrollController.offset > 0;
    if (scrolled != _isScrolled) {
      setState(() => _isScrolled = scrolled);
    }
  }

  // =================== Optimized Network Loading ===================

  Future<void> _loadProductDetail() async {
    if (!mounted) return;

    setState(() => _isLoadingProduct = true);

    try {
      final String? productSlug =
          (widget.product is Map<String, dynamic>)
              ? (widget.product as Map<String, dynamic>)['slug']?.toString()
              : null;
      final String? productIdStr =
          (widget.product is Map<String, dynamic>)
              ? (widget.product as Map<String, dynamic>)['id']?.toString()
              : null;

      Map<String, dynamic> productDetail;
      if (productSlug != null && productSlug.isNotEmpty) {
        productDetail = await _productService.getProductDetail(productSlug);
      } else if (productIdStr != null && productIdStr.isNotEmpty) {
        productDetail = await _productService.getProductDetailById(
          productIdStr,
        );
      } else {
        throw Exception('No product identifier (slug or id) provided');
      }

      final mappedData = Map<String, dynamic>.from(productDetail['data'] ?? {});

      // Parse product using model
      _product = Product.fromJson(mappedData);

      final imgWithSizes = mappedData['image_with_sizes'];
      final List<String> images =
          (imgWithSizes is Map && imgWithSizes['origin'] is List)
              ? List<String>.from(imgWithSizes['origin'] as List)
              : <String>[];

      _productId = _product?.id ?? _extractProductIdFromWidget();

      if (!mounted) return;

      setState(() {
        _productDetail = mappedData;
        _attributeSets = List.from(productDetail['attribute_sets'] ?? const []);
        _productImages = images;
        _isLoadingProduct = false;

        if (_productId != null) {
          _isWishlisted = WishlistService.isWishlisted(_productId!);
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _isLoadingProduct = false;
      });
    }
  }

  Future<void> _loadReviewsAsync() async {
    if (!mounted) return;

    setState(() => _isLoadingReviews = true);

    try {
      int? pid = _currentProductId();
      if (pid == null) {
        setState(() => _isLoadingReviews = false);
        return;
      }

      final resp = await _productService.getProductReviewsByProductId(pid);
      final List reviewList =
          (resp['reviews'] is List) ? resp['reviews'] : const [];

      // Calculate and cache reviews data
      _cachedReviewsCount = reviewList.length;
      if (reviewList.isNotEmpty) {
        final total = reviewList.fold<double>(0, (sum, r) {
          if (r is Map<String, dynamic>) {
            final rating = r['rating'] ?? r['star'] ?? 0;
            return sum +
                (rating is int
                    ? rating.toDouble()
                    : (rating as num).toDouble());
          }
          return sum;
        });
        _cachedReviewsAvg = total / _cachedReviewsCount!;
      } else {
        _cachedReviewsAvg = 0.0;
      }

      if (mounted) {
        setState(() {
          _reviews =
              reviewList
                  .whereType<Map<String, dynamic>>()
                  .map((m) => Review.fromJson(m))
                  .toList();
          _hasReviewed = resp['has_reviewed'] == true;
          _isLoadingReviews = false;

          // Update product detail with review data
          _productDetail['reviews_avg'] = _cachedReviewsAvg;
          _productDetail['reviews_count'] = _cachedReviewsCount;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _reviewError = e.toString();
          _isLoadingReviews = false;
        });
      }
    }
  }

  Future<void> _loadRelatedProductsAsync() async {
    if (!mounted) return;

    setState(() => _isLoadingRelatedProducts = true);

    try {
      // Get category for related products
      int topRatedParam = 0;
      final cats =
          (_productDetail['categories'] ?? _productDetail['categores']);
      if (cats is List && cats.isNotEmpty) {
        final first = cats.first;
        final dynamic cid = (first is Map) ? first['id'] : null;
        if (cid is int) {
          topRatedParam = cid;
        } else if (cid is String) {
          topRatedParam = int.tryParse(cid) ?? 0;
        }
      }

      final topRated = await _productService.getTopRatedProducts(
        idOrCategory: topRatedParam,
      );

      if (!mounted) return;

      setState(() {
        _relatedProducts = topRated;
        _isLoadingRelatedProducts = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoadingRelatedProducts = false;
        });
      }
    }
  }

  // =================== Auth / Cart / Wishlist ===================

  Future<void> _checkLoginStatus() async {
    final token = await TokenService.getToken();
    if (mounted) setState(() => _isLoggedIn = token != null);
  }

  Future<void> _loadCartCount() async {
    final count = await CartService.getCartCount();
    if (mounted) setState(() => _cartCount = count);
  }

  void _showSnack(String text, {Color? bg}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(text, style: kAppTextStyle()),
        backgroundColor: bg ?? AppColors.warning,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _showLoginSnack() => _showSnack('product.login_to_add_to_cart'.tr());

  Future<void> _addToCart() async {
    if (_isAddingToCart) return;
    setState(() => _isAddingToCart = true);

    try {
      final token = await TokenService.getToken();
      if (token == null) {
        _showLoginSnack();
        return;
      }

      final pid = _currentProductId();
      if (pid == null) {
        _showSnack('cart.failed_to_add'.tr());
        return;
      }

      int productIdToAdd;
      final needsVariation = _attributeSets.isNotEmpty;
      if (needsVariation) {
        if (!_validateAttributes()) {
          _showSnack('product.please_select_attributes'.tr());
          return;
        }
        final attributes =
            _selectedAttributes.values
                .map((attr) => attr['id'] as int)
                .toList();
        final variation = await _productService.getProductVariation(
          pid,
          attributes,
        );
        if (variation == null || variation['id'] == null) {
          _showSnack('product.invalid_combination'.tr(), bg: AppColors.error);
          return;
        }
        productIdToAdd = (variation['id'] as num).toInt();
      } else {
        productIdToAdd = pid;
      }

      await CartService().addToCart(
        productId: productIdToAdd,
        quantity: _quantity,
      );
      await _loadCartCount();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('product.added_to_cart'.tr(), style: kAppTextStyle()),
            backgroundColor: AppColors.success,
          ),
        );
      }
    } on AuthRequiredException {
      _showLoginSnack();
    } catch (_) {
      _showSnack('cart.failed_to_add'.tr());
    } finally {
      if (mounted) setState(() => _isAddingToCart = false);
    }
  }

  Future<void> _toggleWishlist() async {
    if (!_isLoggedIn) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'product.login_to_use_wishlist'.tr(),
            style: kAppTextStyle(),
          ),
          backgroundColor: AppColors.warning,
        ),
      );
      return;
    }
    final pid = _productId ?? _currentProductId();
    if (pid == null) return;

    setState(() {
      if (_isWishlisted) {
        _isRemovingFromWishlist = true;
      } else {
        _isAddingToWishlist = true;
      }
    });

    try {
      if (_isWishlisted) {
        await _wishlistService.removeFromWishlistByProductId(pid);
      } else {
        await _wishlistService.addToWishlist(pid);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _isWishlisted
                  ? 'product.failed_to_remove_from_wishlist'.tr()
                  : 'product.failed_to_add_to_wishlist'.tr(),
              style: kAppTextStyle(),
            ),
            backgroundColor: AppColors.error,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isAddingToWishlist = false;
          _isRemovingFromWishlist = false;
        });
      }
    }
  }

  // =================== Quantity Management ===================

  void _onQuantityFocusChanged() {
    setState(() => _isEditingQuantity = _quantityFocusNode.hasFocus);
    if (!_quantityFocusNode.hasFocus) _validateAndUpdateQuantity();
  }

  void _updateQuantity(int newQuantity) {
    final int maxQuantity =
        _product?.quantity ?? _productDetail['quantity'] as int? ?? 0;
    if (maxQuantity == 0) return;
    newQuantity = newQuantity.clamp(1, maxQuantity);
    setState(() {
      _quantity = newQuantity;
      _quantityController.text = _quantity.toString();
    });
  }

  void _onQuantityTextChanged(String value) {
    final String cleanValue = value.replaceAll(RegExp(r'[^0-9]'), '');
    if (cleanValue.isEmpty) {
      setState(() {
        _quantity = 1;
        _quantityController.text = '1';
        _quantityController.selection = TextSelection.fromPosition(
          TextPosition(offset: _quantityController.text.length),
        );
      });
      return;
    }
    final int? newQuantity = int.tryParse(cleanValue);
    if (newQuantity != null) {
      final int validQuantity = newQuantity < 1 ? 1 : newQuantity;
      setState(() {
        _quantity = validQuantity;
        if (cleanValue != value) {
          _quantityController.text = validQuantity.toString();
          _quantityController.selection = TextSelection.fromPosition(
            TextPosition(offset: _quantityController.text.length),
          );
        }
      });
    }
  }

  void _validateAndUpdateQuantity() {
    final int maxQuantity =
        _product?.quantity ?? _productDetail['quantity'] as int? ?? 0;
    if (maxQuantity == 0) return;

    int validQuantity = _quantity;
    if (_quantityController.text.isEmpty || _quantity < 1) {
      validQuantity = 1;
    } else if (_quantity > maxQuantity) {
      validQuantity = maxQuantity;
    }

    final bool wasAdjusted = validQuantity != _quantity;
    setState(() {
      _quantity = validQuantity;
      _quantityController.text = _quantity.toString();
    });

    if (wasAdjusted) {
      final message =
          (validQuantity == 1)
              ? 'product.quantity_minimum_message'.tr()
              : 'product.quantity_adjusted_to_stock'.tr(
                namedArgs: {'quantity': validQuantity.toString()},
              );
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message), backgroundColor: AppColors.warning),
      );
    }
  }

  void _onQuantityTap() {
    setState(() => _isEditingQuantity = true);
    _quantityFocusNode.requestFocus();
    _quantityController.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _quantityController.text.length,
    );
  }

  // =================== Attributes (Variations) ===================

  bool _validateAttributes() {
    final newErrors = <String, String>{};
    if (_attributeSets.isNotEmpty) {
      for (final attributeSet in _attributeSets) {
        final setId = attributeSet['id'].toString();
        if (!_selectedAttributes.containsKey(setId)) {
          newErrors[setId] = 'Please select ${attributeSet['title']}';
        }
      }
    }
    setState(() => _attributeErrors = newErrors);
    return newErrors.isEmpty;
  }

  void _applyVariationToUi(Map<String, dynamic> variation) {
    final updatedProductDetail = Map<String, dynamic>.from(_productDetail);

    final sale = variation['sale_price'];
    final saleFmt = variation['formatted_sale_price'];
    final orig = variation['original_price'];
    final origFmt = variation['formatted_original_price'];

    if (sale != null) {
      updatedProductDetail['price'] =
          (sale is int) ? sale.toDouble() : (sale as num?)?.toDouble();
    }
    if (saleFmt != null) updatedProductDetail['price_formatted'] = saleFmt;

    if (orig != null) {
      updatedProductDetail['original_price'] =
          (orig is int) ? orig.toDouble() : (orig as num?)?.toDouble();
    } else {
      updatedProductDetail.remove('original_price');
    }
    if (origFmt != null) {
      updatedProductDetail['original_price_formatted'] = origFmt;
    } else {
      updatedProductDetail.remove('original_price_formatted');
    }

    if (updatedProductDetail['original_price'] != null &&
        updatedProductDetail['price'] != null) {
      final originalPrice = updatedProductDetail['original_price'] as double;
      final currentPrice = updatedProductDetail['price'] as double;
      if (originalPrice > currentPrice &&
          (originalPrice - currentPrice).abs() > 0.01) {
        updatedProductDetail['sale_percent'] =
            ((originalPrice - currentPrice) / originalPrice * 100).round();
      } else {
        updatedProductDetail['sale_percent'] = null;
      }
    } else {
      updatedProductDetail['sale_percent'] = null;
    }

    List<String> updatedImages = _productImages;
    if (variation['image_with_sizes'] != null) {
      final imageWithSizes =
          variation['image_with_sizes'] as Map<String, dynamic>;
      if (imageWithSizes['origin'] != null) {
        updatedImages = List<String>.from(
          imageWithSizes['origin'] as List<dynamic>,
        );
      }
    }

    setState(() {
      _productDetail = updatedProductDetail;
      _productImages = updatedImages;
    });

    if (variation['unavailable_attribute_ids'] != null) {
      final newUnavailableIds = List<int>.from(
        variation['unavailable_attribute_ids'],
      );
      setState(() => _unavailableAttributeIds = newUnavailableIds);

      for (final setId in _selectedAttributes.keys.toList()) {
        final selectedAttribute = _selectedAttributes[setId];
        if (selectedAttribute != null &&
            _isAttributeUnavailable(selectedAttribute['id'] as int)) {
          final attributeSet = _attributeSets.firstWhere(
            (set) => set['id'].toString() == setId,
          );
          final availableAttribute =
              (attributeSet['attributes'] as List<dynamic>).firstWhere(
                (attr) => !_isAttributeUnavailable(attr['id'] as int),
                orElse: () => null,
              );
          if (availableAttribute != null) {
            _selectedAttributes[setId] = {
              'id': availableAttribute['id'],
              'title': availableAttribute['title'],
              'color': availableAttribute['color'],
              'slug': availableAttribute['slug'],
            };
          } else {
            _selectedAttributes.remove(setId);
          }
        }
      }
    }
  }

  Future<void> _handleAttributeSelection(
    String setId,
    Map<String, dynamic> attribute,
  ) async {
    setState(() => _isValidatingAttributes = true);

    try {
      if (_selectedAttributes[setId]?['id'] == attribute['id']) {
        _selectedAttributes.remove(setId);
      } else {
        _selectedAttributes[setId] = attribute;
      }
      _attributeErrors.remove(setId);

      if (_selectedAttributes.length == _attributeSets.length) {
        final productId = _productDetail['id'].toString();
        final attributes =
            _selectedAttributes.values
                .map((attr) => attr['id'] as int)
                .toList();
        final variation = await _productService.getProductVariation(
          int.parse(productId),
          attributes,
        );

        if (variation == null) {
          setState(
            () => _attributeErrors[setId] = 'product.invalid_combination'.tr(),
          );
        } else {
          _applyVariationToUi(variation);
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to update selection: ${e.toString()}'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isValidatingAttributes = false);
    }
  }

  bool _isAttributeUnavailable(int attributeId) =>
      _unavailableAttributeIds.contains(attributeId);

  // =================== Review Submission ===================

  Future<void> _pickImages() async {
    try {
      final List<XFile> images = await _imagePicker.pickMultiImage(
        maxWidth: 1920,
        maxHeight: 1920,
        imageQuality: 85,
      );

      if (images.isNotEmpty) {
        final List<File> newImages =
            images
                .take(6 - _selectedImages.length)
                .map((xFile) => File(xFile.path))
                .toList();

        setState(() {
          _selectedImages.addAll(newImages);
        });

        if (images.length > (6 - _selectedImages.length + newImages.length)) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('product.max_photos_reached'.tr()),
                backgroundColor: AppColors.warning,
              ),
            );
          }
        }
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('product.failed_to_pick_images'.tr()),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  void _removeImage(int index) {
    setState(() => _selectedImages.removeAt(index));
  }

  Future<void> _submitReview() async {
    if (_isSubmittingReview) return;
    FocusScope.of(context).unfocus();

    if (_selectedRating == 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('product.please_select_rating'.tr()),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }
    final String comment = _reviewCommentController.text.trim();
    if (comment.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('product.please_write_review'.tr()),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    setState(() => _isSubmittingReview = true);

    try {
      final int? pid = _currentProductId();
      if (pid == null) throw Exception('Missing product id');

      final result = await _productService.submitProductComment(
        productId: pid,
        rating: _selectedRating,
        comment: comment,
      );

      if (result['normalized'] != null) {
        setState(() {
          _reviews.insert(
            0,
            Review.fromJson(Map<String, dynamic>.from(result['normalized'])),
          );
          _hasReviewed = true;
        });
      } else if (result['raw'] != null) {
        final rawReview = Map<String, dynamic>.from(result['raw']);
        final review = Review.fromJson({
          'id': rawReview['id'],
          'star': _selectedRating,
          'comment': comment,
          'created_at':
              rawReview['createdAt'] ?? DateTime.now().toIso8601String(),
          'created_at_tz':
              rawReview['createdAt'] ?? DateTime.now().toIso8601String(),
          'user_name':
              result['userName'] ??
              await TokenService.getUserFullName() ??
              'Guest',
          'user_avatar': '',
          'images': [],
        });
        setState(() {
          _reviews.insert(0, review);
          _hasReviewed = true;
        });
      } else {
        await _loadReviewsAsync();
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('product.review_submitted_successfully'.tr()),
            backgroundColor: AppColors.success,
          ),
        );
      }

      if (mounted) {
        setState(() {
          _selectedRating = 0;
          _reviewCommentController.clear();
          _selectedImages.clear();
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString()),
            backgroundColor: AppColors.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmittingReview = false);
    }
  }

  // =================== UI Helpers ===================

  void _scrollToReviews() {
    if (_reviewsKey.currentContext != null) {
      Scrollable.ensureVisible(
        _reviewsKey.currentContext!,
        duration: const Duration(milliseconds: 500),
        curve: Curves.easeInOut,
      );
    }
  }

  // =================== Build Method ===================

  @override
  Widget build(BuildContext context) {
    // Pre-calculate common values
    final title = _productTitle(context);
    final shortDesc = _shortDescription(context);
    final longDesc = _longDescription(context);
    final brand =
        _product?.store?.toJson() ??
        _productDetail['brand'] as Map<String, dynamic>?;
    final categories =
        (_productDetail['categories'] ?? _productDetail['categores'])
            as List? ??
        const [];

    // Image sizing hints
    final mq = MediaQuery.of(context);
    final screenW = mq.size.width;
    final dpr = mq.devicePixelRatio.clamp(1.0, 3.0);
    final cacheW = (screenW * dpr).round();

    return Scaffold(
      backgroundColor: AppColors.getBackgroundColor(context),
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.black),
          onPressed: () => Navigator.pop(context, true),
        ),
        title: Text(
          'product.back_to_shop'.tr(),
          style: kAppTextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w500,
            color: Colors.black,
          ),
        ),
        actions: [
          GestureDetector(
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const CartScreen()),
              );
            },
            child: Stack(
              children: [
                IconButton(
                  icon: SvgPicture.asset(
                    'assets/images/icons/cart.svg',
                    width: 24,
                    height: 24,
                    colorFilter: const ColorFilter.mode(
                      Colors.black,
                      BlendMode.srcIn,
                    ),
                  ),
                  onPressed: null,
                ),
                if (_cartCount > 0)
                  Positioned(
                    right: 4,
                    bottom: 4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.getPrimaryTextColor(context),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        _cartCount.toString(),
                        style: kAppTextStyle(
                          color: AppColors.getCardBackgroundColor(context),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
      body:
          _isLoadingProduct
              ? _buildLoadingState()
              : _error.isNotEmpty
              ? _ErrorState(
                message: 'product.error_loading'.tr(),
                detail: _error,
                onRetry: _loadProductDetail,
              )
              : Stack(
                children: [
                  SingleChildScrollView(
                    controller: _scrollController,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // ===== Product Images =====
                        RepaintBoundary(
                          child: AspectRatio(
                            aspectRatio: 1,
                            child: Stack(
                              children: [
                                if (_productImages.isEmpty)
                                  Center(
                                    child: Icon(
                                      Icons.image_not_supported_outlined,
                                      size: 56,
                                      color: AppColors.getSecondaryTextColor(
                                        context,
                                      ),
                                    ),
                                  )
                                else
                                  PageView.builder(
                                    controller: _pageController,
                                    onPageChanged:
                                        (i) => setState(
                                          () => _selectedImageIndex = i,
                                        ),
                                    itemCount: _productImages.length,
                                    itemBuilder: (context, index) {
                                      final url = _productImages[index];
                                      return AppNetworkImage(
                                        url,
                                        fit: BoxFit.contain,
                                        cacheWidth: cacheW,
                                        errorBuilder:
                                            (_, __, ___) => Center(
                                              child: Icon(
                                                Icons.broken_image_outlined,
                                                size: 48,
                                                color:
                                                    AppColors.getSecondaryTextColor(
                                                      context,
                                                    ),
                                              ),
                                            ),
                                      );
                                    },
                                  ),
                                if (_productImages.isNotEmpty)
                                  Positioned(
                                    top: 16,
                                    right: 16,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 6,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppColors.getPrimaryTextColor(
                                          context,
                                        ).withAlpha(150),
                                        borderRadius: BorderRadius.circular(16),
                                      ),
                                      child: Text(
                                        '${_selectedImageIndex + 1} / ${_productImages.length}',
                                        style: kAppTextStyle(
                                          color:
                                              AppColors.getCardBackgroundColor(
                                                context,
                                              ),
                                          fontSize: 12,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),

                        Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // ===== Title =====
                              Text(
                                title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: kAppTextStyle(
                                  fontSize: 24,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.getPrimaryTextColor(context),
                                ),
                              ),
                              const SizedBox(height: 16),

                              // ===== Brand + Rating Row =====
                              _BrandAndRatingRow(
                                brand: brand,
                                reviewsAvg:
                                    _cachedReviewsAvg ??
                                    _product?.reviewsAvg ??
                                    0,
                                reviewsCount:
                                    _cachedReviewsCount ??
                                    _product?.reviewsCount ??
                                    0,
                                onTapRating: _scrollToReviews,
                                goToBrand: (id, name) {
                                  Navigator.pushReplacement(
                                    context,
                                    MaterialPageRoute(
                                      builder:
                                          (context) => MainScreen(
                                            initialIndex: 2,
                                            productScreen: ProductScreen(
                                              brandId: id,
                                              brandName: name,
                                            ),
                                          ),
                                    ),
                                  );
                                },
                                isWishlisted: _isWishlisted,
                                isBusy:
                                    _isAddingToWishlist ||
                                    _isRemovingFromWishlist,
                                toggleWishlist: _toggleWishlist,
                                share: () async {
                                  final String productUrl =
                                      _productDetail['url'] ??
                                      (_productDetail['slug']?.toString() ??
                                          '');
                                  final String shareText =
                                      '$title\n$productUrl';
                                  await SharePlus.instance.share(
                                    ShareParams(text: shareText),
                                  );
                                },
                              ),
                              const SizedBox(height: 16),

                              Divider(
                                color: AppColors.getBorderColor(context),
                                thickness: 1,
                              ),
                              const SizedBox(height: 16),

                              // ===== Categories + SKU =====
                              _CategoriesAndSku(
                                categories: categories,
                                sku:
                                    _product?.sku ??
                                    _productDetail['sku'] ??
                                    '',
                              ),

                              const SizedBox(height: 10),
                              Divider(
                                color: AppColors.getBorderColor(context),
                                thickness: 1,
                              ),
                              const SizedBox(height: 10),

                              // ===== Price + Stock =====
                              _PriceAndStock(
                                priceFormatted: _getFormattedPrice(),
                                originalPriceFormatted:
                                    _getFormattedOriginalPrice(),
                                hasDiscount: _hasDiscount(),
                                salePercent:
                                    _productDetail['sale_percent'] as int?,
                                isOutOfStock:
                                    _product?.isOutOfStock ??
                                    _productDetail['is_out_of_stock'] == true,
                                stockStatusLabel:
                                    _product?.stockStatusLabel ??
                                    _productDetail['stock_status_label'] ??
                                    '',
                              ),

                              const SizedBox(height: 8),

                              Divider(
                                color: AppColors.getBorderColor(context),
                                thickness: 1,
                              ),
                              const SizedBox(height: 10),

                              // ===== Attributes (Variations) =====
                              if (_attributeSets.isNotEmpty) ...[
                                _AttributeSets(
                                  attributeSets: _attributeSets,
                                  selectedAttributes: _selectedAttributes,
                                  attributeErrors: _attributeErrors,
                                  isValidating: _isValidatingAttributes,
                                  isAttributeUnavailable:
                                      _isAttributeUnavailable,
                                  onSelect: _handleAttributeSelection,
                                ),
                                const SizedBox(height: 16),
                              ],

                              // ===== Quantity + Add to Cart =====
                              _QuantityAndAddToCart(
                                quantity: _quantity,
                                isEditing: _isEditingQuantity,
                                controller: _quantityController,
                                focusNode: _quantityFocusNode,
                                onDecrease: () {
                                  if (_quantity > 1) {
                                    _updateQuantity(_quantity - 1);
                                  }
                                },
                                onIncrease: () {
                                  final int maxQuantity =
                                      _product?.quantity ??
                                      _productDetail['quantity'] as int? ??
                                      0;
                                  if (maxQuantity != 0 &&
                                      _quantity < maxQuantity) {
                                    _updateQuantity(_quantity + 1);
                                  }
                                },
                                onTapQuantity: _onQuantityTap,
                                onChangedQuantity: _onQuantityTextChanged,
                                onSubmitQuantity: (_) {
                                  _validateAndUpdateQuantity();
                                  _quantityFocusNode.unfocus();
                                },
                                onTapOutsideQuantity: () {
                                  _validateAndUpdateQuantity();
                                  _quantityFocusNode.unfocus();
                                },
                                onAddToCart:
                                    (_isAddingToCart ||
                                            (_product?.isOutOfStock ??
                                                _productDetail['is_out_of_stock'] ==
                                                    true))
                                        ? null
                                        : _addToCart,
                                isAddingToCart: _isAddingToCart,
                              ),

                              const SizedBox(height: 10),
                              Divider(
                                color: AppColors.getBorderColor(context),
                                thickness: 1,
                              ),
                              const SizedBox(height: 10),

                              // ===== Store Info =====
                              if (_product?.store != null ||
                                  (_productDetail['store'] != null &&
                                      _productDetail['store']['name'] !=
                                          null)) ...[
                                _StoreInfo(
                                  store:
                                      _product?.store?.toJson() ??
                                      _productDetail['store'],
                                ),
                                const SizedBox(height: 16),
                                Divider(
                                  color: AppColors.getBorderColor(context),
                                  thickness: 1,
                                ),
                                const SizedBox(height: 16),
                              ],

                              // ===== Long Description =====
                              Text(
                                'product.description'.tr(),
                                style: kAppTextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 8),
                              RepaintBoundary(
                                child: HtmlWidget(
                                  textStyle: kAppTextStyle(
                                    color: AppColors.getSecondaryTextColor(
                                      context,
                                    ),
                                  ),
                                  longDesc,
                                  customStylesBuilder: (element) {
                                    if (element.localName == 'img') {
                                      return {'max-width': '100%'};
                                    }
                                    return null;
                                  },
                                ),
                              ),

                              const SizedBox(height: 16),
                              Divider(
                                color: AppColors.getBorderColor(context),
                                thickness: 1,
                              ),

                              // ===== Reviews Section =====
                              _ReviewsBlock(
                                reviewsKey: _reviewsKey,
                                reviews: _reviews,
                                isLoading: _isLoadingReviews,
                                error: _reviewError,
                                avg:
                                    _cachedReviewsAvg ??
                                    _product?.reviewsAvg ??
                                    0.0,
                                count:
                                    _cachedReviewsCount ??
                                    _product?.reviewsCount ??
                                    0,
                                isLoggedIn: _isLoggedIn,
                                hasReviewed: _hasReviewed,
                                selectedRating: _selectedRating,
                                onTapStar:
                                    (i) => setState(() => _selectedRating = i),
                                commentController: _reviewCommentController,
                                onSubmit:
                                    _isSubmittingReview ? null : _submitReview,
                                isSubmitting: _isSubmittingReview,
                                parseDate: _websiteDate,
                              ),

                              const SizedBox(height: 24),
                              Divider(
                                color: AppColors.getBorderColor(context),
                                thickness: 1,
                              ),
                              const SizedBox(height: 24),

                              // ===== Related Products =====
                              Text(
                                'product.related_products'.tr(),
                                style: kAppTextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 16),

                              if (_isLoadingRelatedProducts)
                                const Center(
                                  child: CircularProgressIndicator(
                                    color: AppColors.primary,
                                  ),
                                )
                              else if (_relatedProducts.isEmpty)
                                Center(
                                  child: Text(
                                    'product.no_related_products'.tr(),
                                    style: kAppTextStyle(
                                      fontSize: 14,
                                      color: AppColors.getSecondaryTextColor(
                                        context,
                                      ),
                                      fontStyle: FontStyle.italic,
                                    ),
                                  ),
                                )
                              else
                                SingleChildScrollView(
                                  scrollDirection: Axis.horizontal,
                                  child: Row(
                                    children:
                                        _relatedProducts.map((product) {
                                          final titleRel = _relatedProductTitle(
                                            context,
                                            product,
                                          );
                                          final imgSmall =
                                              (product['image_with_sizes']?['small']
                                                      as List?)
                                                  ?.cast<String>()
                                                  .firstOrNull ??
                                              product['image_url']
                                                  ?.toString() ??
                                              '';
                                          final price =
                                              (product['price'] is int)
                                                  ? (product['price'] as int)
                                                      .toDouble()
                                                  : (product['price'] as num?)
                                                          ?.toDouble() ??
                                                      0.0;

                                          return Container(
                                            width: 180,
                                            margin: const EdgeInsets.only(
                                              right: 16,
                                            ),
                                            child: InkWell(
                                              onTap: () {
                                                final Map<String, dynamic>
                                                productData = {
                                                  'slug': product['slug'],
                                                  'url': product['slug'],
                                                  'title': titleRel,
                                                  'imageUrl': imgSmall,
                                                  'price': price,
                                                  'reviews':
                                                      product['reviews_count'] ??
                                                      0,
                                                  'rating':
                                                      (product['reviews_avg']
                                                              as num?)
                                                          ?.toDouble() ??
                                                      0.0,
                                                };
                                                if (productData['slug'] !=
                                                    null) {
                                                  Navigator.push(
                                                    context,
                                                    MaterialPageRoute(
                                                      builder:
                                                          (_) =>
                                                              ProductDetailScreen(
                                                                product:
                                                                    productData,
                                                              ),
                                                    ),
                                                  );
                                                } else {
                                                  ScaffoldMessenger.of(
                                                    context,
                                                  ).showSnackBar(
                                                    SnackBar(
                                                      content: Text(
                                                        'product.missing_slug'
                                                            .tr(),
                                                      ),
                                                      backgroundColor:
                                                          AppColors.error,
                                                    ),
                                                  );
                                                }
                                              },
                                              child: _RelatedProductCard(
                                                imageUrl: imgSmall,
                                                title: titleRel,
                                                price: price,
                                                originalPrice:
                                                    (product['original_price']
                                                            as num?)
                                                        ?.toDouble(),
                                                rating:
                                                    (product['reviews_avg']
                                                            as num?)
                                                        ?.toDouble(),
                                                reviewCount:
                                                    product['reviews_count']
                                                            is String
                                                        ? int.tryParse(
                                                              product['reviews_count'],
                                                            ) ??
                                                            0
                                                        : product['reviews_count']
                                                                as int? ??
                                                            0,
                                                stockStatus:
                                                    product['stock_status_label']
                                                        as String?,
                                                isOutOfStock:
                                                    product['is_out_of_stock']
                                                        as bool? ??
                                                    false,
                                                cacheW: (180 * dpr).round(),
                                              ),
                                            ),
                                          );
                                        }).toList(),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                  if (_isValidatingAttributes)
                    Positioned.fill(
                      child: Container(
                        color: Colors.black.withAlpha(60),
                        child: const Center(
                          child: CircularProgressIndicator(
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
      bottomNavigationBar: _BottomAddToCartBar(
        isAdding: _isAddingToCart,
        isBuying: false,
        isOutOfStock:
            _product?.isOutOfStock ?? _productDetail['is_out_of_stock'] == true,
        onAdd:
            (_isAddingToCart ||
                    (_product?.isOutOfStock ??
                        _productDetail['is_out_of_stock'] == true))
                ? null
                : _addToCart,
      ),
    );
  }

  // ===== Formatting helpers =====

  String _getFormattedPrice() {
    if (_product != null) {
      return _product!.priceFormatted;
    }
    final s = _productDetail['price_formatted']?.toString();
    if (s != null && s.isNotEmpty) return s;
    final p = (_productDetail['price'] as num?)?.toDouble();
    return p != null ? '\${p.toStringAsFixed(2)}' : '';
  }

  String _getFormattedOriginalPrice() {
    if (_product != null) {
      return _product!.originalPriceFormatted;
    }
    final s = _productDetail['original_price_formatted']?.toString();
    if (s != null && s.isNotEmpty) return s;
    final p = (_productDetail['original_price'] as num?)?.toDouble();
    return p != null ? '\${p.toStringAsFixed(2)}' : '';
  }

  bool _hasDiscount() {
    final currentPrice =
        _product?.price ?? (_productDetail['price'] as num?)?.toDouble();
    final originalPrice =
        _product?.originalPrice ??
        (_productDetail['original_price'] as num?)?.toDouble();
    if (currentPrice == null || originalPrice == null) return false;
    return (originalPrice - currentPrice).abs() > 0.01 &&
        originalPrice > currentPrice;
  }

  // ===== Loading State =====

  Widget _buildLoadingState() => const Stack(
    children: [
      SingleChildScrollView(
        physics: NeverScrollableScrollPhysics(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _ImagesSkeleton(),
            _ProductInfoSkeleton(),
            SizedBox(height: 100),
          ],
        ),
      ),
      _BottomBarSkeleton(),
    ],
  );
}

// =================== UI Component Widgets (Optimized) ===================

class _ErrorState extends StatelessWidget {
  final String message;
  final String detail;
  final VoidCallback onRetry;

  const _ErrorState({
    required this.message,
    required this.detail,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            message,
            style: kAppTextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w500,
              color: AppColors.error,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            detail,
            style: kAppTextStyle(
              fontSize: 14,
              color: AppColors.getSecondaryTextColor(context),
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: onRetry,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: Text(
              'common.retry'.tr(),
              style: kAppTextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: AppColors.getPrimaryTextColor(context),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BrandAndRatingRow extends StatelessWidget {
  final Map<String, dynamic>? brand;
  final double reviewsAvg;
  final int reviewsCount;
  final VoidCallback onTapRating;
  final void Function(int id, String name) goToBrand;

  final bool isWishlisted;
  final bool isBusy;
  final VoidCallback toggleWishlist;
  final VoidCallback share;

  const _BrandAndRatingRow({
    required this.brand,
    required this.reviewsAvg,
    required this.reviewsCount,
    required this.onTapRating,
    required this.goToBrand,
    required this.isWishlisted,
    required this.isBusy,
    required this.toggleWishlist,
    required this.share,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        // Brand + rating (left)
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (brand != null &&
                  (brand!['name']?.toString().isNotEmpty ?? false)) ...[
                Row(
                  children: [
                    Text(
                      'product.brand'.tr(),
                      style: kAppTextStyle(
                        color: AppColors.getSecondaryTextColor(context),
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(width: 5),
                    GestureDetector(
                      onTap:
                          () => goToBrand(
                            brand!['id'] as int,
                            brand!['name'].toString(),
                          ),
                      child: Text(
                        brand!['name'].toString(),
                        style: kAppTextStyle(
                          color: AppColors.info,
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
              ],
              GestureDetector(
                onTap: onTapRating,
                child: Row(
                  children: [
                    Row(
                      children: List.generate(
                        5,
                        (index) => Icon(
                          Icons.star,
                          size: 18,
                          color:
                              index < reviewsAvg.floor()
                                  ? AppColors.primary
                                  : AppColors.getBorderColor(context),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '$reviewsCount',
                      style: kAppTextStyle(
                        fontSize: 16,
                        color: AppColors.getSecondaryTextColor(context),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        // Actions (right)
        SizedBox(
          width: 100,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              // Wishlist
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: AppColors.getBorderColor(context),
                    width: 1,
                  ),
                ),
                child: IconButton(
                  padding: EdgeInsets.zero,
                  onPressed: isBusy ? null : toggleWishlist,
                  icon:
                      isBusy
                          ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                Colors.red,
                              ),
                            ),
                          )
                          : Icon(
                            isWishlisted
                                ? Icons.favorite
                                : Icons.favorite_border,
                            color:
                                isWishlisted
                                    ? AppColors.error
                                    : AppColors.getSecondaryTextColor(context),
                            size: 20,
                          ),
                ),
              ),
              const SizedBox(width: 8),
              // Share
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: AppColors.getBorderColor(context),
                    width: 1,
                  ),
                ),
                child: IconButton(
                  padding: EdgeInsets.zero,
                  onPressed: share,
                  icon: Icon(
                    Icons.share_outlined,
                    color: AppColors.getSecondaryTextColor(context),
                    size: 20,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _CategoriesAndSku extends StatelessWidget {
  final List categories;
  final String sku;
  const _CategoriesAndSku({required this.categories, required this.sku});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'product.categories'.tr(),
              style: kAppTextStyle(
                color: AppColors.getPrimaryTextColor(context),
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child:
                  categories.isEmpty
                      ? Text(
                        '-',
                        style: kAppTextStyle(
                          color: AppColors.getSecondaryTextColor(context),
                          fontSize: 14,
                        ),
                      )
                      : Wrap(
                        spacing: 8,
                        children:
                            categories.asMap().entries.map<Widget>((entry) {
                              final index = entry.key;
                              final category =
                                  entry.value as Map<String, dynamic>? ?? {};
                              final isLast = index == categories.length - 1;
                              final currentLocale = context.locale.languageCode;
                              final catName =
                                  (currentLocale == 'ar')
                                      ? (category['nameAr'] ??
                                          category['name'] ??
                                          '-')
                                      : (category['nameEn'] ??
                                          category['name'] ??
                                          '-');
                              return Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    catName,
                                    style: kAppTextStyle(
                                      color: AppColors.primary,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  if (!isLast)
                                    Text(
                                      ', ',
                                      style: kAppTextStyle(
                                        color: AppColors.getSecondaryTextColor(
                                          context,
                                        ),
                                        fontSize: 14,
                                      ),
                                    ),
                                ],
                              );
                            }).toList(),
                      ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'product.sku'.tr(),
              style: kAppTextStyle(
                color: AppColors.getPrimaryTextColor(context),
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                sku,
                style: kAppTextStyle(
                  color: AppColors.getSecondaryTextColor(context),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _PriceAndStock extends StatelessWidget {
  final String priceFormatted;
  final String originalPriceFormatted;
  final bool hasDiscount;
  final int? salePercent;
  final bool isOutOfStock;
  final String stockStatusLabel;

  const _PriceAndStock({
    required this.priceFormatted,
    required this.originalPriceFormatted,
    required this.hasDiscount,
    required this.salePercent,
    required this.isOutOfStock,
    required this.stockStatusLabel,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Directionality(
          textDirection: Directionality.of(context),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Row(
                children: [
                  Text(
                    priceFormatted,
                    style: kAppTextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: AppColors.priceColor,
                    ),
                  ),
                  const SizedBox(width: 4),
                  SvgPicture.asset(
                    'assets/svg/Saudi_Riyal_Symbol.svg',
                    width: 16,
                    height: 16,
                    colorFilter: const ColorFilter.mode(
                      AppColors.priceColor,
                      BlendMode.srcIn,
                    ),
                  ),
                ],
              ),
              if (hasDiscount) ...[
                const SizedBox(width: 12),
                Row(
                  children: [
                    Text(
                      originalPriceFormatted,
                      style: kAppTextStyle(
                        fontSize: 16,
                        decoration: TextDecoration.lineThrough,
                        color: AppColors.originalPriceColor,
                      ),
                    ),
                    const SizedBox(width: 4),
                    SvgPicture.asset(
                      'assets/svg/Saudi_Riyal_Symbol.svg',
                      width: 16,
                      height: 16,
                      colorFilter: const ColorFilter.mode(
                        AppColors.originalPriceColor,
                        BlendMode.srcIn,
                      ),
                    ),
                  ],
                ),
              ],
              if (salePercent != null && salePercent! > 0) ...[
                const SizedBox(width: 12),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8.0,
                    vertical: 4.0,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.priceColor.withAlpha(0x33),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    'product.sale_off'.tr(
                      namedArgs: {'percent': salePercent.toString()},
                    ),
                    style: kAppTextStyle(
                      fontSize: 14,
                      color: AppColors.priceColor,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Text(
              'product.status'.tr(),
              style: kAppTextStyle(fontSize: 16, fontWeight: FontWeight.w500),
            ),
            const SizedBox(width: 8),
            Text(
              stockStatusLabel,
              style: kAppTextStyle(
                fontSize: 16,
                color: isOutOfStock ? AppColors.error : AppColors.success,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _AttributeSets extends StatelessWidget {
  final List attributeSets;
  final Map<String, Map<String, dynamic>> selectedAttributes;
  final Map<String, String> attributeErrors;
  final bool isValidating;
  final bool Function(int) isAttributeUnavailable;
  final void Function(String, Map<String, dynamic>) onSelect;

  const _AttributeSets({
    required this.attributeSets,
    required this.selectedAttributes,
    required this.attributeErrors,
    required this.isValidating,
    required this.isAttributeUnavailable,
    required this.onSelect,
  });

  Color _parseColor(BuildContext context, String? colorString) {
    if (colorString == null || colorString.isEmpty) {
      return AppColors.getSkeletonColor(context);
    }
    final trimmedColor = colorString.trim();
    if (trimmedColor.startsWith('#')) {
      final hex = trimmedColor.substring(1);
      final value = int.tryParse(hex.length == 6 ? '0xFF$hex' : '0xFF000000');
      return value != null ? Color(value) : AppColors.getSkeletonColor(context);
    }
    if (trimmedColor.toLowerCase().startsWith('rgb(') &&
        trimmedColor.endsWith(')')) {
      final rgbValues =
          trimmedColor
              .substring(4, trimmedColor.length - 1)
              .split(',')
              .map((v) => int.tryParse(v.trim()) ?? 0)
              .toList();
      if (rgbValues.length == 3) {
        return Color.fromRGBO(
          rgbValues[0].clamp(0, 255),
          rgbValues[1].clamp(0, 255),
          rgbValues[2].clamp(0, 255),
          1.0,
        );
      }
    }
    return AppColors.getSkeletonColor(context);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children:
          attributeSets.map<Widget>((attributeSet) {
            final setId = attributeSet['id'].toString();
            final isVisual = attributeSet['display_layout'] == 'visual';
            final hasError = attributeErrors.containsKey(setId);
            final selectedAttribute = selectedAttributes[setId];

            return Container(
              margin: const EdgeInsets.only(bottom: 16),
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 200),
                opacity: isValidating ? 0.75 : 1.0,
                child: IgnorePointer(
                  ignoring: isValidating,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            attributeSet['title'] as String,
                            style: kAppTextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w500,
                              color:
                                  hasError
                                      ? AppColors.error
                                      : AppColors.getPrimaryTextColor(context),
                            ),
                          ),
                          if (selectedAttribute != null) ...[
                            const SizedBox(width: 8),
                            Text(
                              ': ${selectedAttribute['title']}',
                              style: kAppTextStyle(
                                fontSize: 16,
                                color: AppColors.getSecondaryTextColor(context),
                              ),
                            ),
                          ],
                          if (isValidating) ...[
                            const SizedBox(width: 8),
                            const SizedBox(
                              width: 12,
                              height: 12,
                              child: CircularProgressIndicator(
                                strokeWidth: 1.5,
                                color: Colors.grey,
                              ),
                            ),
                          ],
                        ],
                      ),
                      if (hasError) ...[
                        const SizedBox(height: 4),
                        Text(
                          attributeErrors[setId]!,
                          style: kAppTextStyle(
                            fontSize: 12,
                            color: AppColors.error,
                          ),
                        ),
                      ],
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children:
                            (attributeSet['attributes'] as List<dynamic>).map<
                              Widget
                            >((attribute) {
                              final isSelected =
                                  selectedAttributes[setId]?['id'] ==
                                  attribute['id'];
                              final isUnavailable = isAttributeUnavailable(
                                attribute['id'] as int,
                              );

                              if (isVisual) {
                                final attributeColor = _parseColor(
                                  context,
                                  (attribute['color'] as String?),
                                );
                                return Tooltip(
                                  message: attribute['title'] as String,
                                  child: GestureDetector(
                                    onTap:
                                        isUnavailable
                                            ? null
                                            : () => onSelect(setId, {
                                              'id': attribute['id'],
                                              'title': attribute['title'],
                                              'color': attribute['color'],
                                              'slug': attribute['slug'],
                                            }),
                                    child: Container(
                                      width: 40,
                                      height: 40,
                                      decoration: BoxDecoration(
                                        color: attributeColor.withValues(
                                          alpha: isUnavailable ? .3 : 1,
                                        ),
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color:
                                              isSelected
                                                  ? AppColors.getPrimaryTextColor(
                                                    context,
                                                  )
                                                  : isUnavailable
                                                  ? AppColors.getSecondaryTextColor(
                                                    context,
                                                  )
                                                  : hasError
                                                  ? Colors.red
                                                  : AppColors.getBorderColor(
                                                    context,
                                                  ),
                                          width: isSelected ? 2 : 1,
                                        ),
                                      ),
                                      child:
                                          isSelected
                                              ? const Icon(
                                                Icons.check,
                                                color: Colors.white,
                                                size: 16,
                                              )
                                              : isUnavailable
                                              ? Icon(
                                                Icons.close,
                                                color:
                                                    AppColors.getSecondaryTextColor(
                                                      context,
                                                    ),
                                                size: 16,
                                              )
                                              : null,
                                    ),
                                  ),
                                );
                              }
                              return GestureDetector(
                                onTap:
                                    isUnavailable
                                        ? null
                                        : () => onSelect(setId, {
                                          'id': attribute['id'],
                                          'title': attribute['title'],
                                          'color': attribute['color'],
                                          'slug': attribute['slug'],
                                        }),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color:
                                        isSelected
                                            ? AppColors.getPrimaryTextColor(
                                              context,
                                            )
                                            : isUnavailable
                                            ? AppColors.getSkeletonColor(
                                              context,
                                            )
                                            : AppColors.getSurfaceColor(
                                              context,
                                            ),
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                      color:
                                          isSelected
                                              ? AppColors.getPrimaryTextColor(
                                                context,
                                              )
                                              : isUnavailable
                                              ? AppColors.getBorderColor(
                                                context,
                                              )
                                              : hasError
                                              ? Colors.red
                                              : AppColors.getBorderColor(
                                                context,
                                              ),
                                      width: 1,
                                    ),
                                  ),
                                  child: Text(
                                    attribute['title'] as String,
                                    style: kAppTextStyle(
                                      color:
                                          isSelected
                                              ? AppColors.getSurfaceColor(
                                                context,
                                              )
                                              : isUnavailable
                                              ? AppColors.getSecondaryTextColor(
                                                context,
                                              )
                                              : AppColors.getPrimaryTextColor(
                                                context,
                                              ),
                                      fontSize: 14,
                                      fontWeight: FontWeight.w400,
                                    ),
                                  ),
                                ),
                              );
                            }).toList(),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }).toList(),
    );
  }
}

class _QuantityAndAddToCart extends StatelessWidget {
  final int quantity;
  final bool isEditing;
  final TextEditingController controller;
  final FocusNode focusNode;
  final VoidCallback onDecrease;
  final VoidCallback onIncrease;
  final VoidCallback onTapQuantity;
  final ValueChanged<String> onChangedQuantity;
  final ValueChanged<String> onSubmitQuantity;
  final VoidCallback onTapOutsideQuantity;
  final VoidCallback? onAddToCart;
  final bool isAddingToCart;

  const _QuantityAndAddToCart({
    required this.quantity,
    required this.isEditing,
    required this.controller,
    required this.focusNode,
    required this.onDecrease,
    required this.onIncrease,
    required this.onTapQuantity,
    required this.onChangedQuantity,
    required this.onSubmitQuantity,
    required this.onTapOutsideQuantity,
    required this.onAddToCart,
    required this.isAddingToCart,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'product.quantity'.tr(),
          style: kAppTextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w500,
            color: AppColors.getPrimaryTextColor(context),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 4.0,
                vertical: 2.0,
              ),
              decoration: BoxDecoration(
                color: AppColors.getSurfaceColor(context),
                border: Border.all(color: AppColors.getBorderColor(context)),
                borderRadius: BorderRadius.circular(8.0),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _SquareIconButton(icon: Icons.remove, onTap: onDecrease),
                  SizedBox(
                    width: 60,
                    child:
                        isEditing
                            ? TextField(
                              controller: controller,
                              focusNode: focusNode,
                              textAlign: TextAlign.center,
                              keyboardType: TextInputType.number,
                              style: kAppTextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: AppColors.getPrimaryTextColor(context),
                              ),
                              decoration: const InputDecoration(
                                border: InputBorder.none,
                                contentPadding: EdgeInsets.zero,
                                isDense: true,
                              ),
                              onChanged: onChangedQuantity,
                              onSubmitted: onSubmitQuantity,
                              onTapOutside: (_) => onTapOutsideQuantity(),
                            )
                            : GestureDetector(
                              onTap: onTapQuantity,
                              child: Container(
                                height: 40,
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
                            ),
                  ),
                  _SquareIconButton(icon: Icons.add, onTap: onIncrease),
                ],
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: SizedBox(
                height: 52,
                child: ElevatedButton.icon(
                  icon:
                      isAddingToCart
                          ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                Colors.black,
                              ),
                            ),
                          )
                          : SvgPicture.asset(
                            'assets/images/icons/cart.svg',
                            width: 18,
                            height: 18,
                            colorFilter: const ColorFilter.mode(
                              Colors.black,
                              BlendMode.srcIn,
                            ),
                          ),
                  label: Text(
                    'product.add_to_cart'.tr(),
                    style: kAppTextStyle(
                      color: Colors.black,
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                    ),
                  ),
                  onPressed: onAddToCart,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.black,
                    elevation: 0,
                    shadowColor: Colors.transparent,
                    padding: const EdgeInsets.symmetric(
                      vertical: 0,
                      horizontal: 16,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    disabledBackgroundColor: AppColors.getSecondaryTextColor(
                      context,
                    ),
                    disabledForegroundColor: AppColors.getSecondaryTextColor(
                      context,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _SquareIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  const _SquareIconButton({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 40,
      height: 40,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Center(
            child: Icon(
              icon,
              size: 20,
              color: AppColors.getPrimaryTextColor(context),
            ),
          ),
        ),
      ),
    );
  }
}

class _StoreInfo extends StatelessWidget {
  final Map<String, dynamic> store;
  const _StoreInfo({required this.store});

  @override
  Widget build(BuildContext context) {
    final storeRating = (store['reviews_avg'] as num?)?.toDouble() ?? 5.0;
    final storeReviewCount = store['reviews_count'] ?? 0;
    final positiveRating = store['positive_rating'] ?? 100;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.getCardBackgroundColor(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.getBorderColor(context), width: 1),
      ),
      child: Row(
        children: [
          Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              color: AppColors.getPrimaryTextColor(context),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Center(
              child: Text(
                (store['name']?.toString().isNotEmpty ?? false)
                    ? store['name'].toString().substring(0, 2).toUpperCase()
                    : 'ST',
                style: kAppTextStyle(
                  color: AppColors.getBackgroundColor(context),
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  store['name']?.toString().toUpperCase() ?? '',
                  style: kAppTextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppColors.getPrimaryTextColor(context),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '$positiveRating% Positive customer\'s rating',
                  style: kAppTextStyle(
                    fontSize: 14,
                    color: AppColors.getSecondaryTextColor(context),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Row(
                      children: List.generate(
                        5,
                        (index) => Icon(
                          Icons.star,
                          size: 16,
                          color:
                              index < storeRating.floor()
                                  ? AppColors.primary
                                  : AppColors.getBorderColor(context),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '$storeReviewCount ratings',
                      style: kAppTextStyle(
                        fontSize: 14,
                        color: AppColors.getSecondaryTextColor(context),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ReviewsBlock extends StatelessWidget {
  final Key reviewsKey;
  final List<Review> reviews;
  final bool isLoading;
  final String? error;
  final double avg;
  final int count;
  final bool isLoggedIn;
  final bool hasReviewed;
  final int selectedRating;
  final void Function(int) onTapStar;
  final TextEditingController commentController;
  final VoidCallback? onSubmit;
  final bool isSubmitting;
  final String Function(String) parseDate;

  const _ReviewsBlock({
    required this.reviewsKey,
    required this.reviews,
    required this.isLoading,
    required this.error,
    required this.avg,
    required this.count,
    required this.isLoggedIn,
    required this.hasReviewed,
    required this.selectedRating,
    required this.onTapStar,
    required this.commentController,
    required this.onSubmit,
    required this.isSubmitting,
    required this.parseDate,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      key: reviewsKey,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              '${'product.reviews'.tr()} (${reviews.length})',
              style: kAppTextStyle(
                fontSize: 18,
                color: AppColors.getPrimaryTextColor(context),
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (count > 0)
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                avg.toStringAsFixed(2),
                style: kAppTextStyle(
                  fontSize: 48,
                  color: const Color(0xFF689F38),
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(width: 16),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: List.generate(
                      5,
                      (index) => Icon(
                        index < avg ? Icons.star : Icons.star_border_outlined,
                        color:
                            index < avg
                                ? AppColors.primary
                                : AppColors.getBorderColor(context),
                        size: 22,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${reviews.length} ${'product.reviews'.tr()}',
                    style: kAppTextStyle(
                      fontSize: 14,
                      color: AppColors.getSecondaryTextColor(context),
                    ),
                  ),
                ],
              ),
            ],
          ),
        const SizedBox(height: 16),
        if (isLoggedIn && !hasReviewed)
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr('reviews.submit_your_review'),
                style: kAppTextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: AppColors.getPrimaryTextColor(context),
                ),
              ),
              const SizedBox(height: 24),
              Text(
                tr('reviews.your_rating'),
                style: kAppTextStyle(
                  fontSize: 16,
                  color: AppColors.getPrimaryTextColor(context),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: List.generate(
                  5,
                  (index) => GestureDetector(
                    onTap: () => onTapStar(index + 1),
                    child: Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Icon(
                        index < selectedRating ? Icons.star : Icons.star_border,
                        size: 32,
                        color:
                            index < selectedRating
                                ? AppColors.primary
                                : AppColors.getSecondaryTextColor(context),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 32),
              TextField(
                controller: commentController,
                decoration: InputDecoration(
                  hintText: tr('reviews.write_review_hint'),
                  hintStyle: kAppTextStyle(
                    color: AppColors.getHintTextColor(context),
                    fontSize: 16,
                  ),
                  filled: true,
                  fillColor: AppColors.getSurfaceColor(context),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(
                      color: AppColors.getBorderColor(context),
                    ),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(
                      color: AppColors.getBorderColor(context),
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: const BorderSide(
                      color: AppColors.primary,
                      width: 2,
                    ),
                  ),
                  contentPadding: const EdgeInsets.all(16),
                ),
                maxLines: 6,
                minLines: 4,
              ),
              const SizedBox(height: 32),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: onSubmit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(vertical: 18),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    elevation: 0,
                  ),
                  child:
                      isSubmitting
                          ? Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    Colors.black,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Text(
                                tr('reviews.submitting'),
                                style: kAppTextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.black,
                                ),
                              ),
                            ],
                          )
                          : Text(
                            tr('reviews.submit_review'),
                            style: kAppTextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: Colors.black,
                            ),
                          ),
                ),
              ),
            ],
          )
        else if (isLoggedIn && hasReviewed)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppColors.getCardBackgroundColor(context),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: AppColors.success.withAlpha(77),
                width: 1,
              ),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.check_circle_outline,
                  color: AppColors.success,
                  size: 24,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'product.you_already_reviewed'.tr(),
                    style: kAppTextStyle(
                      fontSize: 16,
                      color: AppColors.getPrimaryTextColor(context),
                    ),
                  ),
                ),
              ],
            ),
          )
        else
          Column(
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: AppColors.getCardBackgroundColor(context),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: AppColors.getBorderColor(context),
                    width: 1,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'sign_in_to_review'.tr(),
                      style: kAppTextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                        color: AppColors.getPrimaryTextColor(context),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'share_your_experience_with_other_customers'.tr(),
                      style: kAppTextStyle(
                        fontSize: 14,
                        color: AppColors.getSecondaryTextColor(context),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const SignInScreen()),
                    ).then((_) {});
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    elevation: 0,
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
        const SizedBox(height: 24),
        Text(
          'product.top_reviews'.tr(),
          style: kAppTextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 16),
        if (isLoading)
          const Center(
            child: CircularProgressIndicator(color: AppColors.primary),
          )
        else if (error != null)
          Center(
            child: Text(
              error!,
              style: kAppTextStyle(color: AppColors.error, fontSize: 14),
            ),
          )
        else if (reviews.isEmpty)
          Center(
            child: Text(
              'no_review_yet'.tr(),
              style: kAppTextStyle(
                color: AppColors.getSecondaryTextColor(context),
                fontSize: 14,
              ),
            ),
          )
        else
          Column(
            children:
                reviews.asMap().entries.map((entry) {
                  final index = entry.key;
                  final review = entry.value;
                  final isLast = index == reviews.length - 1;
                  final displayName = review.userName.trim();
                  final displayDate = parseDate(
                    review.createdAtTz.isNotEmpty
                        ? review.createdAtTz
                        : review.createdAt,
                  );
                  return Column(
                    children: [
                      _ReviewItem(
                        name: displayName,
                        rating: review.star,
                        date: displayDate,
                        comment: review.comment,
                        images: review.images.map((i) => i.fullUrl).toList(),
                      ),
                      if (!isLast) ...[
                        const SizedBox(height: 16),
                        Divider(
                          color: AppColors.getBorderColor(context),
                          thickness: 1,
                        ),
                        const SizedBox(height: 16),
                      ],
                    ],
                  );
                }).toList(),
          ),
      ],
    );
  }
}

class _ReviewItem extends StatelessWidget {
  final String name;
  final int rating;
  final String date;
  final String comment;
  final List<String> images;

  const _ReviewItem({
    required this.name,
    required this.rating,
    required this.date,
    required this.comment,
    required this.images,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: List.generate(
                      5,
                      (index) => Icon(
                        Icons.star,
                        size: 16,
                        color:
                            index < rating
                                ? AppColors.primary
                                : AppColors.getBorderColor(context),
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Text(
                        name,
                        style: kAppTextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        ' - ',
                        style: kAppTextStyle(
                          fontSize: 12,
                          color: AppColors.getSecondaryTextColor(context),
                        ),
                      ),
                      Text(
                        date,
                        style: kAppTextStyle(
                          fontSize: 12,
                          color: AppColors.getSecondaryTextColor(context),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    comment,
                    style: kAppTextStyle(
                      fontSize: 14,
                      color: AppColors.getPrimaryTextColor(context),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (images.isNotEmpty) ...[
          const SizedBox(height: 16),
          SizedBox(
            height: 50,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: images.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder:
                  (context, index) => GestureDetector(
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder:
                              (_) => Scaffold(
                                backgroundColor: Colors.black,
                                appBar: AppBar(
                                  backgroundColor: Colors.black,
                                  iconTheme: const IconThemeData(
                                    color: Colors.white,
                                  ),
                                  title: Text(
                                    '${index + 1}/${images.length}',
                                    style: kAppTextStyle(
                                      color: Colors.white,
                                      fontSize: 16,
                                    ),
                                  ),
                                ),
                                body: PhotoViewGallery.builder(
                                  itemCount: images.length,
                                  builder:
                                      (_, i) => PhotoViewGalleryPageOptions(
                                        imageProvider: NetworkImage(images[i]),
                                        minScale:
                                            PhotoViewComputedScale.contained,
                                        maxScale:
                                            PhotoViewComputedScale.covered * 2,
                                        initialScale:
                                            PhotoViewComputedScale.contained,
                                      ),
                                  scrollPhysics: const BouncingScrollPhysics(),
                                  backgroundDecoration: const BoxDecoration(
                                    color: Colors.black,
                                  ),
                                  pageController: PageController(
                                    initialPage: index,
                                  ),
                                ),
                              ),
                        ),
                      );
                    },
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: AppColors.getBorderColor(context),
                          width: 1,
                        ),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(7),
                        child: AppNetworkImage(
                          images[index],
                          height: 50,
                          width: 50,
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                  ),
            ),
          ),
        ],
      ],
    );
  }
}

class _RelatedProductCard extends StatelessWidget {
  final String imageUrl;
  final String title;
  final double price;
  final double? originalPrice;
  final double? rating;
  final int reviewCount;
  final String? stockStatus;
  final bool isOutOfStock;
  final int cacheW;

  const _RelatedProductCard({
    required this.imageUrl,
    required this.title,
    required this.price,
    this.originalPrice,
    this.rating,
    required this.reviewCount,
    required this.stockStatus,
    required this.isOutOfStock,
    required this.cacheW,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.getSurfaceColor(context),
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withAlpha(26),
            spreadRadius: 1,
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Stack(
            children: [
              ClipRRect(
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(12),
                ),
                child: AppNetworkImage(
                  imageUrl,
                  height: 120,
                  width: double.infinity,
                  fit: BoxFit.cover,
                  cacheWidth: cacheW,
                ),
              ),
              if (isOutOfStock)
                Positioned(
                  top: 8,
                  left: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.error,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      'product.out_of_stock'.tr(),
                      style: kAppTextStyle(
                        fontSize: 10,
                        color: Colors.white,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: kAppTextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                if (rating != null) ...[
                  Row(
                    children: [
                      Row(
                        children: List.generate(
                          5,
                          (index) => Icon(
                            index < rating!.floor()
                                ? Icons.star
                                : Icons.star_border,
                            size: 14,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '($reviewCount)',
                        style: kAppTextStyle(
                          fontSize: 12,
                          color: AppColors.getSecondaryTextColor(context),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                ],
                Directionality(
                  textDirection: Directionality.of(context),
                  child: Row(
                    children: [
                      Flexible(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                price.toStringAsFixed(2),
                                style: kAppTextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.primary,
                                ),
                                overflow: TextOverflow.ellipsis,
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
                      if (originalPrice != null && originalPrice! > price) ...[
                        const SizedBox(width: 8),
                        Flexible(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  originalPrice!.toStringAsFixed(2),
                                  style: kAppTextStyle(
                                    fontSize: 12,
                                    decoration: TextDecoration.lineThrough,
                                    color: AppColors.originalPriceColor,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 4),
                              SvgPicture.asset(
                                'assets/svg/Saudi_Riyal_Symbol.svg',
                                width: 12,
                                height: 12,
                                colorFilter: const ColorFilter.mode(
                                  AppColors.originalPriceColor,
                                  BlendMode.srcIn,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (stockStatus != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    stockStatus!,
                    style: kAppTextStyle(
                      fontSize: 12,
                      color: isOutOfStock ? AppColors.error : AppColors.success,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BottomAddToCartBar extends StatelessWidget {
  final bool isAdding;
  final bool isBuying;
  final bool isOutOfStock;
  final VoidCallback? onAdd;

  const _BottomAddToCartBar({
    required this.isAdding,
    required this.isBuying,
    required this.isOutOfStock,
    required this.onAdd,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
      decoration: BoxDecoration(
        color: AppColors.getSurfaceColor(context),
        borderRadius: BorderRadius.circular(12),
      ),
      child: SafeArea(
        child: Row(
          children: [
            Expanded(
              child: ElevatedButton.icon(
                icon:
                    isAdding
                        ? SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor: AlwaysStoppedAnimation<Color>(
                              Theme.of(context).primaryColor,
                            ),
                          ),
                        )
                        : SvgPicture.asset(
                          'assets/images/icons/cart.svg',
                          width: 20,
                          height: 20,
                          colorFilter: ColorFilter.mode(
                            Theme.of(context).textTheme.bodyLarge?.color ??
                                Colors.black,
                            BlendMode.srcIn,
                          ),
                        ),
                label: Text(
                  'product.add_to_cart'.tr(),
                  style: kAppTextStyle(
                    color:
                        Theme.of(context).textTheme.bodyLarge?.color ??
                        Colors.black,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
                onPressed:
                    (isAdding || isBuying || isOutOfStock) ? null : onAdd,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  side: BorderSide(
                    color: AppColors.getBorderColor(context),
                    width: 1,
                  ),
                  disabledBackgroundColor: Colors.transparent,
                  disabledForegroundColor: AppColors.getSecondaryTextColor(
                    context,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// =================== Skeletons (const-friendly) ===================

class _ImagesSkeleton extends StatelessWidget {
  const _ImagesSkeleton();

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1,
      child: Container(
        width: double.infinity,
        height: double.infinity,
        color: AppColors.getSkeletonColor(context),
      ),
    );
  }
}

class _ProductInfoSkeleton extends StatelessWidget {
  const _ProductInfoSkeleton();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _skel(width: double.infinity, height: 24, radius: 12),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        _skel(width: 40, height: 16, radius: 8),
                        const SizedBox(width: 5),
                        _skel(width: 80, height: 16, radius: 8),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Row(
                          children: List.generate(
                            5,
                            (_) => Padding(
                              padding: const EdgeInsets.only(right: 2),
                              child: _skel(width: 18, height: 18, radius: 9),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        _skel(width: 30, height: 16, radius: 8),
                      ],
                    ),
                  ],
                ),
              ),
              SizedBox(
                width: 160,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    _circleBtn(context),
                    const SizedBox(width: 8),
                    _circleBtn(context),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            height: 1,
            color: AppColors.getBorderColor(context),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              _skel(width: 80, height: 16, radius: 8),
              const SizedBox(width: 12),
              Expanded(
                child: Wrap(
                  spacing: 8,
                  children: List.generate(
                    3,
                    (i) => Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _skel(
                          width: const [60.0, 80.0, 70.0][i],
                          height: 14,
                          radius: 7,
                        ),
                        if (i < 2)
                          Padding(
                            padding: const EdgeInsets.only(left: 2),
                            child: _skel(width: 8, height: 14, radius: 7),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              _skel(width: 80, height: 16, radius: 8),
              const SizedBox(width: 12),
              _skel(width: 120, height: 16, radius: 8),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            height: 1,
            color: AppColors.getBorderColor(context),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _skel(width: 100, height: 16, radius: 8),
              const SizedBox(width: 12),
              _skel(width: 80, height: 16, radius: 8),
              const SizedBox(width: 12),
              _skel(width: 60, height: 24, radius: 12),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              _skel(width: 50, height: 16, radius: 8),
              const SizedBox(width: 8),
              _skel(width: 80, height: 16, radius: 8),
            ],
          ),
          const SizedBox(height: 16),
          Column(
            children: List.generate(
              3,
              (i) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _skel(
                  width: i == 2 ? 200 : double.infinity,
                  height: 14,
                  radius: 7,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  static Widget _circleBtn(BuildContext context) => Container(
    width: 44,
    height: 44,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      border: Border.all(color: AppColors.getBorderColor(context)),
      color: AppColors.getSkeletonColor(context),
    ),
  );

  static Widget _skel({
    required double width,
    required double height,
    required double radius,
  }) => Container(
    width: width,
    height: height,
    decoration: BoxDecoration(
      color: Colors.black12,
      borderRadius: BorderRadius.circular(radius),
    ),
  );
}

class _BottomBarSkeleton extends StatelessWidget {
  const _BottomBarSkeleton();

  @override
  Widget build(BuildContext context) {
    return Positioned(
      bottom: 0,
      left: 0,
      right: 0,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
        decoration: BoxDecoration(
          color: AppColors.getSurfaceColor(context),
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
              color: Colors.grey.withAlpha(25),
              spreadRadius: 1,
              blurRadius: 8,
              offset: const Offset(0, -2),
            ),
          ],
        ),
        child: SafeArea(
          child: Row(
            children: [
              Expanded(
                child: Container(
                  height: 48,
                  decoration: BoxDecoration(
                    color: AppColors.getSkeletonColor(context),
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Container(
                  height: 48,
                  decoration: BoxDecoration(
                    color: AppColors.getSkeletonColor(context),
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// =================== Extensions ===================

extension _StringX on String {
  String ifEmpty(String Function() other) => trim().isEmpty ? other() : this;
}

extension _ListX<T> on List<T> {
  T? get firstOrNull => isEmpty ? null : this[0];
}
