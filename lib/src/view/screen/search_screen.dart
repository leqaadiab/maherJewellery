// lib/src/view/screen/search_screen.dart
import 'dart:async';
import 'dart:ui' as ui;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/svg.dart';
import 'package:martfury/src/model/product.dart';
import 'package:martfury/src/service/product_service.dart';
import 'package:martfury/src/theme/app_colors.dart';
import 'package:martfury/src/theme/app_fonts.dart';
import 'package:martfury/src/view/screen/product_detail_screen.dart';
import 'package:martfury/src/view/widget/product_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final TextEditingController _searchController = TextEditingController();
  final ProductService _productService = ProductService();

  List<Product> _products = [];
  bool _isLoading = false;
  Timer? _debounce;

  // Cache for ratings
  final Map<int, double> _ratingAvg = {};
  final Map<int, int> _ratingCount = {};

  // Recent searches
  List<String> _recentSearches = [];
  static const String _recentSearchesKey = 'recent_searches';
  static const int _maxRecentSearches = 5;

  @override
  void initState() {
    super.initState();
    _searchController.addListener(_onSearchChanged);
    _loadRecentSearches();
  }

  @override
  void dispose() {
    _searchController.removeListener(_onSearchChanged);
    _searchController.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  // ===== Recent searches persistence =====
  Future<void> _loadRecentSearches() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _recentSearches = prefs.getStringList(_recentSearchesKey) ?? [];
    });
  }

  Future<void> _saveRecentSearch(String query) async {
    final q = query.trim();
    if (q.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();

    final list = [..._recentSearches];
    list.remove(q);
    list.insert(0, q);
    final capped =
        (list.length > _maxRecentSearches)
            ? list.sublist(0, _maxRecentSearches)
            : list;

    if (!mounted) return;
    setState(() => _recentSearches = capped);
    await prefs.setStringList(_recentSearchesKey, capped);
  }

  Future<void> _clearRecentSearch(String query) async {
    final prefs = await SharedPreferences.getInstance();
    final list = [..._recentSearches]..remove(query);
    if (!mounted) return;
    setState(() => _recentSearches = list);
    await prefs.setStringList(_recentSearchesKey, list);
  }

  Future<void> _clearAllRecentSearches() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() => _recentSearches = []);
    await prefs.remove(_recentSearchesKey);
  }

  // ===== Ratings hydration =====
  Future<void> _hydrateRatings(List<Product> products) async {
    final futures = <Future>[];
    for (final p in products.take(12)) {
      final id = p.id;
      if (_ratingAvg.containsKey(id)) continue;

      futures.add(
        _productService.getRatingForProductCached(id).then((r) {
          if (!mounted || r == null) return;
          setState(() {
            _ratingAvg[id] = (r['avg'] as num).toDouble();
            _ratingCount[id] = (r['count'] as num).toInt();
          });
        }),
      );
    }
    if (futures.isNotEmpty) {
      await Future.wait(futures);
    }
  }

  // ===== Search logic =====
  void _onSearchChanged() {
    if (_debounce?.isActive ?? false) _debounce!.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), () {
      final q = _searchController.text.trim();
      if (q.isNotEmpty) {
        _searchProducts(q);
      } else {
        if (mounted) setState(() => _products = []);
      }
    });
  }

  Future<void> _searchProducts(String rawQuery) async {
    final query = rawQuery.trim();
    if (query.isEmpty) {
      if (mounted) setState(() => _products = []);
      return;
    }

    if (mounted) setState(() => _isLoading = true);

    try {
      // يطابق الموقع: POST /api/products/search?limit=10&page=1  مع body { "name": query }
      final res = await _productService.searchDashboardProducts(
        filter: {'name': query},
        page: 1,
        limit: 10,
      );

      final List<Product> items = List<Product>.from(res['data'] as List);

      if (!mounted) return;
      setState(() {
        _products = items;
        _isLoading = false;
      });

      // Hydrate ratings for first batch (non-blocking)
      // ignore: unawaited_futures
      _hydrateRatings(items);

      if (items.isNotEmpty) {
        await _saveRecentSearch(query);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('حصل خطأ أثناء البحث: $e')));
    }
  }

  void _onRecentSearchSelected(String query) {
    _searchController.text = query;
    _searchProducts(query);
  }

  // ===== UI =====
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.getBackgroundColor(context),
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new, color: Colors.black),
          onPressed: () => Navigator.of(context).pop(),
        ),
        titleSpacing: 0,
        title: Container(
          height: 40,
          margin: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: AppColors.getSurfaceColor(context),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              if (Directionality.of(context) == ui.TextDirection.rtl) ...[
                // RTL: TextField أولاً ثم زر البحث يسار
                Expanded(
                  child: TextField(
                    controller: _searchController,
                    autofocus: true,
                    textAlignVertical: TextAlignVertical.center,
                    textAlign: TextAlign.right,
                    style: kAppTextStyle(
                      color: AppColors.getPrimaryTextColor(context),
                    ),
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: 'common.search_placeholder'.tr(),
                      hintStyle: kAppTextStyle(
                        color: AppColors.getHintTextColor(context),
                      ),
                      border: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      contentPadding: const EdgeInsets.only(
                        left: 12,
                        right: 12,
                      ),
                    ),
                    onSubmitted: (v) {
                      final q = v.trim();
                      if (q.isNotEmpty) _searchProducts(q);
                    },
                  ),
                ),
                Container(
                  height: 40,
                  width: 48,
                  decoration: BoxDecoration(
                    color:
                        Theme.of(context).brightness == Brightness.dark
                            ? AppColors.darkCardBackground
                            : Colors.black,
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(8),
                      bottomLeft: Radius.circular(8),
                    ),
                  ),
                  child: IconButton(
                    icon: SvgPicture.asset(
                      'assets/images/icons/search.svg',
                      width: 20,
                      height: 20,
                      colorFilter: const ColorFilter.mode(
                        Colors.white,
                        BlendMode.srcIn,
                      ),
                    ),
                    onPressed: () {
                      final q = _searchController.text.trim();
                      if (q.isNotEmpty) _searchProducts(q);
                    },
                  ),
                ),
              ] else ...[
                // LTR: TextField أولاً ثم زر البحث يمين
                Expanded(
                  child: TextField(
                    controller: _searchController,
                    autofocus: true,
                    textAlignVertical: TextAlignVertical.center,
                    textAlign: TextAlign.left,
                    style: kAppTextStyle(
                      color: AppColors.getPrimaryTextColor(context),
                    ),
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: 'common.search_placeholder'.tr(),
                      hintStyle: kAppTextStyle(
                        color: AppColors.getHintTextColor(context),
                      ),
                      border: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      contentPadding: const EdgeInsets.only(left: 15),
                    ),
                    onSubmitted: (v) {
                      final q = v.trim();
                      if (q.isNotEmpty) _searchProducts(q);
                    },
                  ),
                ),
                Container(
                  height: 40,
                  width: 48,
                  decoration: BoxDecoration(
                    color:
                        Theme.of(context).brightness == Brightness.dark
                            ? AppColors.darkCardBackground
                            : Colors.black,
                    borderRadius: const BorderRadius.only(
                      topRight: Radius.circular(8),
                      bottomRight: Radius.circular(8),
                    ),
                  ),
                  child: IconButton(
                    icon: SvgPicture.asset(
                      'assets/images/icons/search.svg',
                      width: 20,
                      height: 20,
                      colorFilter: const ColorFilter.mode(
                        Colors.white,
                        BlendMode.srcIn,
                      ),
                    ),
                    onPressed: () {
                      final q = _searchController.text.trim();
                      if (q.isNotEmpty) _searchProducts(q);
                    },
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_isLoading) return _buildLoadingState();

    if (_products.isEmpty) {
      return _searchController.text.trim().isEmpty
          ? _buildInitialState()
          : _buildNoResultsState();
    }

    return Column(
      children: [
        // Results count
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: Text(
            'explorer.results_count'.tr(
              namedArgs: {'count': _products.length.toString()},
            ),
            style: kAppTextStyle(
              fontSize: 13,
              color: AppColors.getSecondaryTextColor(context),
            ),
          ),
        ),
        // Products grid
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.all(16),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 16,
              mainAxisSpacing: 16,
              childAspectRatio: 0.67,
            ),
            itemCount: _products.length,
            itemBuilder: (context, index) {
              final product = _products[index];
              final pid = product.id;

              final ratingAvgFromCache = _ratingAvg[pid];
              final ratingCountFromCache = _ratingCount[pid];

              return ProductCard(
                imageUrl: product.getThumbnailUrl(),
                title: product.name,
                price: product.price,
                originalPrice: product.originalPrice ?? 0,
                priceFormatted: product.priceFormatted,
                originalPriceFormatted: product.originalPriceFormatted,
                // لا نعرض صف النجوم لو القيمة غير متاحة
                rating:
                    ratingAvgFromCache ??
                    (product.reviewsAvg! > 0 ? product.reviewsAvg : null),
                reviewsCount:
                    ratingCountFromCache ??
                    (product.reviewsCount > 0 ? product.reviewsCount : null),
                seller: product.store?.name,
                onTap: () async {
                  // افتح التفاصيل
                  final result = await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder:
                          (_) =>
                              ProductDetailScreen(product: {'id': product.id}),
                    ),
                  );

                  // لو رجع متوسط/عدد جديدين، حدّث الكاش والواجهة
                  if (result is Map && result['pid'] == product.id) {
                    final avg = (result['avg'] as num?)?.toDouble();
                    final count = (result['count'] as num?)?.toInt();
                    if (avg != null && count != null && mounted) {
                      setState(() {
                        _ratingAvg[product.id] = avg;
                        _ratingCount[product.id] = count;
                      });
                    }
                  } else {
                    // أو هات القيم للكارت ده لو لسه مش موجودة
                    if (!_ratingAvg.containsKey(product.id)) {
                      final r = await _productService.getRatingForProductCached(
                        product.id,
                      );
                      if (r != null && mounted) {
                        setState(() {
                          _ratingAvg[product.id] = (r['avg'] as num).toDouble();
                          _ratingCount[product.id] =
                              (r['count'] as num).toInt();
                        });
                      }
                    }
                  }
                },
              );
            },
          ),
        ),
      ],
    );
  }

  // ===== States =====
  Widget _buildLoadingState() {
    return GridView.builder(
      padding: const EdgeInsets.all(16),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 16,
        mainAxisSpacing: 16,
        childAspectRatio: 0.7,
      ),
      itemCount: 6,
      itemBuilder: (context, index) => _buildProductCardSkeleton(),
    );
  }

  Widget _buildProductCardSkeleton() {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.getCardBackgroundColor(context),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Image skeleton
          ClipRRect(
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(8),
              topRight: Radius.circular(8),
            ),
            child: Container(
              width: double.infinity,
              height: 120,
              color: AppColors.getSkeletonColor(context),
            ),
          ),
          // Content skeleton
          Padding(
            padding: const EdgeInsets.all(8.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Title skeleton
                Container(
                  width: double.infinity,
                  height: 14,
                  decoration: BoxDecoration(
                    color: AppColors.getSkeletonColor(context),
                    borderRadius: BorderRadius.circular(7),
                  ),
                ),
                const SizedBox(height: 8),
                // Price skeleton
                Container(
                  width: 80,
                  height: 16,
                  decoration: BoxDecoration(
                    color: AppColors.getSkeletonColor(context),
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                const SizedBox(height: 4),
                // Original price skeleton
                Container(
                  width: 60,
                  height: 12,
                  decoration: BoxDecoration(
                    color: AppColors.getSkeletonColor(context),
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
                const SizedBox(height: 8),
                // Rating skeleton
                Row(
                  children: [
                    Container(
                      width: 16,
                      height: 16,
                      decoration: BoxDecoration(
                        color: AppColors.getSkeletonColor(context),
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Container(
                      width: 30,
                      height: 12,
                      decoration: BoxDecoration(
                        color: AppColors.getSkeletonColor(context),
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Container(
                      width: 40,
                      height: 12,
                      decoration: BoxDecoration(
                        color: AppColors.getSkeletonColor(context),
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                // Seller skeleton
                Container(
                  width: 70,
                  height: 12,
                  decoration: BoxDecoration(
                    color: AppColors.getSkeletonColor(context),
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInitialState() {
    if (_recentSearches.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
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
                  Icons.search,
                  size: 64,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'common.search_for_products'.tr(),
                style: kAppTextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                  color: AppColors.getPrimaryTextColor(context),
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                'Type in the search bar above to find products',
                style: kAppTextStyle(
                  fontSize: 14,
                  color: AppColors.getSecondaryTextColor(context),
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'common.recent_searches'.tr(),
                  style: kAppTextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: AppColors.getPrimaryTextColor(context),
                  ),
                ),
              ),
              TextButton(
                onPressed: _clearAllRecentSearches,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  'common.clear_recent_searches'.tr(),
                  style: kAppTextStyle(fontSize: 12, color: AppColors.primary),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            itemCount: _recentSearches.length,
            itemBuilder: (context, index) {
              final query = _recentSearches[index];
              return ListTile(
                leading: const Icon(Icons.history, color: AppColors.primary),
                title: Text(
                  query,
                  style: kAppTextStyle(
                    color: AppColors.getPrimaryTextColor(context),
                  ),
                ),
                trailing: IconButton(
                  icon: Icon(
                    Icons.close,
                    size: 20,
                    color: AppColors.getSecondaryTextColor(context),
                  ),
                  onPressed: () => _clearRecentSearch(query),
                  tooltip: 'common.clear_recent_search_item'.tr(),
                ),
                onTap: () => _onRecentSearchSelected(query),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildNoResultsState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(32),
              decoration: BoxDecoration(
                color: AppColors.getSkeletonColor(
                  context,
                ).withValues(alpha: 0.3),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.search_off,
                size: 64,
                color: AppColors.getSecondaryTextColor(context),
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'common.no_products_found'.tr(),
              style: kAppTextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w600,
                color: AppColors.getPrimaryTextColor(context),
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'We couldn\'t find any products matching "${_searchController.text}"',
              style: kAppTextStyle(
                fontSize: 14,
                color: AppColors.getSecondaryTextColor(context),
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            Text(
              'Try searching with different keywords or check your spelling',
              style: kAppTextStyle(
                fontSize: 12,
                color: AppColors.getHintTextColor(context),
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
