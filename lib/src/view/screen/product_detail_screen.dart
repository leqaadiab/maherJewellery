import 'dart:async';
import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_widget_from_html/flutter_widget_from_html.dart';
import 'package:image_picker/image_picker.dart';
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
import 'package:martfury/src/view/screen/checkout_screen.dart';
import 'package:martfury/src/view/screen/main_screen.dart';
import 'package:martfury/src/view/screen/product_screen.dart';
import 'package:martfury/src/view/screen/sign_in_screen.dart';
import 'package:photo_view/photo_view.dart';
import 'package:photo_view/photo_view_gallery.dart';
import 'package:share_plus/share_plus.dart';

class ProductDetailScreen extends StatefulWidget {
  final dynamic product;

  const ProductDetailScreen({super.key, required this.product});

  @override
  State<ProductDetailScreen> createState() => _ProductDetailScreenState();
}

class _ProductDetailScreenState extends State<ProductDetailScreen> {
  bool _isAddingToCart = false;
  final WishlistService _wishlistService = WishlistService();
  bool _isWishlisted = false;
  bool _isAddingToWishlist = false;
  bool _isRemovingFromWishlist = false;
  int _quantity = 1;
  int _selectedImageIndex = 0;
  final PageController _pageController = PageController();
  int _selectedRating = 0;
  final ScrollController _scrollController = ScrollController();
  final GlobalKey _reviewsKey = GlobalKey();
  bool _isScrolled = false;
  bool _isLoading = true;
  final bool _isAttributeLoading = false;
  bool _isBuyingNow = false;
  bool _isSubmittingReview = false;
  final TextEditingController _reviewCommentController =
      TextEditingController();
  final TextEditingController _quantityController = TextEditingController();
  bool _isEditingQuantity = false;
  final FocusNode _quantityFocusNode = FocusNode();
  Map<String, dynamic> _productDetail = {};
  List<dynamic> _attributeSets = [];
  final Map<String, Map<String, dynamic>> _selectedAttributes = {};
  List<String> _productImages = [];
  Map<String, String> _attributeErrors = {};
  List<Map<String, dynamic>> _relatedProducts = [];
  String _error = '';
  int _cartCount = 0;
  List<int> _unavailableAttributeIds = [];
  StreamSubscription<String>? _currencyChangeSubscription;
  StreamSubscription<String>? _languageChangeSubscription;
  bool _isValidatingAttributes = false;
  final ProductService _productService = ProductService();
  List<Review> _reviews = [];
  bool _hasReviewed = false;
  bool _isLoadingReviews = true;
  String? _reviewError;
  final CartService _cartService = CartService();
  final CompareService _compareService = CompareService();
  bool _isAddingToCompare = false;
  bool _isLoggedIn = false;
  final List<File> _selectedImages = [];
  final ImagePicker _imagePicker = ImagePicker();

  get brand => _productDetail['brand'] as Map<String, dynamic>?;
  final relatedProducts = <Map<String, dynamic>>[]; // مؤقت فاضي
  int? _productId;
  StreamSubscription<Set<int>>? _wishlistSub;

