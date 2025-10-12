import 'dart:async';
import 'dart:ui' as ui;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:martfury/src/model/product.dart';
import 'package:martfury/src/service/cart_service.dart';
import 'package:martfury/src/service/product_service.dart';
import 'package:martfury/src/theme/app_colors.dart';
import 'package:martfury/src/theme/app_fonts.dart';
import 'package:martfury/src/view/screen/cart_screen.dart';
import 'package:martfury/src/view/screen/filter_screen.dart';
import 'package:martfury/src/view/screen/main_screen.dart';
import 'package:martfury/src/view/screen/product_detail_screen.dart';
import 'package:martfury/src/view/screen/search_screen.dart';

import '../../utils/app_network_image.dart';

class ProductScreen extends StatefulWidget {
  final int? categoryId;
  final int? brandId;
  final String? categoryName;
  final String? brandName;
  final String? categorySlug;
  final String? parentSlug;
  final Map<String, dynamic>? initialFilters;

  const ProductScreen({
    super.key,
    this.categoryId,
    this.brandId,
    this.categoryName,
    this.brandName,
    this.categorySlug,
    this.parentSlug,
    this.initialFilters,
  });

  @override
  State<ProductScreen> createState() => _ProductScreenState();
}

class _ProductScreenState extends State<ProductScreen>
    with TickerProviderStateMixin, AutomaticKeepAliveClientMixin {
  // Cache sort options to avoid recreating
  static final Map<String, String> _sortOptionsCache = {
    'default_sorting': 'explorer.default_sorting',
    'price_asc': 'explorer.price_asc',
    'price_desc': 'explorer.price_desc',
    'date_desc': 'explorer.date_desc',
    'date_asc': 'explorer.date_asc',
  };

  Map<String, String> get _sortOptions =>
      _sortOptionsCache.map((k, v) => MapEntry(k, tr(v)));

  bool _isGridView = true;
  String _sortBy = 'default_sorting';
  bool _isLoading = true;
  bool _isLoadingMore = false;
  String? _error;
  bool _sortingFailed = false;

  final ProductService _productService = ProductService();
  List<Product> _products = [];
  Map<String, dynamic> _filterParams = {};
  String? _title;

  int _totalProducts = 0;
  int _cartCount = 0;
  StreamSubscription<int>? _cartCountSubscription;
  int _currentPage = 1;
  int _lastPage = 1;

  final ScrollController _scrollController = ScrollController();

  // Optimized rating cache with batch loading
  final Map<int, double> _ratingAvg = {};
  final Map<int, int> _ratingCount = {};
  final Set<int> _ratingLoadingSet = {};

  // Animation controllers
  late AnimationController _filterAnimationController;
  late AnimationController _viewToggleController;
  late Animation<double> _filterSlideAnimation;
  late Animation<double> _viewToggleAnimation;

  // Performance optimizations
  Timer? _debounceTimer;
  bool _isDisposed = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _initializeScreen();
  }

  void _initializeScreen() {
    // Initialize filters
    if (widget.initialFilters != null) {
      _filterParams = Map<String, dynamic>.from(widget.initialFilters!);
    }

    // Initialize animations
    _filterAnimationController = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );
    _viewToggleController = AnimationController(
      duration: const Duration(milliseconds: 200),
      vsync: this,
    );

    _filterSlideAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _filterAnimationController,
        curve: Curves.easeOutBack,
      ),
    );

    _viewToggleAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _viewToggleController, curve: Curves.elasticOut),
    );

    // Set initial filters
    if (widget.categoryId != null) {
      _filterParams['categories'] = [widget.categoryId];
    }
    if (widget.brandId != null) {
      _filterParams['brands'] = [widget.brandId];
    }

    _title = widget.categoryName ?? 'explorer.title'.tr();

    // Initialize data loading and listeners
    _initializeDataAndListeners();

    // Start animations
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_isDisposed) {
        _filterAnimationController.forward();
        _viewToggleController.forward();
      }
    });
  }

  void _initializeDataAndListeners() {
    _fetchProducts();
    _loadCartCount();
    _setupCartCountListener();
    _setupScrollListener();
  }

  @override
  void dispose() {
    _isDisposed = true;
    _debounceTimer?.cancel();
    _filterAnimationController.dispose();
    _viewToggleController.dispose();
    _cartCountSubscription?.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadCartCount() async {
    if (_isDisposed) return;
    try {
      final count = await CartService.getCartCount();
      if (mounted && !_isDisposed) {
        setState(() => _cartCount = count);
      }
    } catch (e) {
      debugPrint('Error loading cart count: $e');
    }
  }

  void _setupCartCountListener() {
    _cartCountSubscription = CartService.cartCountStream.listen((count) {
      if (mounted && !_isDisposed) {
        setState(() => _cartCount = count);
      }
    });
  }

  void _setupScrollListener() {
    _scrollController.addListener(_onScroll);
  }

  void _onScroll() {
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 200) {
      _loadMoreProducts();
    }
  }

  // Optimized batch rating loading
  Future<void> _batchLoadRatings(List<Product> products) async {
    if (_isDisposed) return;

    final productsNeedingRatings =
        products.where((p) {
          final id = p.id;
          if (_ratingAvg.containsKey(id) && _ratingCount.containsKey(id))
            return false;
          if (_ratingLoadingSet.contains(id)) return false;

          // Check if model already has ratings
          final modelAvg =
              (p.reviewsAvg is num) ? p.reviewsAvg?.toDouble() : 0.0;
          final modelCount = p.reviewsCount;
          if (modelAvg! > 0 && modelCount > 0) {
            _ratingAvg[id] = modelAvg;
            _ratingCount[id] = modelCount;
            return false;
          }

          return true;
        }).toList();

    if (productsNeedingRatings.isEmpty) return;

    // Mark as loading
    for (final p in productsNeedingRatings) {
      _ratingLoadingSet.add(p.id);
    }

    // Load ratings in batches of 5 to avoid overwhelming the API
    const batchSize = 5;
    for (int i = 0; i < productsNeedingRatings.length; i += batchSize) {
      if (_isDisposed) break;

      final batch = productsNeedingRatings.skip(i).take(batchSize);
      final futures = batch.map(
        (product) => _loadSingleRating(product.id).catchError((e) {
          debugPrint('Failed to fetch rating for product ${product.id}: $e');
          return null;
        }),
      );

      await Future.wait(futures);

      // Add small delay between batches to prevent API throttling
      if (i + batchSize < productsNeedingRatings.length) {
        await Future.delayed(const Duration(milliseconds: 50));
      }
    }

    // Remove from loading set
    for (final p in productsNeedingRatings) {
      _ratingLoadingSet.remove(p.id);
    }
  }

  Future<void> _loadSingleRating(int productId) async {
    if (_isDisposed) return;

    try {
      final rating = await _productService.getRatingForProductCached(productId);
      if (rating != null && mounted && !_isDisposed) {
        setState(() {
          _ratingAvg[productId] = (rating['avg'] as num).toDouble();
          _ratingCount[productId] = (rating['count'] as num).toInt();
        });
      }
    } catch (e) {
      debugPrint('Error loading rating for product $productId: $e');
    }
  }

  // Enhanced fetch products with robust error handling
  Future<void> _fetchProducts({bool reset = true}) async {
    if (_isDisposed) return;

    int? pInt(dynamic v) => v is int ? v : int.tryParse('$v');
    double? pDouble(dynamic v) =>
        v is num ? v.toDouble() : double.tryParse('$v');

    String? sortCol;
    String? sortType;
    String? orderForSearch;

    // Only apply sorting if it hasn't failed before
    if (!_sortingFailed) {
      switch (_sortBy) {
        case 'date_desc':
          sortCol = 'createdAt';
          sortType = 'DESC';
          orderForSearch = 'date_desc';
          break;
        case 'date_asc':
          sortCol = 'createdAt';
          sortType = 'ASC';
          orderForSearch = 'date_asc';
          break;
        case 'price_asc':
          sortCol = 'price';
          sortType = 'ASC';
          orderForSearch = 'price_asc';
          break;
        case 'price_desc':
          sortCol = 'price';
          sortType = 'DESC';
          orderForSearch = 'price_desc';
          break;
        default:
          sortCol = null;
          sortType = null;
          orderForSearch = null;
      }
    }

    try {
      if (reset) {
        if (mounted && !_isDisposed) {
          setState(() {
            _isLoading = true;
            _error = null;
            _currentPage = 1;
          });
        }
      }

      final int? colorId = pInt(
        _filterParams['colorId'] ?? _filterParams['colorsId'],
      );
      final int? stoneId = pInt(
        _filterParams['stoneId'] ?? _filterParams['stones'],
      );
      final double? minPrice = pDouble(
        _filterParams['min_price'] ?? _filterParams['minPrice'],
      );
      final double? maxPrice = pDouble(
        _filterParams['max_price'] ?? _filterParams['maxPrice'],
      );

      final bool hasLocalOnlyFilters =
          (stoneId != null) || (minPrice != null) || (maxPrice != null);

      Map<String, dynamic> response;

      if (widget.categorySlug != null && widget.categorySlug!.isNotEmpty) {
        response = await _fetchByCategorySlug(
          colorId: colorId,
          stoneId: stoneId,
          minPrice: minPrice,
          maxPrice: maxPrice,
          sortCol: sortCol,
          sortType: sortType,
        );
      } else {
        if (!hasLocalOnlyFilters) {
          response = await _fetchBySearch(
            orderForSearch:
                orderForSearch == 'default_sorting' ? null : orderForSearch,
          );
        } else {
          response = await _fetchWithClientFiltering(
            colorId: colorId,
            stoneId: stoneId,
            minPrice: minPrice,
            maxPrice: maxPrice,
            sortCol: sortCol,
            sortType: sortType,
          );
        }
      }

      await _handleSuccessfulResponse(response, reset);
    } catch (e) {
      await _handleFetchError(e, reset);
    }
  }

  Future<Map<String, dynamic>> _fetchByCategorySlug({
    int? colorId,
    int? stoneId,
    double? minPrice,
    double? maxPrice,
    String? sortCol,
    String? sortType,
  }) async {
    try {
      return await _productService.getProductsByCategorySlug(
        slug: widget.categorySlug!,
        parentSlug: widget.parentSlug,
        page: _currentPage,
        limit: 12,
        colorId: colorId,
        stoneId: stoneId,
        minPrice: minPrice,
        maxPrice: maxPrice,
        sortCol: sortCol,
        sortType: sortType,
      );
    } catch (e) {
      if (_isSortingError(e)) {
        _sortingFailed = true;
        if (mounted && !_isDisposed) {
          _showSortingErrorSnackBar();
        }
        // Retry without sorting
        return await _productService.getProductsByCategorySlug(
          slug: widget.categorySlug!,
          parentSlug: widget.parentSlug,
          page: _currentPage,
          limit: 12,
          colorId: colorId,
          stoneId: stoneId,
          minPrice: minPrice,
          maxPrice: maxPrice,
        );
      }
      rethrow;
    }
  }

  Future<Map<String, dynamic>> _fetchBySearch({String? orderForSearch}) async {
    try {
      return await _productService.searchDashboardProducts(
        filter: _filterParams,
        order: orderForSearch,
        page: _currentPage,
        limit: 24,
      );
    } catch (e) {
      if (_isSortingError(e)) {
        _sortingFailed = true;
        if (mounted && !_isDisposed) {
          _showSortingErrorSnackBar();
        }
        // Retry without sorting
        return await _productService.searchDashboardProducts(
          filter: _filterParams,
          page: _currentPage,
          limit: 24,
        );
      }
      rethrow;
    }
  }

  Future<Map<String, dynamic>> _fetchWithClientFiltering({
    int? colorId,
    int? stoneId,
    double? minPrice,
    double? maxPrice,
    String? sortCol,
    String? sortType,
  }) async {
    final Map<String, dynamic> safeFilter =
        Map<String, dynamic>.from(_filterParams)
          ..remove('min_price')
          ..remove('max_price')
          ..remove('minPrice')
          ..remove('maxPrice')
          ..remove('stoneId')
          ..remove('stones');

    try {
      return await _productService.searchDashboardProductsClientFiltered(
        page: _currentPage,
        perPage: 24,
        safeFilter: safeFilter,
        colorId: colorId,
        stoneId: stoneId,
        minPrice: minPrice,
        maxPrice: maxPrice,
        sortCol: sortCol,
        sortType: sortType,
      );
    } catch (e) {
      if (_isSortingError(e)) {
        _sortingFailed = true;
        if (mounted && !_isDisposed) {
          _showSortingErrorSnackBar();
        }
        // Retry without sorting
        return await _productService.searchDashboardProductsClientFiltered(
          page: _currentPage,
          perPage: 24,
          safeFilter: safeFilter,
          colorId: colorId,
          stoneId: stoneId,
          minPrice: minPrice,
          maxPrice: maxPrice,
        );
      }
      rethrow;
    }
  }

  bool _isSortingError(dynamic error) {
    final errorStr = error.toString().toLowerCase();
    return errorStr.contains('sort') ||
        errorStr.contains('order') ||
        errorStr.contains('500') ||
        errorStr.contains('internal server error');
  }

  Future<void> _handleSuccessfulResponse(
    Map<String, dynamic> response,
    bool reset,
  ) async {
    if (_isDisposed) return;

    final List<Product> products = List<Product>.from(
      (response['data'] as List),
    );
    final meta = Map<String, dynamic>.from(
      response['meta'] ?? response['pagination'] ?? const {},
    );

    final int totalProducts =
        (meta['total'] ?? meta['totalItems'] ?? products.length) as int? ??
        products.length;
    final int lastPage =
        (meta['last_page'] ?? meta['totalPages'] ?? 1) as int? ?? 1;

    if (mounted && !_isDisposed) {
      setState(() {
        if (reset) {
          _products = products;
        } else {
          _products.addAll(products);
        }
        _totalProducts = totalProducts;
        _lastPage = lastPage;
        _isLoading = false;
        _isLoadingMore = false;
        _error = null;
      });
    }

    // Load ratings in background without blocking UI
    _batchLoadRatings(products);
  }

  Future<void> _handleFetchError(dynamic error, bool reset) async {
    if (_isDisposed) return;

    debugPrint('Product fetch error: $error');

    // If it's a sorting-related error and we haven't tried without sorting yet
    if (!_sortingFailed && _isSortingError(error)) {
      _sortingFailed = true;
      if (mounted && !_isDisposed) {
        _showSortingErrorSnackBar();
        setState(() {
          _sortBy = 'default_sorting';
        });
      }

      // Try again without sorting
      await _fetchProducts(reset: reset);
      return;
    }

    // For other errors or if sorting retry also failed
    if (mounted && !_isDisposed) {
      setState(() {
        _error = _isLoadingMore ? null : error.toString();
        _isLoading = false;
        _isLoadingMore = false;
      });

      _showErrorSnackBar(error);
    }
  }

  Future<void> _loadMoreProducts() async {
    if (_isLoading || _isLoadingMore || _isDisposed) return;
    if (_currentPage >= _lastPage) return;

    setState(() {
      _isLoadingMore = true;
      _currentPage += 1;
    });

    await _fetchProducts(reset: false);
  }

  bool get _hasActiveFilters {
    if (_filterParams.isEmpty) return false;

    int active = 0;

    if (_filterParams['min_price'] != null ||
        _filterParams['max_price'] != null) {
      active++;
    }

    int? parseInt(dynamic v) => v is int ? v : int.tryParse('$v');
    if (parseInt(_filterParams['colorId'] ?? _filterParams['colorsId']) !=
        null) {
      active++;
    }
    if (parseInt(_filterParams['stones'] ?? _filterParams['stones']) != null) {
      active++;
    }

    _filterParams.forEach((key, value) {
      if (key == 'min_price' || key == 'max_price') return;
      if (key == 'colorId' ||
          key == 'colorsId' ||
          key == 'stones' ||
          key == 'stones') {
        return;
      }

      if (value is List && value.isNotEmpty) {
        if (key == 'categories' &&
            widget.categoryId != null &&
            value.length == 1 &&
            value[0] == widget.categoryId) {
          return;
        }
        if (key == 'brands' &&
            widget.brandId != null &&
            value.length == 1 &&
            value[0] == widget.brandId) {
          return;
        }
        active++;
      }
    });

    return active > 0;
  }

  void _toggleSearch() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const SearchScreen()),
    );
  }

  // Enhanced sort handling with debouncing
  void _handleSortChange(String? value) {
    if (value == null || _isDisposed) return;

    // Cancel previous debounce timer
    _debounceTimer?.cancel();

    if (_sortingFailed && value != 'default_sorting') {
      _showSortingUnavailableDialog(value);
      return;
    }

    HapticFeedback.selectionClick();
    setState(() => _sortBy = value);

    // Debounce the API call
    _debounceTimer = Timer(const Duration(milliseconds: 500), () {
      if (!_isDisposed) {
        _currentPage = 1;
        _fetchProducts();
      }
    });
  }

  void _showSortingErrorSnackBar() {
    if (!mounted || _isDisposed) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(
              Icons.warning_amber_rounded,
              color: Colors.white,
              size: 20,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'sort_set_to_default'.tr(),
                style: kAppTextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w500,
                  fontSize: 14,
                ),
              ),
            ),
          ],
        ),
        backgroundColor: Colors.orange,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.all(16),
        duration: const Duration(seconds: 4),
      ),
    );
  }

  void _showErrorSnackBar(dynamic error) {
    if (!mounted || _isDisposed) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(
              Icons.error_outline_rounded,
              color: Colors.white,
              size: 20,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Failed to load products. Please try again.',
                style: kAppTextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w500,
                  fontSize: 14,
                ),
              ),
            ),
          ],
        ),
        backgroundColor: AppColors.error,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.all(16),
        duration: const Duration(seconds: 3),
        action: SnackBarAction(
          label: 'Retry',
          textColor: Colors.white,
          onPressed: () {
            _currentPage = 1;
            _sortingFailed = false;
            _fetchProducts();
          },
        ),
      ),
    );
  }

  void _showSortingUnavailableDialog(String attemptedSort) {
    if (_isDisposed) return;

    showDialog(
      context: context,
      builder:
          (context) => AlertDialog(
            backgroundColor: AppColors.getCardBackgroundColor(context),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: Row(
              children: [
                const Icon(Icons.sort_rounded, color: AppColors.primary),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'sorting_unAvailable'.tr(),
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
              'sort_set_to_default'.tr(),
              style: kAppTextStyle(
                fontSize: 14,
                color: AppColors.getSecondaryTextColor(context),
                height: 1.5,
              ),
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.of(context).pop();
                },
                child: Text(
                  'OK',
                  style: kAppTextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primary,
                  ),
                ),
              ),
              TextButton(
                onPressed: () {
                  Navigator.of(context).pop();
                  _sortingFailed = false;
                  setState(() => _sortBy = attemptedSort);
                  _currentPage = 1;
                  _fetchProducts();
                },
                child: Text(
                  'common.retry'.tr(),
                  style: kAppTextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primary,
                  ),
                ),
              ),
            ],
          ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);

    final isRtl = Directionality.of(context) == ui.TextDirection.rtl;
    final bool showBack =
        widget.categoryId != null ||
        widget.brandId != null ||
        (widget.categorySlug != null && widget.categorySlug!.isNotEmpty);

    return Scaffold(
      backgroundColor: AppColors.getBackgroundColor(context),
      body: CustomScrollView(
        controller: _scrollController,
        slivers: [
          // Modern App Bar
          SliverAppBar(
            expandedHeight: 80,
            floating: false,
            pinned: true,
            snap: false,
            elevation: 0,
            automaticallyImplyLeading: false,
            backgroundColor: Colors.transparent,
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
              child: ClipRRect(
                child: BackdropFilter(
                  filter: ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.1),
                    ),
                  ),
                ),
              ),
            ),
            leading:
                showBack
                    ? Container(
                      margin: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.3),
                        ),
                      ),
                      child: IconButton(
                        icon: const Icon(
                          Icons.arrow_back_ios_new_rounded,
                          color: Colors.white,
                          size: 20,
                        ),
                        onPressed: () {
                          HapticFeedback.lightImpact();
                          if (Navigator.canPop(context)) {
                            Navigator.pop(context);
                          } else {
                            Navigator.pushReplacement(
                              context,
                              MaterialPageRoute(
                                builder:
                                    (context) =>
                                        const MainScreen(initialIndex: 0),
                              ),
                            );
                          }
                        },
                      ),
                    )
                    : null,
            title: Text(
              widget.categoryName ?? 'explorer.title'.tr(),
              style: kAppTextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: AppColors.getPrimaryTextColor(context),
              ),
            ),
            actions: [
              // Search button
              GestureDetector(
                onTap: _toggleSearch,
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.3),
                    ),
                  ),
                  child: IconButton(
                    icon: const Icon(
                      Icons.search,
                      color: Colors.white,
                      size: 22,
                    ),
                    onPressed: () {
                      HapticFeedback.lightImpact();
                      _toggleSearch();
                    },
                  ),
                ),
              ),
              // Cart with badge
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
                          'assets/images/icons/cart.svg',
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
                              builder: (context) => const CartScreen(),
                            ),
                          );
                        },
                      ),
                    ),
                    if (_cartCount > 0)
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
                            _cartCount > 99 ? '99+' : _cartCount.toString(),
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
          ),

          // Filter and Sort Bar
          SliverToBoxAdapter(
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, -0.5),
                end: Offset.zero,
              ).animate(_filterSlideAnimation),
              child: Container(
                margin: const EdgeInsets.all(16),
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: AppColors.getCardBackgroundColor(context),
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.08),
                      blurRadius: 20,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        // Filter button
                        Expanded(
                          child: GestureDetector(
                            onTap: () async {
                              HapticFeedback.mediumImpact();
                              final categoryId =
                                  _filterParams['categories'] != null
                                      ? int.tryParse(
                                        _filterParams['categories'][0]
                                            .toString(),
                                      )
                                      : widget.categoryId;

                              final filterParams = await Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder:
                                      (context) => FilterScreen(
                                        categoryId: categoryId,
                                        initialFilters: _filterParams,
                                      ),
                                ),
                              );

                              if (filterParams != null) {
                                setState(() {
                                  _filterParams = filterParams;
                                  _title = 'explorer.title'.tr();
                                });
                                _currentPage = 1;
                                _fetchProducts();
                              }
                            },
                            child: Container(
                              height: 50,
                              decoration: BoxDecoration(
                                color:
                                    _hasActiveFilters
                                        ? AppColors.primary.withValues(
                                          alpha: 0.1,
                                        )
                                        : AppColors.getCardBackgroundColor(
                                          context,
                                        ),
                                borderRadius: BorderRadius.circular(15),
                                border: Border.all(
                                  color:
                                      _hasActiveFilters
                                          ? AppColors.primary
                                          : Colors.grey.withValues(alpha: 0.3),
                                ),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  SvgPicture.asset(
                                    'assets/images/icons/filter-solid.svg',
                                    width: 18,
                                    height: 18,
                                    colorFilter: ColorFilter.mode(
                                      _hasActiveFilters
                                          ? AppColors.primary
                                          : Colors.grey[600]!,
                                      BlendMode.srcIn,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    'explorer.filter'.tr(),
                                    style: kAppTextStyle(
                                      fontSize: 16,
                                      color:
                                          _hasActiveFilters
                                              ? AppColors.primary
                                              : AppColors.getPrimaryTextColor(
                                                context,
                                              ),
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  if (_hasActiveFilters) ...[
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppColors.primary,
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Text(
                                        '${_getActiveFilterCount()}',
                                        style: kAppTextStyle(
                                          fontSize: 12,
                                          color: Colors.white,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ),

                        const SizedBox(width: 12),

                        // Sort dropdown with error handling
                        Expanded(
                          child: Container(
                            height: 50,
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            decoration: BoxDecoration(
                              color:
                                  _sortingFailed
                                      ? Colors.orange.withValues(alpha: 0.1)
                                      : AppColors.getCardBackgroundColor(
                                        context,
                                      ),
                              borderRadius: BorderRadius.circular(15),
                              border: Border.all(
                                color:
                                    _sortingFailed
                                        ? Colors.orange.withValues(alpha: 0.3)
                                        : Colors.grey.withValues(alpha: 0.3),
                              ),
                            ),
                            child: Row(
                              children: [
                                if (_sortingFailed) ...[
                                  const Icon(
                                    Icons.warning_amber_rounded,
                                    color: Colors.orange,
                                    size: 16,
                                  ),
                                  const SizedBox(width: 8),
                                ],
                                Expanded(
                                  child: DropdownButtonHideUnderline(
                                    child: DropdownButton<String>(
                                      menuWidth: 250,
                                      value: _sortBy,
                                      isExpanded: true,
                                      isDense: true,
                                      icon: Icon(
                                        Icons.expand_more_rounded,
                                        color:
                                            _sortingFailed
                                                ? Colors.orange
                                                : Colors.grey[600],
                                      ),
                                      items:
                                          _sortOptions.entries.map((entry) {
                                            final isDisabled =
                                                _sortingFailed &&
                                                entry.key != 'default_sorting';
                                            return DropdownMenuItem<String>(
                                              value: entry.key,
                                              enabled: !isDisabled,
                                              child: Container(
                                                width: double.infinity,
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      vertical: 8,
                                                    ),
                                                child: Text(
                                                  entry.value,
                                                  style: kAppTextStyle(
                                                    fontSize: 13,
                                                    color:
                                                        isDisabled
                                                            ? Colors.grey[400]
                                                            : AppColors.getPrimaryTextColor(
                                                              context,
                                                            ),
                                                    fontWeight: FontWeight.w500,
                                                  ),
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  maxLines: 1,
                                                ),
                                              ),
                                            );
                                          }).toList(),
                                      onChanged: _handleSortChange,
                                      selectedItemBuilder: (
                                        BuildContext context,
                                      ) {
                                        return _sortOptions.entries.map((
                                          entry,
                                        ) {
                                          final isDisabled =
                                              _sortingFailed &&
                                              entry.key != 'default_sorting';
                                          return Container(
                                            width: double.infinity,
                                            alignment: Alignment.centerLeft,
                                            child: Text(
                                              entry.value,
                                              style: kAppTextStyle(
                                                fontSize: 13,
                                                color:
                                                    isDisabled
                                                        ? Colors.grey[400]
                                                        : AppColors.getPrimaryTextColor(
                                                          context,
                                                        ),
                                                fontWeight: FontWeight.w500,
                                              ),
                                              overflow: TextOverflow.ellipsis,
                                              maxLines: 1,
                                            ),
                                          );
                                        }).toList();
                                      },
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),

                        const SizedBox(width: 12),

                        // View toggle
                        ScaleTransition(
                          scale: _viewToggleAnimation,
                          child: Container(
                            height: 50,
                            width: 100,
                            decoration: BoxDecoration(
                              color: AppColors.getCardBackgroundColor(context),
                              borderRadius: BorderRadius.circular(15),
                              border: Border.all(
                                color: Colors.grey.withValues(alpha: 0.3),
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.05),
                                  blurRadius: 8,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: GestureDetector(
                                    onTap: () {
                                      HapticFeedback.selectionClick();
                                      setState(() => _isGridView = true);
                                    },
                                    child: Container(
                                      height: double.infinity,
                                      decoration: BoxDecoration(
                                        color:
                                            _isGridView
                                                ? AppColors.primary.withValues(
                                                  alpha: 0.1,
                                                )
                                                : null,
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Icon(
                                        Icons.grid_view_rounded,
                                        color:
                                            _isGridView
                                                ? AppColors.primary
                                                : Colors.grey[600],
                                        size: 20,
                                      ),
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: GestureDetector(
                                    onTap: () {
                                      HapticFeedback.selectionClick();
                                      setState(() => _isGridView = false);
                                    },
                                    child: Container(
                                      height: double.infinity,
                                      decoration: BoxDecoration(
                                        color:
                                            !_isGridView
                                                ? AppColors.primary.withValues(
                                                  alpha: 0.1,
                                                )
                                                : null,
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Icon(
                                        Icons.view_list_rounded,
                                        color:
                                            !_isGridView
                                                ? AppColors.primary
                                                : Colors.grey[600],
                                        size: 20,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),

                    // Results count and clear filters
                    if (!_isLoading && _error == null) ...[
                      const SizedBox(height: 16),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              'explorer.results_count'.tr(
                                namedArgs: {'count': _totalProducts.toString()},
                              ),
                              style: kAppTextStyle(
                                fontSize: 14,
                                color: AppColors.getPrimaryTextColor(context),
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                          Row(
                            children: [
                              if (_sortingFailed)
                                Container(
                                  margin: const EdgeInsets.only(right: 8),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.orange.withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: Colors.orange.withValues(
                                        alpha: 0.3,
                                      ),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.highlight_off,
                                        size: 12,
                                        color: Colors.orange[700],
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        'sort_disabled'.tr(),
                                        style: kAppTextStyle(
                                          fontSize: 11,
                                          color: Colors.orange[700],
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              if (_hasActiveFilters)
                                GestureDetector(
                                  onTap: () {
                                    HapticFeedback.lightImpact();
                                    setState(() {
                                      _filterParams.clear();
                                      if (widget.categoryId != null) {
                                        _filterParams['categories'] = [
                                          widget.categoryId,
                                        ];
                                      }
                                      if (widget.brandId != null) {
                                        _filterParams['brands'] = [
                                          widget.brandId,
                                        ];
                                      }
                                      _title =
                                          widget.categoryName ??
                                          'explorer.title'.tr();
                                      _currentPage = 1;
                                    });
                                    _fetchProducts();
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.primary.withValues(
                                        alpha: 0.1,
                                      ),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: AppColors.primary.withValues(
                                          alpha: 0.3,
                                        ),
                                      ),
                                    ),
                                    child: Text(
                                      'explorer.clear_filters'.tr(),
                                      style: kAppTextStyle(
                                        fontSize: 13,
                                        color: AppColors.primary,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),

          // Content area
          if (_isLoading)
            SliverToBoxAdapter(child: _buildModernLoadingState())
          else if (_error != null)
            SliverToBoxAdapter(child: _buildModernErrorState())
          else if (_products.isEmpty)
            SliverToBoxAdapter(child: _buildModernEmptyState())
          else if (_isGridView)
            _buildModernGridView()
          else
            _buildModernListView(),

          // Loading more indicator
          if (_isLoadingMore)
            SliverToBoxAdapter(
              child: Container(
                padding: const EdgeInsets.all(20),
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.getCardBackgroundColor(context),
                      borderRadius: BorderRadius.circular(25),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.1),
                          blurRadius: 10,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor: AlwaysStoppedAnimation<Color>(
                              AppColors.primary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          'Loading more...',
                          style: kAppTextStyle(
                            fontSize: 14,
                            color: AppColors.getPrimaryTextColor(context),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  int _getActiveFilterCount() {
    int count = 0;

    if (_filterParams['min_price'] != null ||
        _filterParams['max_price'] != null) {
      count++;
    }

    int? parseInt(dynamic v) => v is int ? v : int.tryParse('$v');
    if (parseInt(_filterParams['colorId'] ?? _filterParams['colorsId']) !=
        null) {
      count++;
    }
    if (parseInt(_filterParams['stones'] ?? _filterParams['stones']) != null) {
      count++;
    }

    _filterParams.forEach((key, value) {
      if ([
        'min_price',
        'max_price',
        'colorId',
        'colorsId',
        'stones',
      ].contains(key)) {
        return;
      }

      if (value is List && value.isNotEmpty) {
        if (key == 'categories' &&
            widget.categoryId != null &&
            value.length == 1 &&
            value[0] == widget.categoryId) {
          return;
        }
        if (key == 'brands' &&
            widget.brandId != null &&
            value.length == 1 &&
            value[0] == widget.brandId) {
          return;
        }
        count++;
      }
    });

    return count;
  }

  Widget _buildModernGridView() {
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      sliver: SliverGrid(
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          childAspectRatio: 0.7,
          crossAxisSpacing: 16,
          mainAxisSpacing: 16,
        ),
        delegate: SliverChildBuilderDelegate((context, index) {
          final product = _products[index];
          final pid = product.id;

          final ratingAvgFromCache = _ratingAvg[pid];
          final ratingCountFromCache = _ratingCount[pid];

          return _buildOptimizedProductCard(
            product: product,
            isGridView: true,
            index: index,
          );
        }, childCount: _products.length),
      ),
    );
  }

  Widget _buildModernListView() {
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      sliver: SliverList(
        delegate: SliverChildBuilderDelegate((context, index) {
          final product = _products[index];
          final pid = product.id;

          final ratingAvgFromCache = _ratingAvg[pid];
          final ratingCountFromCache = _ratingCount[pid];

          return Container(
            margin: const EdgeInsets.only(bottom: 16),
            child: _buildOptimizedProductCard(
              product: product,
              isGridView: false,
              index: index,
            ),
          );
        }, childCount: _products.length),
      ),
    );
  }

  void _navigateToProductDetail(Product product) async {
    if (_isDisposed) return;

    HapticFeedback.lightImpact();

    // Prepare product data for faster detail loading
    final args =
        (widget.categorySlug != null && widget.categorySlug!.isNotEmpty)
            ? {'id': product.id}
            : {'slug': product.slug};

    // Pre-cache product data to reduce detail screen loading time
    await ProductService.addToRecentlyViewed({
      'id': product.id,
      'slug': product.slug,
      'name': product.name,
      'image': product.imageUrl,
      'price': product.price,
    });

    if (!mounted || _isDisposed) return;

    final result = await Navigator.push(
      context,
      PageRouteBuilder(
        pageBuilder:
            (context, animation, secondaryAnimation) =>
                ProductDetailScreen(product: args),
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

    // Update rating cache if returned from detail screen
    if (result is Map && result['pid'] == product.id && !_isDisposed) {
      final avg = (result['avg'] as num?)?.toDouble();
      final count = (result['count'] as num?)?.toInt();
      if (avg != null && count != null && mounted) {
        setState(() {
          _ratingAvg[product.id] = avg;
          _ratingCount[product.id] = count;
        });
      }
    }
  }

  Widget _buildOptimizedProductCard({
    required Product product,
    required bool isGridView,
    required int index,
  }) {
    final pid = product.id;
    final ratingAvg = _ratingAvg[pid];
    final ratingCount = _ratingCount[pid];

    return Container(
      decoration: BoxDecoration(
        color: AppColors.getCardBackgroundColor(context),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 15,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => _navigateToProductDetail(product),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child:
                isGridView
                    ? _buildGridContent(product, ratingAvg, ratingCount)
                    : _buildListContent(product, ratingAvg, ratingCount),
          ),
        ),
      ),
    );
  }

  Widget _buildModernProductCard({
    required Product product,
    double? ratingAvgFromCache,
    int? ratingCountFromCache,
    required bool isGridView,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.getCardBackgroundColor(context),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 15,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () async {
            HapticFeedback.lightImpact();
            final args =
                (widget.categorySlug != null && widget.categorySlug!.isNotEmpty)
                    ? {'id': product.id}
                    : {'slug': product.slug};

            final result = await Navigator.push(
              context,
              PageRouteBuilder(
                pageBuilder:
                    (context, animation, secondaryAnimation) =>
                        ProductDetailScreen(product: args),
                transitionsBuilder: (
                  context,
                  animation,
                  secondaryAnimation,
                  child,
                ) {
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

            if (result is Map && result['pid'] == product.id) {
              final avg = (result['avg'] as num?)?.toDouble();
              final count = (result['count'] as num?)?.toInt();
              if (avg != null && count != null && mounted) {
                setState(() {
                  _ratingAvg[product.id] = avg;
                  _ratingCount[product.id] = count;
                });
              }
            }
          },
          child: Padding(
            padding: const EdgeInsets.all(16),
            child:
                isGridView
                    ? _buildGridContent(
                      product,
                      ratingAvgFromCache,
                      ratingCountFromCache,
                    )
                    : _buildListContent(
                      product,
                      ratingAvgFromCache,
                      ratingCountFromCache,
                    ),
          ),
        ),
      ),
    );
  }

  Widget _buildGridContent(
    Product product,
    double? ratingAvg,
    int? ratingCount,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Product image with hero animation
        Expanded(
          flex: 3,
          child: Hero(
            tag: 'product_image_${product.id}',
            child: Container(
              width: double.infinity,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                color: AppColors.getSkeletonColor(context),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: AppNetworkImage(
                  product.getThumbnailUrl(),
                  fit: BoxFit.cover,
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
                product.nameFor(context.locale),
                style: kAppTextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.getPrimaryTextColor(context),
                  height: 1.3,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),

              const SizedBox(height: 6),

              // Rating
              Row(
                children: [
                  const Icon(Icons.star_rounded, color: Colors.amber, size: 16),
                  const SizedBox(width: 4),
                  Text(
                    ratingAvg?.toStringAsFixed(1) ?? '0.0',
                    style: kAppTextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: AppColors.getSecondaryTextColor(context),
                    ),
                  ),
                  if (ratingCount != null && ratingCount > 0) ...[
                    const SizedBox(width: 4),
                    Text(
                      '($ratingCount)',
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
                    Row(
                      children: [
                        Text(
                          product.priceFormatted,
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

                    // Original Price (if exists)
                    if (product.originalPrice != null &&
                        product.originalPrice! > product.price) ...[
                      const SizedBox(width: 8),
                      Row(
                        children: [
                          Text(
                            product.originalPriceFormatted,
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
              if (product.store?.name != null) ...[
                const SizedBox(height: 4),
                Text(
                  product.store!.name,
                  style: kAppTextStyle(
                    fontSize: 11,
                    color: AppColors.getHintTextColor(context),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildListContent(
    Product product,
    double? ratingAvg,
    int? ratingCount,
  ) {
    return Row(
      children: [
        // Product image
        Hero(
          tag: 'product_image_${product.id}',
          child: Container(
            width: 100,
            height: 100,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              color: AppColors.getSkeletonColor(context),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: AppNetworkImage(
                product.getThumbnailUrl(),
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) {
                  return Container(
                    color: AppColors.getSkeletonColor(context),
                    child: Icon(
                      Icons.image_not_supported_outlined,
                      color: AppColors.getHintTextColor(context),
                      size: 30,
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
              Text(
                product.nameFor(context.locale),
                style: kAppTextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: AppColors.getPrimaryTextColor(context),
                  height: 1.3,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),

              const SizedBox(height: 8),

              Row(
                children: [
                  const Icon(Icons.star_rounded, color: Colors.amber, size: 18),
                  const SizedBox(width: 4),
                  Text(
                    ratingAvg?.toStringAsFixed(1) ?? '0.0',
                    style: kAppTextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: AppColors.getSecondaryTextColor(context),
                    ),
                  ),
                  if (ratingCount != null && ratingCount > 0) ...[
                    const SizedBox(width: 4),
                    Text(
                      '($ratingCount)',
                      style: kAppTextStyle(
                        fontSize: 12,
                        color: AppColors.getHintTextColor(context),
                      ),
                    ),
                  ],
                ],
              ),

              const SizedBox(height: 8),

              Directionality(
                textDirection: Directionality.of(context),
                child: Row(
                  children: [
                    // Main Price with Riyal Symbol
                    Row(
                      children: [
                        Text(
                          product.priceFormatted,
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
                    if (product.originalPrice != null &&
                        product.originalPrice! > product.price) ...[
                      const SizedBox(width: 12),
                      Row(
                        children: [
                          Text(
                            product.originalPriceFormatted,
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

              if (product.store?.name != null) ...[
                const SizedBox(height: 6),
                Text(
                  context.tr(
                    'product.by_seller',
                    namedArgs: {'seller': product.store!.name},
                  ),
                  style: kAppTextStyle(
                    fontSize: 12,
                    color: AppColors.getHintTextColor(context),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildModernLoadingState() {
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
      height: _isGridView ? 280 : 120,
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
          width: 88,
          height: 88,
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

  Widget _buildModernErrorState() {
    return Container(
      padding: const EdgeInsets.all(32),
      child: Center(
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(24),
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
              'explorer.error_loading'.tr(),
              style: kAppTextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: AppColors.getPrimaryTextColor(context),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'something_went_wrong_while_loading_products'.tr(),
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
                _currentPage = 1;
                _sortingFailed = false; // Reset sorting failure flag
                _fetchProducts();
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 32,
                  vertical: 16,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(25),
                ),
                elevation: 0,
              ),
              icon: const Icon(Icons.refresh_rounded),
              label: Text(
                'explorer.retry'.tr(),
                style: kAppTextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildModernEmptyState() {
    return Container(
      padding: const EdgeInsets.all(32),
      child: Center(
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: AppColors.getHintTextColor(
                  context,
                ).withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.search_off_rounded,
                size: 48,
                color: AppColors.getHintTextColor(context),
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'explorer.no_products'.tr(),
              style: kAppTextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: AppColors.getPrimaryTextColor(context),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'try_adjusting_your_filters'.tr(),
              style: kAppTextStyle(
                fontSize: 14,
                color: AppColors.getSecondaryTextColor(context),
              ),
              textAlign: TextAlign.center,
            ),
            if (_hasActiveFilters) ...[
              const SizedBox(height: 24),
              ElevatedButton.icon(
                onPressed: () {
                  HapticFeedback.lightImpact();
                  setState(() {
                    _filterParams.clear();
                    if (widget.categoryId != null) {
                      _filterParams['categories'] = [widget.categoryId];
                    }
                    if (widget.brandId != null) {
                      _filterParams['brands'] = [widget.brandId];
                    }
                    _title = widget.categoryName ?? 'explorer.title'.tr();
                    _currentPage = 1;
                  });
                  _fetchProducts();
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                  elevation: 0,
                ),
                icon: const Icon(Icons.clear_all_rounded),
                label: Text(
                  'explorer.clear_filters'.tr(),
                  style: kAppTextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