  @override
  void initState() {
    super.initState();

    _productId = _extractProductIdFromWidget(); // بدري
    _scrollController.addListener(_onScroll);
    _quantityController.text = _quantity.toString();
    _quantityFocusNode.addListener(_onQuantityFocusChanged);

    () async {
      // مهم: مرة واحدة في بداية عمر التطبيق (ممكن مكان تاني برضو)
      await WishlistService.checkAndClearWishlistOnApiChange();
      await WishlistService.bootstrap();

      if (mounted && _productId != null) {
        setState(() {
          _isWishlisted = WishlistService.isWishlisted(_productId!);
        });
      }

      // اسمع أي تغيّر في المفضلة وحدّث الأيقونة
      _wishlistSub = WishlistService.changes.listen((ids) {
        if (!mounted || _productId == null) return;
        final now = ids.contains(_productId);
        if (now != _isWishlisted) {
          setState(() => _isWishlisted = now);
        }
      });
    }();

    _loadProductDetail(); // ده ممكن يكمل ويضبط باقي البيانات ويأكد الـ id
    _loadCartCount();
    _checkLoginStatus();
    _setupCurrencyChangeListener();
    _setupLanguageChangeListener();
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

  void _showLoginSnack() {
    _showSnack('product.login_to_add_to_cart'.tr());
  }

  int? _extractProductIdFromWidget() {
    final p = widget.product;
    if (p is Map<String, dynamic>) {
      final v = p['id'] ?? p['productsId'] ?? p['productId'] ?? p['slug'];
      if (v == null) return null;
      if (v is int) return v;
      return int.tryParse(v.toString()); // slug رقمي
    }
    return null;
  }

  String _websiteDate(String iso) {
    if (iso.isEmpty) return '';
    try {
      final dt = DateTime.parse(iso);
      return DateFormat('dd/MM/yyyy').format(dt.toLocal());
    } catch (_) {
      // fallback if server sends non-ISO
      final onlyDate = iso.split('T').first; // 2025-09-06
      final parts = onlyDate.split('-'); // [2025,09,06]
      return (parts.length == 3) ? '${parts[2]}/${parts[1]}/${parts[0]}' : iso;
    }
  }

  int _topRatedParam() {
    // detail may contain 'categories' or 'categores'
    final cats = (_productDetail['categories'] ?? _productDetail['categores']);
    if (cats is List && cats.isNotEmpty) {
      final first = cats.first;
      final dynamic cid = (first is Map) ? first['id'] : null;
      if (cid is int) return cid;
      if (cid is String) return int.tryParse(cid) ?? 21;
    }
    return 0; // fallback that works with your backend; use 0 if you prefer
  }

  int? _currentProductId() {
    // 1) من التفاصيل بعد التحميل
    final v1 = _productDetail['id'];
    if (v1 is int) return v1;
    if (v1 != null) return int.tryParse(v1.toString());

    // 2) من الـ widget.product (أحيانًا عندك keys مختلفة)
    final map =
        (widget.product is Map<String, dynamic>)
            ? widget.product as Map<String, dynamic>
            : const {};
    final dynamic v2 = map['id'] ?? map['productsId'] ?? map['productId'];
    if (v2 is int) return v2;
    if (v2 != null) {
      final parsed = int.tryParse(v2.toString());
      if (parsed != null) return parsed;
    }

    final String? slug = map['slug']?.toString();
    if (slug != null) {
      final parsed = int.tryParse(slug);
      if (parsed != null) return parsed;
    }

    return null;
  }

  dynamic _getProductValue(String key, [dynamic defaultValue]) {
    if (widget.product is Map<String, dynamic>) {
      return (widget.product as Map<String, dynamic>)[key] ?? defaultValue;
    }
    // If you have a Product model class, you can access properties directly
    // return widget.product.id or similar
    return defaultValue;
  }

  Future<void> _addToCart() async {
    if (_isAddingToCart) return;
    setState(() => _isAddingToCart = true);

    try {
      final token = await TokenService.getToken();
      if (token == null) {
        _showLoginSnack();
        // اختياري: توجيه سريع لصفحة اللوجين
        // Navigator.push(context, MaterialPageRoute(builder: (_) => const SignInScreen()));
        return;
      }

      // نفّذي نداء الإضافة (كمثال)
      await CartService().addToCart(
        productId: _productDetail['id'] as int,
        quantity: 1,
      );

      _showSnack('product.added_to_cart'.tr(), bg: AppColors.success);
    } on AuthRequiredException {
      _showLoginSnack();
      // اختياري: فتح صفحة اللوجين
      // Navigator.push(context, MaterialPageRoute(builder: (_) => const SignInScreen()));
    } catch (_) {
      _showSnack('cart.failed_to_add'.tr()); // رسالة عامة من الترجمة
    } finally {
      if (mounted) setState(() => _isAddingToCart = false);
    }
  }

  // In your ProductDetailScreen, fix the addToCart method:
  // Future<void> _addToCart() async {
  //   try {
  //     setState(() => _isAddingToCart = true);
  //
  //     final pid = _currentProductId();
  //     if (pid == null) {
  //       throw Exception('Product ID is null (details not loaded or missing)');
  //     }
  //
  //     int productIdToAdd;
  //
  //     // If there are attributes, resolve a variation first
  //     final needsVariation = _attributeSets.isNotEmpty;
  //     if (needsVariation) {
  //       if (!_validateAttributes()) {
  //         throw Exception('Please select all required attributes');
  //       }
  //
  //       final attributes =
  //           _selectedAttributes.values
  //               .map((attr) => attr['id'] as int)
  //               .toList();
  //
  //       final variation = await _productService.getProductVariation(
  //         pid,
  //         attributes,
  //       );
  //       if (variation == null || variation['id'] == null) {
  //         throw Exception('product.invalid_combination'.tr());
  //       }
  //
  //       productIdToAdd = (variation['id'] as num).toInt();
  //     } else {
  //       productIdToAdd = pid;
  //     }
  //
  //     await CartService().addToCart(
  //       productId: productIdToAdd,
  //       quantity: _quantity, // use the single source of truth
  //     );
  //
  //     await _loadCartCount(); // refresh the badge
  //
  //     if (mounted) {
  //       ScaffoldMessenger.of(context).showSnackBar(
  //         const SnackBar(
  //           content: Text('Product added to cart successfully!'),
  //           backgroundColor: AppColors.success,
  //         ),
  //       );
  //     }
  //   } catch (e) {
  //     if (mounted) {
  //       ScaffoldMessenger.of(context).showSnackBar(
  //         SnackBar(
  //           content: Text('Failed to add product to cart: $e'),
  //           backgroundColor: AppColors.error,
  //         ),
  //       );
  //     }
  //   } finally {
  //     if (mounted) setState(() => _isAddingToCart = false);
  //   }
  // }

  // Fix the quantity controls:
  Widget _buildQuantityControls() {
    return Row(
      children: [
        Text('product.quantity'.tr()),
        const SizedBox(width: 10),
        IconButton(
          icon: const Icon(Icons.remove),
          onPressed: () {
            if (_quantity > 1) {
              setState(() {
                _quantity--;
              });
            }
          },
        ),
        Text(_quantity.toString()),
        IconButton(
          icon: const Icon(Icons.add),
          onPressed: () {
            setState(() {
              _quantity++;
            });
          },
        ),
      ],
    );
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
      // مفيش setState يدوي لتغيير _isWishlisted هنا؛
      // الـ Stream من الـ service هتحدّثها تلقائي.
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _isWishlisted
                  ? 'product.failed_to_remove_from_wishlist'.tr()
                  : 'product.failed_to_add_to_wishlist'.tr(),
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

  Future<void> _loadWishlist() async {
    try {
      final response = await _wishlistService.getWishlist();
      final items = response['items'] as List<dynamic>? ?? [];

      if (mounted) {
        setState(() {
          _isWishlisted = items.any((item) {
            try {
              final productData =
                  item['productsId'] is Map ? item['productsId'] : item;
              final dynamic itemProductId = productData['id'];
              final currentProductId = _productDetail['id'];

              // Handle different ID types
              if (itemProductId is int && currentProductId is int) {
                return itemProductId == currentProductId;
              } else if (itemProductId is String &&
                  currentProductId is String) {
                return itemProductId == currentProductId;
              } else if (itemProductId is int && currentProductId is String) {
                return itemProductId.toString() == currentProductId;
              } else if (itemProductId is String && currentProductId is int) {
                return itemProductId == currentProductId.toString();
              }
              return false;
            } catch (e) {
              if (kDebugMode) {
                print('Error checking wishlist item: $e');
              }
              return false;
            }
          });
        });
      }
    } catch (e) {
      if (kDebugMode) {
        print('Error loading wishlist: $e');
      }
      if (mounted) {
        setState(() => _isWishlisted = false);
      }
    }
  }

  Future<void> _checkLoginStatus() async {
    final token = await TokenService.getToken();
    if (mounted) {
      setState(() {
        _isLoggedIn = token != null;
      });
    }
  }

  Future<void> _loadCartCount() async {
    final count = await CartService.getCartCount();
    if (mounted) {
      setState(() {
        _cartCount = count;
      });
    }
  }

  void _setupCurrencyChangeListener() {
    // Listen to currency changes to refresh product data with new currency formatting
    _currencyChangeSubscription = CurrencyChangeService.currencyChangeStream
        .listen((newCurrency) {
          if (mounted) {
            // Reload product data to get updated prices in new currency
            _loadProductDetail();
          }
        });
  }

  void _setupLanguageChangeListener() {
    // Listen to language changes to refresh product data with new language
    _languageChangeSubscription = LanguageChangeService.languageChangeStream
        .listen((newLanguage) {
          if (mounted) {
            // Reload product data to get updated text in new language
            _loadProductDetail();
          }
        });
  }

  Future<void> _loadProductDetail() async {
    setState(() => _isLoading = true);

    try {
      // 1) حدّد المعرف المبدئي من الـ widget (slug أو id)
      final String? productSlug =
          (widget.product is Map<String, dynamic>)
              ? (widget.product as Map<String, dynamic>)['slug']?.toString()
              : null;
      final String? productIdStr =
          (widget.product is Map<String, dynamic>)
              ? (widget.product as Map<String, dynamic>)['id']?.toString()
              : null;

      // 2) هات تفاصيل المنتج (slug أولاً ثم id)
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

      // 3) نفكّ البيانات ونجهّز الصور
      final mappedData = Map<String, dynamic>.from(productDetail['data'] ?? {});
      final imgWithSizes = mappedData['image_with_sizes'];
      final List<String> images =
          (imgWithSizes is Map && imgWithSizes['origin'] is List)
              ? List<String>.from(imgWithSizes['origin'] as List)
              : <String>[];

      // 4) استخرج الـ id النهائي من التفاصيل
      int? idFromDetail;
      final v = mappedData['id'];
      if (v is int) {
        idFromDetail = v;
      } else if (v != null) {
        idFromDetail = int.tryParse(v.toString());
      }

      // خزّن الـ productId النهائي (لو ماكانش متحدد قبل كده)
      _productId = _productId ?? idFromDetail ?? _currentProductId();

      // 5) احسب متوسط التقييم وعدد المراجعات (اختياري/لا يؤثر لو فشل)
      double reviewsAvg = 0.0;
      int reviewsCount = 0;
      if (_productId != null) {
        try {
          final reviewsData = await _productService
              .getProductReviewsByProductId(_productId!);
          final reviewsList = reviewsData['reviews'] as List<dynamic>? ?? [];
          reviewsCount = reviewsList.length;

          if (reviewsList.isNotEmpty) {
            final total = reviewsList.fold<double>(0, (sum, r) {
              if (r is Map<String, dynamic>) {
                final rating = r['rating'] ?? r['star'] ?? 0;
                return sum +
                    (rating is int
                        ? rating.toDouble()
                        : (rating as num).toDouble());
              }
              return sum;
            });
            reviewsAvg = total / reviewsCount;
          }
        } catch (e) {
          debugPrint('Reviews load failed (ignored): $e');
        }
      }

      // 6) دمج بيانات التقييم مع التفاصيل
      final updatedProductDetail = {
        ...mappedData,
        'reviews_avg': reviewsAvg,
        'reviews_count': reviewsCount,
      };

      // 7) جيب Top Rated بناءً على أول تصنيف (لو متاح)
      int topRatedParam = 0;
      final cats =
          (updatedProductDetail['categories'] ??
              updatedProductDetail['categores']);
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

      // 8) حدّث الحالة + حالة القلب من الكاش الموحد
      if (!mounted) return;
      setState(() {
        _productDetail = updatedProductDetail;
        _attributeSets = List.from(productDetail['attribute_sets'] ?? const []);
        _productImages = images;
        _relatedProducts = topRated;
        _isLoading = false;

        if (_productId != null) {
          _isWishlisted = WishlistService.isWishlisted(_productId!);
        }
      });

      // 9) حمّل المراجعات لقسم الريفيوهات (منفصل عن التقييم)
      await _loadReviews();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  // In your product detail screen, force refresh both cart and reviews
  Future<void> _loadReviews() async {
    setState(() {
      _isLoadingReviews = true;
      _reviewError = null;
    });

    try {
      int? pid = _currentProductId();
      if (pid == null) {
        setState(() {
          _isLoadingReviews = false;
        });
        return;
      }

      // Force refresh cart first to get latest user info
      await _loadCartCount();

      // Then load reviews
      final resp = await _productService.getProductReviewsByProductId(pid);
      final List reviewList =
          (resp['reviews'] is List) ? resp['reviews'] : const [];

      if (mounted) {
        setState(() {
          _reviews =
              reviewList
                  .whereType<Map<String, dynamic>>()
                  .map((m) => Review.fromJson(m))
                  .toList();
          _hasReviewed = resp['has_reviewed'] == true;
          _isLoadingReviews = false;
        });

        // Debug: Check if we got user names
        for (final review in _reviews) {
          debugPrint('Review ${review.userName}: ${review.comment}');
        }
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

  void _onScroll() {
    if (_scrollController.offset > 0 && !_isScrolled) {
      setState(() => _isScrolled = true);
    } else if (_scrollController.offset <= 0 && _isScrolled) {
      setState(() => _isScrolled = false);
    }
  }

  void _onQuantityFocusChanged() {
    setState(() {
      _isEditingQuantity = _quantityFocusNode.hasFocus;
    });

    if (!_quantityFocusNode.hasFocus) {
      _validateAndUpdateQuantity();
    }
  }

  void _updateQuantity(int newQuantity) {
    final int maxQuantity = _productDetail['quantity'] as int? ?? 0;

    if (maxQuantity == 0) {
      return;
    }

    // Ensure quantity is within valid range
    newQuantity = newQuantity.clamp(1, maxQuantity);

    setState(() {
      _quantity = newQuantity;
      _quantityController.text = _quantity.toString();
    });
  }

  void _onQuantityTextChanged(String value) {
    // Only allow numbers, remove any non-digit characters
    final String cleanValue = value.replaceAll(RegExp(r'[^0-9]'), '');

    if (cleanValue.isEmpty) {
      // If empty, set to minimum value of 1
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
      // Ensure minimum value is 1
      final int validQuantity = newQuantity < 1 ? 1 : newQuantity;

      setState(() {
        _quantity = validQuantity;
        // Update controller only if the clean value is different from input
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
    final int maxQuantity = _productDetail['quantity'] as int? ?? 0;
    if (maxQuantity == 0) return;

    // Ensure quantity is at least 1 and not more than available stock
    int validQuantity = _quantity;

    // Handle empty or invalid input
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

    // Show message if quantity was adjusted
    if (wasAdjusted) {
      String message;
      if (validQuantity == 1) {
        message = 'product.quantity_minimum_message'.tr();
      } else {
        message = 'product.quantity_adjusted_to_stock'.tr(
          namedArgs: {'quantity': validQuantity.toString()},
        );
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message), backgroundColor: AppColors.warning),
      );
    }
  }

  void _onQuantityTap() {
    setState(() {
      _isEditingQuantity = true;
    });
    _quantityFocusNode.requestFocus();
    // Select all text when tapping
    _quantityController.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _quantityController.text.length,
    );
  }

  @override
  void dispose() {
    _pageController.dispose();
    _scrollController.dispose();
    _reviewCommentController.dispose();
    _quantityController.dispose();
    _quantityFocusNode.dispose();
    _currencyChangeSubscription?.cancel();
    _languageChangeSubscription?.cancel();
    super.dispose();
  }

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
    setState(() {
      _attributeErrors = newErrors;
    });
    return newErrors.isEmpty;
  }

  void _handleAttributeSelection(
    String setId,
    Map<String, dynamic> attribute,
  ) async {
    setState(() {
      _isValidatingAttributes = true;
    });

    try {
      // Update selected attributes
      if (_selectedAttributes[setId]?['id'] == attribute['id']) {
        _selectedAttributes.remove(setId);
      } else {
        _selectedAttributes[setId] = attribute;
      }
      _attributeErrors.remove(setId);

      // Removed the restoration logic - we'll keep the current prices

      // If we have all required attributes selected, check if the combination is valid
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
          setState(() {
            _attributeErrors[setId] = 'product.invalid_combination'.tr();
          });
        } else {
          // Update product details with variation data
          // Create a new map to avoid any reference issues
          final updatedProductDetail = Map<String, dynamic>.from(
            _productDetail,
          );

          // Update price information from variation
          // The API returns sale_price as the current price and original_price as the regular price
          if (variation['sale_price'] != null) {
            updatedProductDetail['price'] =
                (variation['sale_price'] is int)
                    ? (variation['sale_price'] as int).toDouble()
                    : variation['sale_price'] as double;
          }

          if (variation['formatted_sale_price'] != null) {
            updatedProductDetail['price_formatted'] =
                variation['formatted_sale_price'];
          }

          // Update original price from variation
          if (variation['original_price'] != null) {
            updatedProductDetail['original_price'] =
                (variation['original_price'] is int)
                    ? (variation['original_price'] as int).toDouble()
                    : variation['original_price'] as double;
          }

          if (variation['formatted_original_price'] != null) {
            updatedProductDetail['original_price_formatted'] =
                variation['formatted_original_price'];
          }

          // If there's no original price in the variation, remove it
          if (variation['original_price'] == null) {
            updatedProductDetail.remove('original_price');
            updatedProductDetail.remove('original_price_formatted');
          }

          // Calculate discount percentage
          if (updatedProductDetail['original_price'] != null &&
              updatedProductDetail['price'] != null) {
            final originalPrice =
                updatedProductDetail['original_price'] as double;
            final currentPrice = updatedProductDetail['price'] as double;
            // Only calculate discount if prices are different (more than 0.01 difference)
            if (originalPrice > currentPrice &&
                (originalPrice - currentPrice).abs() > 0.01) {
              updatedProductDetail['sale_percent'] =
                  ((originalPrice - currentPrice) / originalPrice * 100)
                      .round();
            } else {
              updatedProductDetail['sale_percent'] = null;
            }
          } else {
            updatedProductDetail['sale_percent'] = null;
          }

          // Update product images if variation has different images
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

          // Apply all updates in setState
          setState(() {
            _productDetail = updatedProductDetail;
            _productImages = updatedImages;
          });

          if (variation['unavailable_attribute_ids'] != null) {
            final newUnavailableIds = List<int>.from(
              variation['unavailable_attribute_ids'],
            );

            setState(() {
              _unavailableAttributeIds = newUnavailableIds;
            });

            // Check if any selected attributes are now unavailable
            for (final setId in _selectedAttributes.keys) {
              final selectedAttribute = _selectedAttributes[setId];
              if (selectedAttribute != null &&
                  _isAttributeUnavailable(selectedAttribute['id'] as int)) {
                // Find the first available attribute in this set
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
      if (mounted) {
        setState(() {
          _isValidatingAttributes = false;
        });
      }
    }
  }

  bool _isAttributeUnavailable(int attributeId) {
    return _unavailableAttributeIds.contains(attributeId);
  }

  String _getFormattedPrice() {
    if (_productDetail['price_formatted'] != null &&
        _productDetail['price_formatted'].toString().isNotEmpty) {
      return _productDetail['price_formatted'];
    }
    // Fallback: format the price manually if price_formatted is missing
    if (_productDetail['price'] != null) {
      final price = _productDetail['price'] as double;
      return '\$${price.toStringAsFixed(2)}'; // Default USD formatting
    }
    return '';
  }

  String _getFormattedOriginalPrice() {
    if (_productDetail['original_price_formatted'] != null &&
        _productDetail['original_price_formatted'].toString().isNotEmpty) {
      return _productDetail['original_price_formatted'];
    }
    // Fallback: format the price manually if original_price_formatted is missing
    if (_productDetail['original_price'] != null) {
      final price = _productDetail['original_price'] as double;
      return '\$${price.toStringAsFixed(2)}'; // Default USD formatting
    }
    return '';
  }

  bool _hasDiscount() {
    if (_productDetail['original_price'] == null ||
        _productDetail['price'] == null) {
      return false;
    }

    final currentPrice = _productDetail['price'] as double;
    final originalPrice = _productDetail['original_price'] as double;

    // Consider prices different if they differ by more than 0.01
    return (originalPrice - currentPrice).abs() > 0.01 &&
        originalPrice > currentPrice;
  }

  Future<void> _buyNow() async {
    if (!_validateAttributes()) {
      return;
    }

    setState(() {
      _isBuyingNow = true;
    });

    try {
      // Get product variation ID
      final productId = _productDetail['id'].toString();
      final attributes =
          _selectedAttributes.values.map((attr) => attr['id'] as int).toList();
      final variation = await _productService.getProductVariation(
        int.parse(productId),
        attributes,
      );

      if (variation == null) {
        throw Exception('product.invalid_combination'.tr());
      }

      // Create a cart item directly for checkout without adding to cart count
      final result = await _cartService.addToCart(
        productId: variation['id'],
        quantity: _quantity,
        // skipCartCount: true, // Skip adding to cart count for Buy Now
      );

      if (result['id'] != null) {
        if (mounted) {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (context) => CheckoutScreen(cartId: '')),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'product.failed_to_process'.tr(),
              style: kAppTextStyle(),
            ),
            backgroundColor: AppColors.error,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isBuyingNow = false;
        });
      }
    }
  }

  Future<void> _pickImages() async {
    try {
      final List<XFile> images = await _imagePicker.pickMultiImage(
        maxWidth: 1920,
        maxHeight: 1920,
        imageQuality: 85,
      );

      if (images.isNotEmpty) {
        // Limit to 6 images maximum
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
    } catch (e) {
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
    setState(() {
      _selectedImages.removeAt(index);
    });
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
      debugPrint('Submit result: $result');
      if (result['normalized'] != null) {
        debugPrint('Normalized review: ${result['normalized']}');
      }
      // Handle the response - check for normalized data first
      if (result['normalized'] != null) {
        // Use the normalized review from the service
        setState(() {
          _reviews.insert(
            0,
            Review.fromJson(Map<String, dynamic>.from(result['normalized'])),
          );
          _hasReviewed = true;
        });
      } else if (result['raw'] != null) {
        // Fallback: create review from raw response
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
        // Final fallback: reload reviews from server
        await _loadReviews();
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('product.review_submitted_successfully'.tr()),
            backgroundColor: AppColors.success,
          ),
        );
      }

      // Reset form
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

  Future<void> _addToCompare() async {
    if (_productDetail.isEmpty) return;

    setState(() {
      _isAddingToCompare = true;
    });

    try {
      await _compareService.createCompare(_productDetail['id'].toString());
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('product.added_to_compare'.tr()),
            backgroundColor: AppColors.success,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('product.failed_to_add_to_compare'.tr()),
            backgroundColor: AppColors.error,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isAddingToCompare = false;
        });
      }
    }
  }

  Widget _buildBottomAddToCartBar() {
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
                    _isAddingToCart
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
                    _isAddingToCart ||
                            _isBuyingNow ||
                            _productDetail['is_out_of_stock'] == true
                        ? null
                        : _addToCart,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.transparent,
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
            const SizedBox(width: 12),
            Expanded(
              child: ElevatedButton(
                onPressed:
                    _isAddingToCart ||
                            _isBuyingNow ||
                            _productDetail['is_out_of_stock'] == true
                        ? null
                        : _buyNow,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  elevation: 0,
                  disabledBackgroundColor: AppColors.getSecondaryTextColor(
                    context,
                  ),
                  disabledForegroundColor: AppColors.getSecondaryTextColor(
                    context,
                  ),
                ),
                child:
                    _isBuyingNow
                        ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor: AlwaysStoppedAnimation<Color>(
                              Colors.black,
                            ),
                          ),
                        )
                        : Text(
                          'product.buy_now'.tr(),
                          style: kAppTextStyle(
                            color: Colors.black,
                            fontWeight: FontWeight.w600,
                            fontSize: 16,
                          ),
                        ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLoadingState() {
    return Stack(
      children: [
        SingleChildScrollView(
          physics: const NeverScrollableScrollPhysics(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildImagesSkeleton(),
              _buildProductInfoSkeleton(),
              const SizedBox(height: 100), // Space for bottom bar
            ],
          ),
        ),
        _buildBottomBarSkeleton(),
      ],
    );
  }

  Widget _buildImagesSkeleton() {
    return AspectRatio(
      aspectRatio: 1,
      child: Stack(
        children: [
          Container(
            width: double.infinity,
            height: double.infinity,
            color: AppColors.getSkeletonColor(context),
          ),
        ],
      ),
    );
  }

  Widget _buildProductInfoSkeleton() {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Product title skeleton
          Container(
            width: double.infinity,
            height: 24,
            decoration: BoxDecoration(
              color: AppColors.getSkeletonColor(context),
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          const SizedBox(height: 16),

          // Brand info and action buttons row
          Row(
            children: [
              // Brand info and rating section
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Brand skeleton
                    Row(
                      children: [
                        Container(
                          width: 40,
                          height: 16,
                          decoration: BoxDecoration(
                            color: AppColors.getSkeletonColor(context),
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        const SizedBox(width: 5),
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
                    // Rating skeleton
                    Row(
                      children: [
                        Row(
                          children: List.generate(
                            5,
                            (index) => Container(
                              width: 18,
                              height: 18,
                              margin: const EdgeInsets.only(right: 2),
                              decoration: BoxDecoration(
                                color: AppColors.getSkeletonColor(context),
                                borderRadius: BorderRadius.circular(9),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          width: 30,
                          height: 16,
                          decoration: BoxDecoration(
                            color: AppColors.getSkeletonColor(context),
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              // Action buttons skeleton
              SizedBox(
                width: 160,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    // Compare button
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: AppColors.getBorderColor(context),
                        ),
                        color: AppColors.getSkeletonColor(context),
                      ),
                    ),
                    const SizedBox(width: 8),
                    // Wishlist button
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: AppColors.getBorderColor(context),
                        ),
                        color: AppColors.getSkeletonColor(context),
                      ),
                    ),
                    const SizedBox(width: 8),
                    // Share button
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: AppColors.getBorderColor(context),
                        ),
                        color: AppColors.getSkeletonColor(context),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Divider
          Container(
            width: double.infinity,
            height: 1,
            color: AppColors.getBorderColor(context),
          ),
          const SizedBox(height: 16),

          // Categories and SKU info rows
          _buildCategoriesSkeletonRow(),
          const SizedBox(height: 8),
          _buildInfoRowSkeleton('SKU', 120),
          const SizedBox(height: 10),

          // Divider
          Container(
            width: double.infinity,
            height: 1,
            color: AppColors.getBorderColor(context),
          ),
          const SizedBox(height: 10),

          // Price skeleton
          Row(
            children: [
              Container(
                width: 100,
                height: 16,
                decoration: BoxDecoration(
                  color: AppColors.getSkeletonColor(context),
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              const SizedBox(width: 12),
              Container(
                width: 80,
                height: 16,
                decoration: BoxDecoration(
                  color: AppColors.getSkeletonColor(context),
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              const SizedBox(width: 12),
              Container(
                width: 60,
                height: 24,
                decoration: BoxDecoration(
                  color: AppColors.getSkeletonColor(context),
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Stock status skeleton
          Row(
            children: [
              Container(
                width: 50,
                height: 16,
                decoration: BoxDecoration(
                  color: AppColors.getSkeletonColor(context),
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              const SizedBox(width: 8),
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

          // Short description skeleton
          const SizedBox(height: 16),
          Column(
            children: List.generate(
              3,
              (index) => Container(
                width: index == 2 ? 200 : double.infinity,
                height: 14,
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  color: AppColors.getSkeletonColor(context),
                  borderRadius: BorderRadius.circular(7),
                ),
              ),
            ),
          ),

          const SizedBox(height: 10),
          // Divider
          Container(
            width: double.infinity,
            height: 1,
            color: AppColors.getBorderColor(context),
          ),
          const SizedBox(height: 10),

          // Attributes skeleton
          _buildAttributesSkeleton(),

          // Quantity and Add to Cart skeleton
          _buildQuantityAndCartSkeleton(),

          const SizedBox(height: 10),
          // Divider
          Container(
            width: double.infinity,
            height: 1,
            color: AppColors.getBorderColor(context),
          ),
          const SizedBox(height: 16),

          // Store info skeleton
          _buildStoreInfoSkeleton(),

          const SizedBox(height: 16),
          // Divider
          Container(
            width: double.infinity,
            height: 1,
            color: AppColors.getBorderColor(context),
          ),
          const SizedBox(height: 16),

          // Description section skeleton
          _buildDescriptionSkeleton(),

          const SizedBox(height: 10),

          // Reviews section skeleton
          _buildReviewsSkeleton(),
        ],
      ),
    );
  }

  Widget _buildInfoRowSkeleton(String label, double valueWidth) {
    return Row(
      children: [
        Container(
          width: 80,
          height: 16,
          decoration: BoxDecoration(
            color: AppColors.getSkeletonColor(context),
            borderRadius: BorderRadius.circular(8),
          ),
        ),
        const SizedBox(width: 12),
        Container(
          width: valueWidth,
          height: 16,
          decoration: BoxDecoration(
            color: AppColors.getSkeletonColor(context),
            borderRadius: BorderRadius.circular(8),
          ),
        ),
      ],
    );
  }

  Widget _buildCategoriesSkeletonRow() {
    return Row(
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
        const SizedBox(width: 12),
        Expanded(
          child: Wrap(
            spacing: 8,
            children: List.generate(
              3,
              (index) => Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width:
                        [
                          60.0,
                          80.0,
                          70.0,
                        ][index], // Different widths for variety
                    height: 14,
                    decoration: BoxDecoration(
                      color: AppColors.getSkeletonColor(context),
                      borderRadius: BorderRadius.circular(7),
                    ),
                  ),
                  if (index < 2) // Add comma for all but last item
                    Container(
                      width: 8,
                      height: 14,
                      margin: const EdgeInsets.only(left: 2),
                      decoration: BoxDecoration(
                        color: AppColors.getSkeletonColor(context),
                        borderRadius: BorderRadius.circular(7),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAttributesSkeleton() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // First attribute set
        Container(
          margin: const EdgeInsets.only(bottom: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Attribute title
              Container(
                width: 80,
                height: 16,
                decoration: BoxDecoration(
                  color: AppColors.getSkeletonColor(context),
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              const SizedBox(height: 8),
              // Attribute options
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: List.generate(
                  4,
                  (index) => Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.getSurfaceColor(context),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: AppColors.getBorderColor(context),
                      ),
                    ),
                    child: Container(
                      width: [50.0, 60.0, 45.0, 55.0][index],
                      height: 14,
                      decoration: BoxDecoration(
                        color: AppColors.getSkeletonColor(context),
                        borderRadius: BorderRadius.circular(7),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        // Second attribute set
        Container(
          margin: const EdgeInsets.only(bottom: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Attribute title
              Container(
                width: 60,
                height: 16,
                decoration: BoxDecoration(
                  color: AppColors.getSkeletonColor(context),
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              const SizedBox(height: 8),
              // Visual attribute options (circles)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: List.generate(
                  5,
                  (index) => Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: AppColors.getSkeletonColor(context),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: AppColors.getBorderColor(context),
                      ),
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

  Widget _buildQuantityAndCartSkeleton() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Quantity label
        Container(
          width: 60,
          height: 16,
          decoration: BoxDecoration(
            color: AppColors.getSkeletonColor(context),
            borderRadius: BorderRadius.circular(8),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            // Quantity controls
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
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: AppColors.getSkeletonColor(context),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Container(
                    width: 20,
                    height: 16,
                    decoration: BoxDecoration(
                      color: AppColors.getSkeletonColor(context),
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: AppColors.getSkeletonColor(context),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 16),
            // Add to Cart button
            Expanded(
              child: Container(
                height: 52,
                decoration: BoxDecoration(
                  color: AppColors.getSkeletonColor(context),
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildStoreInfoSkeleton() {
    return Row(
      children: [
        // Store avatar
        Container(
          width: 50,
          height: 50,
          decoration: BoxDecoration(
            color: AppColors.getSkeletonColor(context),
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Store name
              Container(
                width: 120,
                height: 16,
                decoration: BoxDecoration(
                  color: AppColors.getSkeletonColor(context),
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              const SizedBox(height: 4),
              // Store info
              Container(
                width: 80,
                height: 14,
                decoration: BoxDecoration(
                  color: AppColors.getSkeletonColor(context),
                  borderRadius: BorderRadius.circular(7),
                ),
              ),
            ],
          ),
        ),
        // Visit store button
        Container(
          width: 80,
          height: 32,
          decoration: BoxDecoration(
            color: AppColors.getSkeletonColor(context),
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ],
    );
  }

  Widget _buildDescriptionSkeleton() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Description title
        Container(
          width: 100,
          height: 18,
          decoration: BoxDecoration(
            color: AppColors.getSkeletonColor(context),
            borderRadius: BorderRadius.circular(9),
          ),
        ),
        const SizedBox(height: 16),
        // Description content
        Column(
          children: List.generate(
            6,
            (index) => Container(
              width: index == 5 ? 150 : double.infinity,
              height: 14,
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(
                color: AppColors.getSkeletonColor(context),
                borderRadius: BorderRadius.circular(7),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildReviewsSkeleton() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Reviews title
        Container(
          width: 120,
          height: 18,
          decoration: BoxDecoration(
            color: AppColors.getSkeletonColor(context),
            borderRadius: BorderRadius.circular(9),
          ),
        ),
        const SizedBox(height: 10),
        // Divider
        Container(
          width: double.infinity,
          height: 1,
          color: AppColors.getBorderColor(context),
        ),
        const SizedBox(height: 10),
        // Rating summary
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Large rating number
            Container(
              width: 60,
              height: 48,
              decoration: BoxDecoration(
                color: AppColors.getSkeletonColor(context),
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Stars
                  Row(
                    children: List.generate(
                      5,
                      (index) => Container(
                        width: 16,
                        height: 16,
                        margin: const EdgeInsets.only(right: 2),
                        decoration: BoxDecoration(
                          color: AppColors.getSkeletonColor(context),
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  // Review count
                  Container(
                    width: 100,
                    height: 14,
                    decoration: BoxDecoration(
                      color: AppColors.getSkeletonColor(context),
                      borderRadius: BorderRadius.circular(7),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildBottomBarSkeleton() {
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
              color: Colors.grey.withValues(alpha: 0.1),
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

  Widget _buildVisualAttributeOption(
    Map<String, dynamic> attribute,
    bool isSelected,
    bool isUnavailable,
    bool hasError,
    String setId,
  ) {
    final colorString = attribute['color'] as String?;
    Color attributeColor = Colors.grey;

    if (colorString != null && colorString.isNotEmpty) {
      try {
        attributeColor = _parseColor(colorString);
      } catch (e) {
        attributeColor = Colors.grey;
      }
    }

    return Tooltip(
      message: attribute['title'] as String,
      child: GestureDetector(
        onTap:
            isUnavailable
                ? null
                : () => _handleAttributeSelection(setId, {
                  'id': attribute['id'],
                  'title': attribute['title'],
                  'color': attribute['color'],
                  'slug': attribute['slug'],
                }),
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: attributeColor.withValues(alpha: isUnavailable ? 0.3 : 1.0),
            shape: BoxShape.circle,
            border: Border.all(
              color:
                  isSelected
                      ? AppColors.getPrimaryTextColor(context)
                      : isUnavailable
                      ? AppColors.getSecondaryTextColor(context)
                      : hasError
                      ? Colors.red
                      : AppColors.getBorderColor(context),
              width: isSelected ? 2 : 1,
            ),
          ),
          child:
              isSelected
                  ? const Icon(Icons.check, color: Colors.white, size: 16)
                  : isUnavailable
                  ? Icon(
                    Icons.close,
                    color: AppColors.getSecondaryTextColor(context),
                    size: 16,
                  )
                  : null,
        ),
      ),
    );
  }

  /// Parse color from string - supports both hex (#RRGGBB or #RGB) and RGB (rgb(r, g, b)) formats
  Color _parseColor(String colorString) {
    final trimmedColor = colorString.trim();

    // Handle hex color format (#RRGGBB or #RGB)
    if (trimmedColor.startsWith('#')) {
      return Color(int.parse('0xFF${trimmedColor.substring(1)}'));
    }

    // Handle RGB color format rgb(r, g, b)
    if (trimmedColor.toLowerCase().startsWith('rgb(') &&
        trimmedColor.endsWith(')')) {
      final rgbValues =
          trimmedColor
              .substring(4, trimmedColor.length - 1) // Remove 'rgb(' and ')'
              .split(',')
              .map((value) => int.tryParse(value.trim()) ?? 0)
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

    // Fallback to grey if parsing fails
    return Colors.grey;
  }

  Widget _buildTextAttributeOption(
    Map<String, dynamic> attribute,
    bool isSelected,
    bool isUnavailable,
    bool hasError,
    String setId,
  ) {
    return GestureDetector(
      onTap:
          isUnavailable
              ? null
              : () => _handleAttributeSelection(setId, {
                'id': attribute['id'],
                'title': attribute['title'],
                'color': attribute['color'],
                'slug': attribute['slug'],
              }),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color:
              isSelected
                  ? AppColors.getPrimaryTextColor(context)
                  : isUnavailable
                  ? AppColors.getSkeletonColor(context)
                  : AppColors.getSurfaceColor(context),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color:
                isSelected
                    ? AppColors.getPrimaryTextColor(context)
                    : isUnavailable
                    ? AppColors.getBorderColor(context)
                    : hasError
                    ? Colors.red
                    : AppColors.getBorderColor(context),
            width: 1,
          ),
        ),
        child: Text(
          attribute['title'] as String,
          style: kAppTextStyle(
            color:
                isSelected
                    ? AppColors.getSurfaceColor(context)
                    : isUnavailable
                    ? AppColors.getSecondaryTextColor(context)
                    : AppColors.getPrimaryTextColor(context),
            fontSize: 14,
            fontWeight: FontWeight.w400,
          ),
        ),
      ),
    );
  }

  void _scrollToReviews() {
    if (_reviewsKey.currentContext != null) {
      Scrollable.ensureVisible(
        _reviewsKey.currentContext!,
        duration: const Duration(milliseconds: 500),
        curve: Curves.easeInOut,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final categories =
        (_productDetail['categories'] ?? _productDetail['categores'])
            as List? ??
        const [];
    return Scaffold(
      backgroundColor: AppColors.getBackgroundColor(context),
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.black),
          onPressed: () {
            Navigator.pop(context, true);
          },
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
                MaterialPageRoute(builder: (context) => const CartScreen()),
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
          _isLoading
              ? _buildLoadingState()
              : _error.isNotEmpty
              ? Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      'product.error_loading'.tr(),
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
                      onPressed: _loadProductDetail,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 12,
                        ),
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
              )
              : Stack(
                children: [
                  SingleChildScrollView(
                    controller: _scrollController,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Product Images
                        AspectRatio(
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
                                    return Image.network(
                                      url,
                                      fit: BoxFit.contain, // يمنع الـ overflow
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
                                      // اختياري: حافظ Cache
                                      // loadingBuilder: (_, child, progress) => progress == null
                                      //     ? child
                                      //     : Center(child: CircularProgressIndicator()),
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
                                      ).withValues(alpha: .6),
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                    child: Text(
                                      '${_selectedImageIndex + 1} / ${_productImages.length}',
                                      style: kAppTextStyle(
                                        color: AppColors.getCardBackgroundColor(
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

                        Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Product title
                              Text(
                                _productDetail['name'] ?? '',
                                style: kAppTextStyle(
                                  fontSize: 24,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.getPrimaryTextColor(context),
                                ),
                              ),
                              const SizedBox(height: 16),

                              // Brand info and action buttons row
                              Row(
                                children: [
                                  // Brand info and rating section
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        if (brand != null &&
                                            (brand['name']
                                                    ?.toString()
                                                    .isNotEmpty ??
                                                false)) ...[
                                          Row(
                                            children: [
                                              Text(
                                                'product.brand'.tr(),
                                                style: kAppTextStyle(
                                                  color:
                                                      AppColors.getSecondaryTextColor(
                                                        context,
                                                      ),
                                                  fontSize: 16,
                                                ),
                                              ),
                                              const SizedBox(width: 5),
                                              GestureDetector(
                                                onTap: () {
                                                  Navigator.pushReplacement(
                                                    context,
                                                    MaterialPageRoute(
                                                      builder:
                                                          (
                                                            context,
                                                          ) => MainScreen(
                                                            initialIndex: 2,
                                                            productScreen:
                                                                ProductScreen(
                                                                  brandId:
                                                                      _productDetail['brand']['id'],
                                                                  brandName:
                                                                      _productDetail['brand']['name'],
                                                                ),
                                                          ),
                                                    ),
                                                  );
                                                },
                                                child: Text(
                                                  _productDetail['brand']['name']
                                                      .toString(),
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
                                        // Rating and reviews
                                        Row(
                                          children: [
                                            GestureDetector(
                                              onTap: _scrollToReviews,
                                              child: Row(
                                                children: List.generate(
                                                  5,
                                                  (index) => Icon(
                                                    Icons.star,
                                                    size: 18,
                                                    color:
                                                        index <
                                                                ((_productDetail['reviews_avg'] ??
                                                                            0)
                                                                        as num)
                                                                    .floor()
                                                            ? AppColors.primary
                                                            : AppColors.getBorderColor(
                                                              context,
                                                            ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            GestureDetector(
                                              onTap: _scrollToReviews,
                                              child: Text(
                                                '${_productDetail['reviews_count'] ?? 0}',
                                                style: kAppTextStyle(
                                                  fontSize: 16,
                                                  color:
                                                      AppColors.getSecondaryTextColor(
                                                        context,
                                                      ),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  // Action buttons
                                  SizedBox(
                                    width: 160, // Increased width for 3 buttons
                                    child: Row(
                                      mainAxisAlignment: MainAxisAlignment.end,
                                      children: [
                                        // Compare button
                                        // Container(
                                        //   width: 44,
                                        //   height: 44,
                                        //   decoration: BoxDecoration(
                                        //     shape: BoxShape.circle,
                                        //     border: Border.all(
                                        //       color: AppColors.getBorderColor(
                                        //         context,
                                        //       ),
                                        //       width: 1,
                                        //     ),
                                        //   ),
                                        //   child: IconButton(
                                        //     padding: EdgeInsets.zero,
                                        //     onPressed:
                                        //         _isAddingToCompare
                                        //             ? null
                                        //             : _addToCompare,
                                        //     icon:
                                        //         _isAddingToCompare
                                        //             ? const SizedBox(
                                        //               width: 18,
                                        //               height: 18,
                                        //               child: CircularProgressIndicator(
                                        //                 strokeWidth: 2,
                                        //                 valueColor:
                                        //                     AlwaysStoppedAnimation<
                                        //                       Color
                                        //                     >(Colors.black87),
                                        //               ),
                                        //             )
                                        //             : SvgPicture.asset(
                                        //               'assets/images/icons/compare.svg',
                                        //               width: 20,
                                        //               height: 20,
                                        //               colorFilter: ColorFilter.mode(
                                        //                 AppColors.getSecondaryTextColor(
                                        //                   context,
                                        //                 ),
                                        //                 BlendMode.srcIn,
                                        //               ),
                                        //             ),
                                        //   ),
                                        // ),
                                        // const SizedBox(width: 8),
                                        // Wishlist button
                                        // Wishlist button
                                        Container(
                                          width: 44,
                                          height: 44,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            border: Border.all(
                                              color: AppColors.getBorderColor(
                                                context,
                                              ),
                                              width: 1,
                                            ),
                                          ),
                                          child: IconButton(
                                            padding: EdgeInsets.zero,
                                            onPressed:
                                                _isAddingToWishlist ||
                                                        _isRemovingFromWishlist
                                                    ? null
                                                    : _toggleWishlist, // Use the new toggle method
                                            icon:
                                                _isAddingToWishlist ||
                                                        _isRemovingFromWishlist
                                                    ? const SizedBox(
                                                      width: 18,
                                                      height: 18,
                                                      child: CircularProgressIndicator(
                                                        strokeWidth: 2,
                                                        valueColor:
                                                            AlwaysStoppedAnimation<
                                                              Color
                                                            >(Colors.red),
                                                      ),
                                                    )
                                                    : Icon(
                                                      _isWishlisted
                                                          ? Icons.favorite
                                                          : Icons
                                                              .favorite_border,
                                                      color:
                                                          _isWishlisted
                                                              ? AppColors.error
                                                              : AppColors.getSecondaryTextColor(
                                                                context,
                                                              ),
                                                      size: 20,
                                                    ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        // Share button
                                        Container(
                                          width: 44,
                                          height: 44,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            border: Border.all(
                                              color: AppColors.getBorderColor(
                                                context,
                                              ),
                                              width: 1,
                                            ),
                                          ),
                                          child: IconButton(
                                            padding: EdgeInsets.zero,
                                            onPressed: () async {
                                              final String productUrl =
                                                  _productDetail['url'] ?? '';
                                              final String productName =
                                                  _productDetail['name'] ?? '';
                                              final String shareText =
                                                  '$productName\n$productUrl';

                                              await SharePlus.instance.share(
                                                ShareParams(text: shareText),
                                              );
                                            },
                                            icon: Icon(
                                              Icons.share_outlined,
                                              color:
                                                  AppColors.getSecondaryTextColor(
                                                    context,
                                                  ),
                                              size: 20,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 16),

                              // Divider to separate top section from details
                              Divider(
                                color: AppColors.getBorderColor(context),
                                thickness: 1,
                              ),
                              const SizedBox(height: 16),

                              // Additional product info (moved from top)
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'product.categories'.tr(),
                                    style: kAppTextStyle(
                                      color: AppColors.getPrimaryTextColor(
                                        context,
                                      ),
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(width: 12),

                                  Expanded(
                                    child:
                                        categories.isEmpty
                                            ? Text(
                                              '-', // أو اخفي السطر
                                              style: kAppTextStyle(
                                                color:
                                                    AppColors.getSecondaryTextColor(
                                                      context,
                                                    ),
                                                fontSize: 14,
                                              ),
                                            )
                                            : Wrap(
                                              spacing: 8,
                                              children:
                                                  categories.asMap().entries.map<
                                                    Widget
                                                  >((entry) {
                                                    final index = entry.key;
                                                    final category =
                                                        entry.value
                                                            as Map<
                                                              String,
                                                              dynamic
                                                            >? ??
                                                        {};
                                                    final isLast =
                                                        index ==
                                                        categories.length - 1;
                                                    final catId =
                                                        category['id'];
                                                    final catName =
                                                        category['name']
                                                            ?.toString() ??
                                                        '-';

                                                    return Row(
                                                      mainAxisSize:
                                                          MainAxisSize.min,
                                                      children: [
                                                        GestureDetector(
                                                          onTap:
                                                              catId == null
                                                                  ? null
                                                                  : () {
                                                                    /* نفس التنقل */
                                                                  },
                                                          child: Text(
                                                            catName,
                                                            style: kAppTextStyle(
                                                              color:
                                                                  AppColors
                                                                      .primary,
                                                              fontSize: 14,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w500,
                                                            ),
                                                          ),
                                                        ),
                                                        if (!isLast)
                                                          Text(
                                                            ', ',
                                                            style: kAppTextStyle(
                                                              color:
                                                                  AppColors.getSecondaryTextColor(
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
                                      color: AppColors.getPrimaryTextColor(
                                        context,
                                      ),
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      _productDetail['sku'] ?? '',
                                      style: kAppTextStyle(
                                        color: AppColors.getSecondaryTextColor(
                                          context,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),

                              const SizedBox(height: 10),
                              Divider(
                                color: AppColors.getBorderColor(context),
                                thickness: 1,
                              ),
                              const SizedBox(height: 10),
                              // Price
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  Text(
                                    _getFormattedPrice(),
                                    style: kAppTextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.priceColor,
                                    ),
                                  ),
                                  if (_hasDiscount()) ...[
                                    const SizedBox(width: 12),
                                    Text(
                                      _getFormattedOriginalPrice(),
                                      style: kAppTextStyle(
                                        fontSize: 16,
                                        decoration: TextDecoration.lineThrough,
                                        color: AppColors.originalPriceColor,
                                      ),
                                    ),
                                  ],
                                  if (_productDetail['sale_percent'] != null &&
                                      _productDetail['sale_percent'] > 0) ...[
                                    const SizedBox(width: 12),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8.0,
                                        vertical: 4.0,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppColors.priceColor.withAlpha(
                                          0x33,
                                        ), // Light red background
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Text(
                                        'product.sale_off'.tr(
                                          namedArgs: {
                                            'percent':
                                                _productDetail['sale_percent']
                                                    .toString(),
                                          },
                                        ),
                                        style: kAppTextStyle(
                                          fontSize:
                                              14, // Adjusted font size for badge
                                          color: AppColors.priceColor,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 8),

                              // Stock status
                              Row(
                                children: [
                                  Text(
                                    'product.status'.tr(),
                                    style: kAppTextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    _productDetail['stock_status_label'] ?? '',
                                    style: kAppTextStyle(
                                      fontSize: 16,
                                      color:
                                          _productDetail['is_out_of_stock'] ==
                                                  true
                                              ? AppColors.error
                                              : AppColors.success,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              HtmlWidget(
                                textStyle: kAppTextStyle(
                                  color: AppColors.getSecondaryTextColor(
                                    context,
                                  ),
                                ),
                                _productDetail['description'] ?? '',
                                customStylesBuilder: (element) {
                                  if (element.localName == 'img') {
                                    return {
                                      'max-width': '100%',
                                      'height': 'auto',
                                      'display': 'block',
                                    };
                                  }
                                  return null;
                                },
                              ),
                              const SizedBox(height: 10),
                              Divider(
                                color: AppColors.getBorderColor(context),
                                thickness: 1,
                              ),
                              const SizedBox(height: 10),
                              // Attribute Sets
                              if (_attributeSets.isNotEmpty) ...[
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    ..._attributeSets.map<Widget>((
                                      attributeSet,
                                    ) {
                                      final setId =
                                          attributeSet['id'].toString();
                                      final isVisual =
                                          attributeSet['display_layout'] ==
                                          'visual';
                                      final hasError = _attributeErrors
                                          .containsKey(setId);
                                      final selectedAttribute =
                                          _selectedAttributes[setId];

                                      return Container(
                                        margin: const EdgeInsets.only(
                                          bottom: 16,
                                        ),
                                        child: AnimatedOpacity(
                                          duration: const Duration(
                                            milliseconds: 300,
                                          ),
                                          opacity:
                                              _isAttributeLoading ? 0.6 : 1.0,
                                          child: IgnorePointer(
                                            ignoring: _isAttributeLoading,
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                // Attribute title
                                                Row(
                                                  children: [
                                                    Text(
                                                      attributeSet['title']
                                                          as String,
                                                      style: kAppTextStyle(
                                                        fontSize: 16,
                                                        fontWeight:
                                                            FontWeight.w500,
                                                        color:
                                                            hasError
                                                                ? AppColors
                                                                    .error
                                                                : AppColors.getPrimaryTextColor(
                                                                  context,
                                                                ),
                                                      ),
                                                    ),
                                                    if (selectedAttribute !=
                                                        null) ...[
                                                      const SizedBox(width: 8),
                                                      Text(
                                                        ': ${selectedAttribute['title']}',
                                                        style: kAppTextStyle(
                                                          fontSize: 16,
                                                          color:
                                                              AppColors.getSecondaryTextColor(
                                                                context,
                                                              ),
                                                        ),
                                                      ),
                                                    ],
                                                    if (_isValidatingAttributes) ...[
                                                      const SizedBox(width: 8),
                                                      const SizedBox(
                                                        width: 12,
                                                        height: 12,
                                                        child:
                                                            CircularProgressIndicator(
                                                              strokeWidth: 1.5,
                                                              color:
                                                                  Colors.grey,
                                                            ),
                                                      ),
                                                    ],
                                                  ],
                                                ),

                                                // Error message
                                                if (hasError) ...[
                                                  const SizedBox(height: 4),
                                                  Text(
                                                    _attributeErrors[setId]!,
                                                    style: kAppTextStyle(
                                                      fontSize: 12,
                                                      color: AppColors.error,
                                                    ),
                                                  ),
                                                ],

                                                const SizedBox(height: 8),
                                                // Options grid
                                                Wrap(
                                                  spacing: 8,
                                                  runSpacing: 8,
                                                  children:
                                                      (attributeSet['attributes']
                                                              as List<dynamic>)
                                                          .map<Widget>((
                                                            attribute,
                                                          ) {
                                                            final isSelected =
                                                                _selectedAttributes[setId]?['id'] ==
                                                                attribute['id'];
                                                            final isUnavailable =
                                                                _isAttributeUnavailable(
                                                                  attribute['id']
                                                                      as int,
                                                                );

                                                            if (isVisual) {
                                                              return _buildVisualAttributeOption(
                                                                attribute,
                                                                isSelected,
                                                                isUnavailable,
                                                                hasError,
                                                                setId,
                                                              );
                                                            }

                                                            return _buildTextAttributeOption(
                                                              attribute,
                                                              isSelected,
                                                              isUnavailable,
                                                              hasError,
                                                              setId,
                                                            );
                                                          })
                                                          .toList(),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      );
                                    }).toList(),
                                  ],
                                ),
                                const SizedBox(height: 16),
                              ],
                              // Quantity selector with Add to Cart button
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'product.quantity'.tr(),
                                    style: kAppTextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w500,
                                      color: AppColors.getPrimaryTextColor(
                                        context,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  Row(
                                    children: [
                                      // Quantity controls
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 4.0,
                                          vertical: 2.0,
                                        ),
                                        decoration: BoxDecoration(
                                          color: AppColors.getSurfaceColor(
                                            context,
                                          ),
                                          border: Border.all(
                                            color: AppColors.getBorderColor(
                                              context,
                                            ),
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            8.0,
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            SizedBox(
                                              width: 40,
                                              height: 40,
                                              child: GestureDetector(
                                                onTap: () {
                                                  if (_quantity > 1) {
                                                    _updateQuantity(
                                                      _quantity - 1,
                                                    );
                                                  }
                                                },
                                                child: Container(
                                                  width: 40,
                                                  height: 40,
                                                  decoration: BoxDecoration(
                                                    color: Colors.transparent,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          8,
                                                        ),
                                                  ),
                                                  child: Center(
                                                    child: Icon(
                                                      Icons.remove,
                                                      size: 20,
                                                      color:
                                                          AppColors.getPrimaryTextColor(
                                                            context,
                                                          ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                            SizedBox(
                                              width: 60,
                                              child:
                                                  _isEditingQuantity
                                                      ? TextField(
                                                        controller:
                                                            _quantityController,
                                                        focusNode:
                                                            _quantityFocusNode,
                                                        textAlign:
                                                            TextAlign.center,
                                                        keyboardType:
                                                            TextInputType
                                                                .number,
                                                        style: kAppTextStyle(
                                                          fontSize: 16,
                                                          fontWeight:
                                                              FontWeight.w600,
                                                          color:
                                                              AppColors.getPrimaryTextColor(
                                                                context,
                                                              ),
                                                        ),
                                                        decoration:
                                                            const InputDecoration(
                                                              border:
                                                                  InputBorder
                                                                      .none,
                                                              contentPadding:
                                                                  EdgeInsets
                                                                      .zero,
                                                              isDense: true,
                                                            ),
                                                        onChanged:
                                                            _onQuantityTextChanged,
                                                        onSubmitted: (value) {
                                                          _validateAndUpdateQuantity();
                                                          _quantityFocusNode
                                                              .unfocus();
                                                        },
                                                        onTapOutside: (event) {
                                                          _validateAndUpdateQuantity();
                                                          _quantityFocusNode
                                                              .unfocus();
                                                        },
                                                      )
                                                      : GestureDetector(
                                                        onTap: _onQuantityTap,
                                                        child: Container(
                                                          height: 40,
                                                          alignment:
                                                              Alignment.center,
                                                          child: Text(
                                                            _quantity
                                                                .toString(),
                                                            style: kAppTextStyle(
                                                              fontSize: 16,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w600,
                                                              color:
                                                                  AppColors.getPrimaryTextColor(
                                                                    context,
                                                                  ),
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                            ),
                                            SizedBox(
                                              width: 40,
                                              height: 40,
                                              child: GestureDetector(
                                                onTap: () {
                                                  final int maxQuantity =
                                                      _productDetail['quantity']
                                                          as int? ??
                                                      0;
                                                  if (maxQuantity == 0) return;
                                                  if (_quantity < maxQuantity) {
                                                    _updateQuantity(
                                                      _quantity + 1,
                                                    );
                                                  }
                                                },
                                                child: Container(
                                                  width: 40,
                                                  height: 40,
                                                  decoration: BoxDecoration(
                                                    color: Colors.transparent,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          8,
                                                        ),
                                                  ),
                                                  child: Center(
                                                    child: Icon(
                                                      Icons.add,
                                                      size: 20,
                                                      color:
                                                          AppColors.getPrimaryTextColor(
                                                            context,
                                                          ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 16),
                                      // Add to Cart button - matching Submit review button style
                                      Expanded(
                                        child: SizedBox(
                                          height: 52,
                                          child: ElevatedButton.icon(
                                            icon:
                                                _isAddingToCart
                                                    ? const SizedBox(
                                                      width: 16,
                                                      height: 16,
                                                      child: CircularProgressIndicator(
                                                        strokeWidth: 2,
                                                        valueColor:
                                                            AlwaysStoppedAnimation<
                                                              Color
                                                            >(Colors.black),
                                                      ),
                                                    )
                                                    : SvgPicture.asset(
                                                      'assets/images/icons/cart.svg',
                                                      width: 18,
                                                      height: 18,
                                                      colorFilter:
                                                          const ColorFilter.mode(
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
                                            onPressed:
                                                _isAddingToCart ||
                                                        _isBuyingNow ||
                                                        _productDetail['is_out_of_stock'] ==
                                                            true
                                                    ? null
                                                    : _addToCart,
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor:
                                                  AppColors.primary,
                                              foregroundColor: Colors.black,
                                              elevation: 0,
                                              shadowColor: Colors.transparent,
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    vertical: 0,
                                                    horizontal: 16,
                                                  ),
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                              ),
                                              disabledBackgroundColor:
                                                  AppColors.getSecondaryTextColor(
                                                    context,
                                                  ),
                                              disabledForegroundColor:
                                                  AppColors.getSecondaryTextColor(
                                                    context,
                                                  ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),

                              const SizedBox(height: 10),
                              Divider(
                                color: AppColors.getBorderColor(context),
                                thickness: 1,
                              ),
                              const SizedBox(height: 10),
                              // Store Info Section
                              if (_productDetail['store'] != null &&
                                  _productDetail['store']['name'] != null) ...[
                                _buildStoreInfo(),
                                const SizedBox(height: 16),
                                Divider(
                                  color: AppColors.getBorderColor(context),
                                  thickness: 1,
                                ),
                                const SizedBox(height: 16),
                              ],
                              // Description
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'product.description'.tr(),
                                    style: kAppTextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),

                                  HtmlWidget(
                                    _productDetail['content'] ?? '',
                                    customStylesBuilder: (element) {
                                      if (element.localName == 'img') {
                                        return {'max-width': '100%'};
                                      }
                                      return null;
                                    },
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        '${'product.reviews'.tr()} (${_reviews.length})',
                                        key: _reviewsKey,
                                        style: kAppTextStyle(
                                          fontSize: 18,
                                          color: AppColors.getPrimaryTextColor(
                                            context,
                                          ),
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  Divider(
                                    color: AppColors.getBorderColor(context),
                                    thickness: 1,
                                  ),
                                  const SizedBox(height: 10),
                                  // Insert the new rating display section here
                                  if (_productDetail['reviews_count'] != null &&
                                      _productDetail['reviews_count'] > 0)
                                    Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.center,
                                      children: [
                                        Text(
                                          (_productDetail['reviews_avg']
                                                      as double?)
                                                  ?.toStringAsFixed(2) ??
                                              '0.0',
                                          style: kAppTextStyle(
                                            fontSize:
                                                48, // Large font for the score
                                            color: const Color(
                                              0xFF689F38,
                                            ), // Green color for the score
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        const SizedBox(width: 16),
                                        Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Row(
                                              children:
                                                  List.generate(5, (index) {
                                                    double avgRating =
                                                        (_productDetail['reviews_avg']
                                                            as double?) ??
                                                        0.0;
                                                    return Icon(
                                                      index < avgRating
                                                          ? Icons.star
                                                          : Icons
                                                              .star_border_outlined,
                                                      color:
                                                          index < avgRating
                                                              ? AppColors
                                                                  .primary
                                                              : AppColors.getBorderColor(
                                                                context,
                                                              ),
                                                      size: 22,
                                                    );
                                                  }).toList(),
                                            ),
                                            const SizedBox(height: 4),
                                            Text(
                                              '${_reviews.length} ${'product.reviews'.tr()}',
                                              style: kAppTextStyle(
                                                fontSize: 14,
                                                color:
                                                    AppColors.getSecondaryTextColor(
                                                      context,
                                                    ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),

                                  const SizedBox(height: 16),
                                  // Review form - Modern clean design
                                  if (_isLoggedIn && !_hasReviewed)
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        // Title
                                        Text(
                                          'SUBMIT YOUR REVIEW',
                                          style: kAppTextStyle(
                                            fontSize: 18,
                                            fontWeight: FontWeight.bold,
                                            color:
                                                AppColors.getPrimaryTextColor(
                                                  context,
                                                ),
                                          ),
                                        ),
                                        const SizedBox(height: 24),
                                        // Rating section - clean design
                                        Text(
                                          'Your rating of this product:',
                                          style: kAppTextStyle(
                                            fontSize: 16,
                                            color:
                                                AppColors.getPrimaryTextColor(
                                                  context,
                                                ),
                                          ),
                                        ),
                                        const SizedBox(height: 12),
                                        Row(
                                          children: List.generate(
                                            5,
                                            (index) => GestureDetector(
                                              onTap: () {
                                                setState(() {
                                                  _selectedRating = index + 1;
                                                });
                                              },
                                              child: Padding(
                                                padding: const EdgeInsets.only(
                                                  right: 8,
                                                ),
                                                child: Icon(
                                                  index < _selectedRating
                                                      ? Icons.star
                                                      : Icons.star_border,
                                                  size: 32,
                                                  color:
                                                      index < _selectedRating
                                                          ? AppColors.primary
                                                          : AppColors.getSecondaryTextColor(
                                                            context,
                                                          ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 32),
                                        // Comment section - clean design
                                        TextField(
                                          controller: _reviewCommentController,
                                          decoration: InputDecoration(
                                            hintText: 'Write your review ...',
                                            hintStyle: kAppTextStyle(
                                              color: AppColors.getHintTextColor(
                                                context,
                                              ),
                                              fontSize: 16,
                                            ),
                                            filled: true,
                                            fillColor:
                                                AppColors.getSurfaceColor(
                                                  context,
                                                ),
                                            border: OutlineInputBorder(
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                              borderSide: BorderSide(
                                                color: AppColors.getBorderColor(
                                                  context,
                                                ),
                                              ),
                                            ),
                                            enabledBorder: OutlineInputBorder(
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                              borderSide: BorderSide(
                                                color: AppColors.getBorderColor(
                                                  context,
                                                ),
                                              ),
                                            ),
                                            focusedBorder: OutlineInputBorder(
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                              borderSide: const BorderSide(
                                                color: AppColors.primary,
                                                width: 2,
                                              ),
                                            ),
                                            contentPadding:
                                                const EdgeInsets.all(16),
                                          ),
                                          maxLines: 6,
                                          minLines: 4,
                                        ),
                                        // // Image upload section - simplified
                                        // _buildImageUploadSection(),
                                        const SizedBox(height: 32),
                                        // Submit button - clean design
                                        SizedBox(
                                          width: double.infinity,
                                          child: ElevatedButton(
                                            onPressed:
                                                _isSubmittingReview
                                                    ? null
                                                    : _submitReview,
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor:
                                                  AppColors.primary,
                                              foregroundColor: Colors.black,
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    vertical: 18,
                                                  ),
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                              ),
                                              elevation: 0,
                                            ),
                                            child:
                                                _isSubmittingReview
                                                    ? Row(
                                                      mainAxisAlignment:
                                                          MainAxisAlignment
                                                              .center,
                                                      children: [
                                                        const SizedBox(
                                                          width: 20,
                                                          height: 20,
                                                          child: CircularProgressIndicator(
                                                            strokeWidth: 2,
                                                            valueColor:
                                                                AlwaysStoppedAnimation<
                                                                  Color
                                                                >(Colors.black),
                                                          ),
                                                        ),
                                                        const SizedBox(
                                                          width: 12,
                                                        ),
                                                        Text(
                                                          'Submitting...',
                                                          style: kAppTextStyle(
                                                            fontSize: 16,
                                                            fontWeight:
                                                                FontWeight.w600,
                                                            color: Colors.black,
                                                          ),
                                                        ),
                                                      ],
                                                    )
                                                    : Text(
                                                      'Submit Review',
                                                      style: kAppTextStyle(
                                                        fontSize: 16,
                                                        fontWeight:
                                                            FontWeight.w600,
                                                        color: Colors.black,
                                                      ),
                                                    ),
                                          ),
                                        ),
                                      ],
                                    )
                                  else if (_isLoggedIn && _hasReviewed)
                                    Container(
                                      width: double.infinity,
                                      padding: const EdgeInsets.all(20),
                                      decoration: BoxDecoration(
                                        color: AppColors.getCardBackgroundColor(
                                          context,
                                        ),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: AppColors.success.withValues(
                                            alpha: 0.3,
                                          ),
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
                                              'product.you_already_reviewed'
                                                  .tr(),
                                              style: kAppTextStyle(
                                                fontSize: 16,
                                                color:
                                                    AppColors.getPrimaryTextColor(
                                                      context,
                                                    ),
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
                                            color:
                                                AppColors.getCardBackgroundColor(
                                                  context,
                                                ),
                                            borderRadius: BorderRadius.circular(
                                              8,
                                            ),
                                            border: Border.all(
                                              color: AppColors.getBorderColor(
                                                context,
                                              ),
                                              width: 1,
                                            ),
                                          ),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                'Sign in to review',
                                                style: kAppTextStyle(
                                                  fontSize: 16,
                                                  fontWeight: FontWeight.w500,
                                                  color:
                                                      AppColors.getPrimaryTextColor(
                                                        context,
                                                      ),
                                                ),
                                              ),
                                              const SizedBox(height: 8),
                                              Text(
                                                'Share your experience with other customers',
                                                style: kAppTextStyle(
                                                  fontSize: 14,
                                                  color:
                                                      AppColors.getSecondaryTextColor(
                                                        context,
                                                      ),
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
                                                MaterialPageRoute(
                                                  builder:
                                                      (context) =>
                                                          const SignInScreen(),
                                                ),
                                              ).then((_) {
                                                _checkLoginStatus();
                                              });
                                            },
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor:
                                                  AppColors.primary,
                                              foregroundColor: Colors.black,
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    vertical: 16,
                                                  ),
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(8),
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
                                  // Top reviews
                                  Text(
                                    'product.top_reviews'.tr(),
                                    style: kAppTextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  if (_isLoadingReviews)
                                    const Center(
                                      child: CircularProgressIndicator(
                                        color: AppColors.primary,
                                      ),
                                    )
                                  else if (_reviewError != null)
                                    Center(
                                      child: Text(
                                        _reviewError!,
                                        style: kAppTextStyle(
                                          color: AppColors.error,
                                          fontSize: 14,
                                        ),
                                      ),
                                    )
                                  else if (_reviews.isEmpty)
                                    Center(
                                      child: Text(
                                        'No reviews yet',
                                        style: kAppTextStyle(
                                          color:
                                              AppColors.getSecondaryTextColor(
                                                context,
                                              ),
                                          fontSize: 14,
                                        ),
                                      ),
                                    )
                                  else
                                    ..._reviews.asMap().entries.map((entry) {
                                      final index = entry.key;
                                      final review = entry.value;
                                      final isLast =
                                          index == _reviews.length - 1;
                                      final String displayName =
                                          (review.userName.trim().isNotEmpty)
                                              ? review.userName.trim()
                                              : '';

                                      final String displayDate = _websiteDate(
                                        (review.createdAtTz.isNotEmpty
                                            ? review.createdAtTz
                                            : review.createdAt),
                                      );
                                      return Column(
                                        children: [
                                          _buildReviewItem(
                                            avatar: review.userAvatar,
                                            name: displayName,
                                            rating: review.star,
                                            date: displayDate,
                                            comment: review.comment,
                                            orderedAt: review.orderedAt ?? '',
                                            images:
                                                review.images
                                                    .map((i) => i.fullUrl)
                                                    .toList(),
                                          ),
                                          if (!isLast) ...[
                                            const SizedBox(height: 16),
                                            Divider(
                                              color: AppColors.getBorderColor(
                                                context,
                                              ),
                                              thickness: 1,
                                            ),
                                            const SizedBox(height: 16),
                                          ],
                                        ],
                                      );
                                    }).toList(),
                                ],
                              ),
                              const SizedBox(height: 24),
                              Divider(
                                color: AppColors.getBorderColor(context),
                                thickness: 1,
                              ),

                              const SizedBox(height: 24),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'product.related_products'.tr(),
                                    style: kAppTextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  if (_relatedProducts.isEmpty)
                                    Center(
                                      child: Text(
                                        'product.no_related_products'.tr(),
                                        style: kAppTextStyle(
                                          fontSize: 14,
                                          color:
                                              AppColors.getSecondaryTextColor(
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
                                              return Container(
                                                width: 180,
                                                margin: const EdgeInsets.only(
                                                  right: 16,
                                                ),
                                                child: InkWell(
                                                  onTap: () {
                                                    // Extract the required data with null safety
                                                    final Map<String, dynamic>
                                                    productData = {
                                                      'slug': product['slug'],
                                                      'url':
                                                          product['slug'], // Use slug as URL since that's what we need
                                                      'title': product['name'],
                                                      'imageUrl':
                                                          (product['image_with_sizes']?['small']
                                                                  as List<
                                                                    dynamic
                                                                  >?)
                                                              ?.first ??
                                                          product['image_url'] ??
                                                          '',
                                                      'price':
                                                          (product['price']
                                                                  is int)
                                                              ? (product['price']
                                                                      as int)
                                                                  .toDouble()
                                                              : (product['price']
                                                                          as num?)
                                                                      ?.toDouble() ??
                                                                  0.0,
                                                      'reviews':
                                                          product['reviews_count'] ??
                                                          0,
                                                      'rating':
                                                          product['reviews_avg'] ??
                                                          0.0,
                                                    };

                                                    if (productData['slug'] !=
                                                        null) {
                                                      Navigator.push(
                                                        context,
                                                        MaterialPageRoute(
                                                          builder:
                                                              (
                                                                context,
                                                              ) => ProductDetailScreen(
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
                                                  child: _buildProductCard(
                                                    imageUrl:
                                                        (product['image_with_sizes']?['small']
                                                                    as List<
                                                                      dynamic
                                                                    >?)
                                                                ?.first
                                                            as String? ??
                                                        product['image_url']
                                                            as String? ??
                                                        '',
                                                    title:
                                                        product['name']
                                                            as String? ??
                                                        '',
                                                    price:
                                                        (product['price']
                                                                is int)
                                                            ? (product['price']
                                                                    as int)
                                                                .toDouble()
                                                            : (product['price']
                                                                        as num?)
                                                                    ?.toDouble() ??
                                                                0.0,
                                                    originalPrice:
                                                        (product['original_price']
                                                                is int)
                                                            ? (product['original_price']
                                                                    as int)
                                                                .toDouble()
                                                            : (product['original_price']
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
                                                              product['reviews_count']
                                                                  as String,
                                                            )
                                                            : product['reviews_count']
                                                                as int?,
                                                    stockStatus:
                                                        product['stock_status_label']
                                                            as String?,
                                                    isOutOfStock:
                                                        product['is_out_of_stock']
                                                            as bool? ??
                                                        false,
                                                  ),
                                                ),
                                              );
                                            }).toList(),
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_isAttributeLoading)
                    Positioned.fill(
                      child: Container(
                        color: Colors.black.withAlpha(0x33),
                        child: const Center(
                          child: CircularProgressIndicator(
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
      bottomNavigationBar: _buildBottomAddToCartBar(),
    );
  }

  Widget _buildReviewItem({
    required String avatar,
    required String name,
    required int rating,
    required String date,
    required String comment,
    required String orderedAt,
    required List<String> images,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            // CircleAvatar(
            //   backgroundColor: AppColors.getSkeletonColor(context),
            //   child: ClipRRect(
            //     borderRadius: BorderRadius.circular(20),
            //     child: Image.network(
            //       avatar,
            //       fit: BoxFit.cover,
            //       width: 40,
            //       height: 40,
            //     ),
            //   ),
            // ),
            // const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // stars row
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
                  // name - date (like the website)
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
                  // comment body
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
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: images.length,
              itemBuilder:
                  (context, index) => GestureDetector(
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder:
                              (context) => Scaffold(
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
                                  builder: (context, index) {
                                    return PhotoViewGalleryPageOptions(
                                      imageProvider: NetworkImage(
                                        images[index],
                                      ),
                                      minScale:
                                          PhotoViewComputedScale.contained,
                                      maxScale:
                                          PhotoViewComputedScale.covered * 2,
                                      initialScale:
                                          PhotoViewComputedScale.contained,
                                    );
                                  },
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
                      margin: const EdgeInsets.only(right: 8),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: AppColors.getBorderColor(context),
                          width: 1,
                        ),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(7),
                        child: Image.network(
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

  Widget _buildProductCard({
    required String imageUrl,
    required String title,
    required dynamic price,
    dynamic originalPrice,
    dynamic rating,
    int? reviewCount,
    String? stockStatus,
    bool isOutOfStock = false,
  }) {
    // Convert numeric values to proper types
    final double priceValue =
        (price is int) ? price.toDouble() : (price as num).toDouble();
    final double? originalPriceValue =
        originalPrice != null
            ? (originalPrice is int)
                ? originalPrice.toDouble()
                : (originalPrice as num).toDouble()
            : null;
    final double? ratingValue =
        rating != null
            ? (rating is int)
                ? rating.toDouble()
                : (rating as num).toDouble()
            : null;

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
                child: Image.network(
                  imageUrl,
                  height: 120,
                  width: double.infinity,
                  fit: BoxFit.cover,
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
                if (ratingValue != null) ...[
                  Row(
                    children: [
                      Row(
                        children: List.generate(
                          5,
                          (index) => Icon(
                            index < ratingValue.floor()
                                ? Icons.star
                                : Icons.star_border,
                            size: 14,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                      if (reviewCount != null) ...[
                        const SizedBox(width: 4),
                        Text(
                          '($reviewCount)',
                          style: kAppTextStyle(
                            fontSize: 12,
                            color: AppColors.getSecondaryTextColor(context),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 4),
                ],
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        '\$${priceValue.toStringAsFixed(2)}',
                        style: kAppTextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: AppColors.primary,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (originalPriceValue != null &&
                        originalPriceValue > priceValue) ...[
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          '\$${originalPriceValue.toStringAsFixed(2)}',
                          style: kAppTextStyle(
                            fontSize: 12,
                            decoration: TextDecoration.lineThrough,
                            color: AppColors.originalPriceColor,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ],
                ),
                if (stockStatus != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    stockStatus,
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

  Widget _buildStoreInfo() {
    final store = _productDetail['store'] as Map<String, dynamic>?;
    if (store == null) return const SizedBox.shrink();

    // Calculate store rating and review count (using mock data for now)
    final storeRating = store['reviews_avg']?.toDouble() ?? 5.0;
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
          // Store Logo/Avatar
          Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              color: AppColors.getPrimaryTextColor(context),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Center(
              child: Text(
                store['name']?.toString().substring(0, 2).toUpperCase() ?? 'ST',
                style: kAppTextStyle(
                  color: AppColors.getBackgroundColor(context),
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
          const SizedBox(width: 16),
          // Store Info
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Store Name
                Text(
                  store['name']?.toString().toUpperCase() ?? '',
                  style: kAppTextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppColors.getPrimaryTextColor(context),
                  ),
                ),
                const SizedBox(height: 4),
                // Positive Rating
                Text(
                  '$positiveRating% Positive customer\'s rating',
                  style: kAppTextStyle(
                    fontSize: 14,
                    color: AppColors.getSecondaryTextColor(context),
                  ),
                ),
                const SizedBox(height: 8),
                // Rating Stars and Count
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

  // Widget _buildImageUploadSection() {
  //   return Column(
  //     crossAxisAlignment: CrossAxisAlignment.start,
  //     children: [
  //       // Upload photos section - matching the attached image design
  //       GestureDetector(
  //         onTap: _selectedImages.length < 6 ? _pickImages : null,
  //         child: Container(
  //           width: double.infinity,
  //           height: 120,
  //           decoration: BoxDecoration(
  //             color: Colors.transparent,
  //             borderRadius: BorderRadius.circular(8),
  //             border: Border.all(
  //               color: AppColors.getBorderColor(context),
  //               width: 2,
  //               strokeAlign: BorderSide.strokeAlignInside,
  //             ),
  //           ),
  //           child: CustomPaint(
  //             painter: DashedBorderPainter(
  //               color: AppColors.getBorderColor(context),
  //               strokeWidth: 2,
  //               dashLength: 8,
  //               dashSpace: 4,
  //             ),
  //             child: Container(
  //               width: double.infinity,
  //               height: double.infinity,
  //               decoration: BoxDecoration(
  //                 borderRadius: BorderRadius.circular(8),
  //               ),
  //               child: Column(
  //                 mainAxisAlignment: MainAxisAlignment.center,
  //                 children: [
  //                   Icon(
  //                     Icons.photo_camera_outlined,
  //                     size: 32,
  //                     color: AppColors.getSecondaryTextColor(context),
  //                   ),
  //                   const SizedBox(height: 8),
  //                   Text(
  //                     'Upload photos',
  //                     style: kAppTextStyle(
  //                       fontSize: 14,
  //                       color: AppColors.getSecondaryTextColor(context),
  //                     ),
  //                   ),
  //                 ],
  //               ),
  //             ),
  //           ),
  //         ),
  //       ),
  //       const SizedBox(height: 12),
  //       // Info section - matching the attached image
  //       Container(
  //         width: double.infinity,
  //         padding: const EdgeInsets.all(12),
  //         decoration: BoxDecoration(
  //           color: AppColors.getSurfaceColor(context),
  //           borderRadius: BorderRadius.circular(6),
  //         ),
  //         child: Row(
  //           children: [
  //             const Icon(
  //               Icons.info_outline,
  //               size: 16,
  //               color: Color(0xFF1976D2),
  //             ),
  //             const SizedBox(width: 8),
  //             Expanded(
  //               child: Text(
  //                 'You can upload up to 6 photos, each photo maximum size is 2 MB.',
  //                 style: kAppTextStyle(
  //                   fontSize: 12,
  //                   color: const Color(0xFF1976D2),
  //                 ),
  //               ),
  //             ),
  //           ],
  //         ),
  //       ),
  //
  //       // Selected images - clean display
  //       if (_selectedImages.isNotEmpty) ...[
  //         const SizedBox(height: 16),
  //         Wrap(
  //           spacing: 8,
  //           runSpacing: 8,
  //           children:
  //               _selectedImages.asMap().entries.map((entry) {
  //                 final index = entry.key;
  //                 final image = entry.value;
  //                 return Stack(
  //                   children: [
  //                     Container(
  //                       width: 80,
  //                       height: 80,
  //                       decoration: BoxDecoration(
  //                         borderRadius: BorderRadius.circular(8),
  //                         border: Border.all(
  //                           color: AppColors.getBorderColor(context),
  //                         ),
  //                       ),
  //                       child: ClipRRect(
  //                         borderRadius: BorderRadius.circular(8),
  //                         child: Image.file(image, fit: BoxFit.cover),
  //                       ),
  //                     ),
  //                     Positioned(
  //                       top: 4,
  //                       right: 4,
  //                       child: GestureDetector(
  //                         onTap: () => _removeImage(index),
  //                         child: Container(
  //                           width: 20,
  //                           height: 20,
  //                           decoration: const BoxDecoration(
  //                             color: Colors.red,
  //                             shape: BoxShape.circle,
  //                           ),
  //                           child: const Icon(
  //                             Icons.close,
  //                             size: 12,
  //                             color: Colors.white,
  //                           ),
  //                         ),
  //                       ),
  //                     ),
  //                   ],
  //                 );
  //               }).toList(),
  //         ),
  //       ],
  //     ],
  //   );
  // }
}

// Custom painter for dashed border
class DashedBorderPainter extends CustomPainter {
  final Color color;
  final double strokeWidth;
  final double dashLength;
  final double dashSpace;

  DashedBorderPainter({
    required this.color,
    required this.strokeWidth,
    required this.dashLength,
    required this.dashSpace,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint =
        Paint()
          ..color = color
          ..strokeWidth = strokeWidth
          ..style = PaintingStyle.stroke;

    final path =
        Path()..addRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(0, 0, size.width, size.height),
            const Radius.circular(8),
          ),
        );

    _drawDashedPath(canvas, path, paint);
  }

  void _drawDashedPath(Canvas canvas, Path path, Paint paint) {
    final pathMetrics = path.computeMetrics();
    for (final pathMetric in pathMetrics) {
      double distance = 0.0;
      while (distance < pathMetric.length) {
        final nextDistance = distance + dashLength;
        final extractPath = pathMetric.extractPath(
          distance,
          nextDistance > pathMetric.length ? pathMetric.length : nextDistance,
        );
        canvas.drawPath(extractPath, paint);
        distance = nextDistance + dashSpace;
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
