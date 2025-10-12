// PART 1: Core class definition and helper methods

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:martfury/src/controller/home_controller.dart';
import 'package:martfury/src/model/brand.dart';
import 'package:martfury/src/model/category.dart';
import 'package:martfury/src/service/product_service.dart';
import 'package:martfury/src/theme/app_colors.dart';
import 'package:martfury/src/theme/app_fonts.dart';
import 'package:martfury/src/view/screen/main_screen.dart';
import 'package:martfury/src/view/screen/product_detail_screen.dart';
import 'package:martfury/src/view/screen/product_screen.dart';
import 'package:martfury/src/view/screen/webview_screen.dart';
import 'package:martfury/src/view/widget/countdown_timer.dart';
import 'package:martfury/src/view/widget/header.dart';
import 'package:martfury/src/view/widget/product_slider.dart';

import '../../utils/app_network_image.dart';
import '../widget/hero_carousel.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with TickerProviderStateMixin {
  final ScrollController _scrollController = ScrollController();
  final PageController _categoriesPageController = PageController();
  final PageController _flashSalePageController = PageController();

  late AnimationController _headerAnimationController;
  late AnimationController _fabAnimationController;
  late Animation<double> _headerAnimation;
  late Animation<double> _fabAnimation;

  bool _isHeaderCollapsed = false;
  int _currentCategoryPage = 0;
  int _currentFlashSalePage = 0;
  bool _showScrollToTop = false;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);

    _headerAnimationController = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );

    _fabAnimationController = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );

    _headerAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _headerAnimationController,
        curve: Curves.easeInOut,
      ),
    );

    _fabAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _fabAnimationController,
        curve: Curves.elasticOut,
      ),
    );
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _categoriesPageController.dispose();
    _flashSalePageController.dispose();
    _headerAnimationController.dispose();
    _fabAnimationController.dispose();
    super.dispose();
  }

  final List<HeroSlide> _heroSlides = const [
    HeroSlide.video('assets/images/imageSlide3.mp4'),
    HeroSlide.image('assets/images/imageSlide6.jpg'),
    HeroSlide.image('assets/images/imageSlide5.jpg'),
    HeroSlide.image('assets/images/imageSlide7.jpg'),
  ];

  void _onScroll() {
    final offset = _scrollController.offset;

    if (offset > 100 && !_isHeaderCollapsed) {
      setState(() => _isHeaderCollapsed = true);
      _headerAnimationController.forward();
    } else if (offset <= 100 && _isHeaderCollapsed) {
      setState(() => _isHeaderCollapsed = false);
      _headerAnimationController.reverse();
    }

    if (offset > 300 && !_showScrollToTop) {
      setState(() => _showScrollToTop = true);
      _fabAnimationController.forward();
    } else if (offset <= 300 && _showScrollToTop) {
      setState(() => _showScrollToTop = false);
      _fabAnimationController.reverse();
    }
  }

  void _scrollToTop() {
    _scrollController.animateTo(
      0,
      duration: const Duration(milliseconds: 800),
      curve: Curves.easeOutCubic,
    );
  }

  void _navigateToProduct(
    BuildContext context,
    Map<String, dynamic> product,
  ) async {
    await ProductService.addToRecentlyViewed({
      'id': product['id'],
      'slug': product['slug'],
      'image':
          product['image_with_sizes']?['small']?[0] ??
          product['image_url'] ??
          '',
    });

    if (context.mounted) {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder:
              (context) =>
                  ProductDetailScreen(product: {'slug': product['slug']}),
        ),
      );
    }
  }

  // Simple responsive grid columns
  int _getGridColumns(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    if (width > 768) return 4; // Tablet
    return 3; // Phone
  }

  // Hero Section - Auto height with aspect ratio
  Widget _buildHeroSection(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 24),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: AspectRatio(
          aspectRatio: 16 / 9, // Maintains aspect ratio instead of fixed height
          child: HeroCarousel(
            slides: _heroSlides,
            height: double.infinity, // Let AspectRatio control height
            borderRadius: 20,
            autoPlay: true,
            autoPlayInterval: const Duration(seconds: 5),
            accent: AppColors.primary,
            overlayFrom: Colors.black.withValues(alpha: 0.3),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16),
          ),
        ),
      ),
    );
  }

  // Section Header
  Widget _buildSectionHeader(
    BuildContext context,
    String title,
    String? pageInfo,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: kAppTextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: AppColors.getPrimaryTextColor(context),
              ),
            ),
          ),
          if (pageInfo != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                pageInfo,
                style: kAppTextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.primary,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCategoriesSection(
    BuildContext context,
    HomeController controller,
  ) {
    return Obx(() {
      if (controller.isLoading.value) return _buildCategoriesSkeleton();
      if (controller.featuredCategories.isEmpty) return const SizedBox.shrink();

      final columns = _getGridColumns(context);
      final itemsPerPage = columns * 2;
      final totalPages =
          controller.featuredCategories.isNotEmpty
              ? (controller.featuredCategories.length / itemsPerPage).ceil()
              : 1;

      // Ensure valid page range
      if (_currentCategoryPage >= totalPages) {
        _currentCategoryPage = 0;
      }

      return Container(
        margin: const EdgeInsets.only(bottom: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildSectionHeader(
              context,
              context.tr('home.featured_categories'),
              totalPages > 1 ? '${_currentCategoryPage + 1}/$totalPages' : null,
            ),
            const SizedBox(height: 16),

            // Safe page content builder
            Builder(
              builder: (context) {
                final startIndex = _currentCategoryPage * itemsPerPage;
                final endIndex = (startIndex + itemsPerPage).clamp(
                  0,
                  controller.featuredCategories.length,
                );

                if (startIndex >= controller.featuredCategories.length) {
                  return const SizedBox.shrink();
                }

                final pageCategories = controller.featuredCategories.sublist(
                  startIndex,
                  endIndex,
                );

                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final availableWidth = constraints.maxWidth;
                      final itemWidth =
                          availableWidth > 0
                              ? (availableWidth - (8 * (columns - 1))) / columns
                              : 100.0;

                      return Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children:
                            pageCategories
                                .map(
                                  (category) => SizedBox(
                                    width:
                                        itemWidth.isFinite && itemWidth > 0
                                            ? itemWidth
                                            : 100.0,
                                    child: _buildCategoryCard(
                                      context,
                                      category,
                                    ),
                                  ),
                                )
                                .toList(),
                      );
                    },
                  ),
                );
              },
            ),

            if (totalPages > 1) ...[
              const SizedBox(height: 16),
              // FIXED: Don't use spread operator here
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    onPressed:
                        _currentCategoryPage > 0
                            ? () => setState(() => _currentCategoryPage--)
                            : null,
                    icon: const Icon(Icons.arrow_back_ios, size: 16),
                  ),
                  // Call the method directly, don't spread it
                  _buildPageIndicators(totalPages, _currentCategoryPage),
                  IconButton(
                    onPressed:
                        _currentCategoryPage < totalPages - 1
                            ? () => setState(() => _currentCategoryPage++)
                            : null,
                    icon: const Icon(Icons.arrow_forward_ios, size: 16),
                  ),
                ],
              ),
            ],
          ],
        ),
      );
    });
  }

  // Updated page indicators to return individual widgets for spreading (if needed elsewhere)
  List<Widget> _buildPageIndicatorsList(int totalPages, int currentPage) {
    return List.generate(totalPages, (index) {
      final isActive = currentPage == index;
      return GestureDetector(
        onTap: () => setState(() => _currentCategoryPage = index),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          margin: const EdgeInsets.symmetric(horizontal: 4),
          width: isActive ? 24 : 8,
          height: 8,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(4),
            color:
                isActive
                    ? AppColors.primary
                    : AppColors.getBorderColor(context),
          ),
        ),
      );
    });
  }

  // Original page indicators method (returns Row)
  Widget _buildPageIndicators(int totalPages, int currentPage) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(totalPages, (index) {
        final isActive = currentPage == index;
        return GestureDetector(
          onTap: () => setState(() => _currentCategoryPage = index),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            margin: const EdgeInsets.symmetric(horizontal: 4),
            width: isActive ? 24 : 8,
            height: 8,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(4),
              color:
                  isActive
                      ? AppColors.primary
                      : AppColors.getBorderColor(context),
            ),
          ),
        );
      }),
    );
  }

  // Alternative: If you want to spread page indicators, use this version
  Widget _buildCategoriesSectionWithSpread(
    BuildContext context,
    HomeController controller,
  ) {
    return Obx(() {
      if (controller.isLoading.value) return _buildCategoriesSkeleton();
      if (controller.featuredCategories.isEmpty) return const SizedBox.shrink();

      final columns = _getGridColumns(context);
      final itemsPerPage = columns * 2;
      final totalPages =
          controller.featuredCategories.isNotEmpty
              ? (controller.featuredCategories.length / itemsPerPage).ceil()
              : 1;

      return Container(
        margin: const EdgeInsets.only(bottom: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildSectionHeader(
              context,
              context.tr('home.featured_categories'),
              totalPages > 1 ? '${_currentCategoryPage + 1}/$totalPages' : null,
            ),
            const SizedBox(height: 16),

            // Content here...
            if (totalPages > 1) ...[
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    onPressed:
                        _currentCategoryPage > 0
                            ? () => setState(() => _currentCategoryPage--)
                            : null,
                    icon: const Icon(Icons.arrow_back_ios, size: 16),
                  ),
                  // NOW you can spread because _buildPageIndicatorsList returns List<Widget>
                  ..._buildPageIndicatorsList(totalPages, _currentCategoryPage),
                  IconButton(
                    onPressed:
                        _currentCategoryPage < totalPages - 1
                            ? () => setState(() => _currentCategoryPage++)
                            : null,
                    icon: const Icon(Icons.arrow_forward_ios, size: 16),
                  ),
                ],
              ),
            ],
          ],
        ),
      );
    });
  }
  // Safe grid columns calculation

  // Updated category card with safe aspect ratio
  Widget _buildCategoryCard(BuildContext context, Category category) {
    return GestureDetector(
      onTap:
          () => Navigator.push(
            context,
            MaterialPageRoute(
              builder:
                  (_) => MainScreen(
                    initialIndex: 2,
                    productScreen: ProductScreen(
                      categoryId: category.id,
                      categoryName: category.nameFor(context.locale),
                      categorySlug: category.slug,
                    ),
                  ),
            ),
          ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Safe aspect ratio container
          LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              final height = width.isFinite && width > 0 ? width : 100.0;

              return SizedBox(
                width: width,
                height: height,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child:
                      category.imageWithSizes?.medium != null
                          ? AppNetworkImage(
                            category.imageWithSizes!.medium,
                            fit: BoxFit.cover,
                            width: double.infinity,
                            height: double.infinity,
                          )
                          : Container(
                            color: AppColors.getSurfaceColor(context),
                            child: const Icon(Icons.category_outlined),
                          ),
                ),
              );
            },
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              category.nameFor(context.locale),
              maxLines: 2,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: kAppTextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: AppColors.getSecondaryTextColor(context),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Alternative simple version without pagination (most reliable)
  Widget _buildCategoriesSectionSimple(
    BuildContext context,
    HomeController controller,
  ) {
    return Obx(() {
      if (controller.isLoading.value) return _buildCategoriesSkeleton();
      if (controller.featuredCategories.isEmpty) return const SizedBox.shrink();

      final columns = _getGridColumns(context);

      return Container(
        margin: const EdgeInsets.only(bottom: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildSectionHeader(
              context,
              context.tr('home.featured_categories'),
              null,
            ),
            const SizedBox(height: 16),

            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final availableWidth = constraints.maxWidth;
                  final itemWidth =
                      availableWidth > 0
                          ? (availableWidth - (8 * (columns - 1))) / columns
                          : 100.0;

                  return Wrap(
                    spacing: 8,
                    runSpacing: 12,
                    children:
                        controller.featuredCategories
                            .map(
                              (category) => SizedBox(
                                width:
                                    itemWidth.isFinite && itemWidth > 0
                                        ? itemWidth
                                        : 100.0,
                                child: _buildCategoryCard(context, category),
                              ),
                            )
                            .toList(),
                  );
                },
              ),
            ),
          ],
        ),
      );
    });
  }

  // All Categories - Simple wrap layout
  Widget _buildAllCategoriesSection(
    BuildContext context,
    HomeController controller,
  ) {
    if (controller.allCategories.isEmpty) return const SizedBox.shrink();

    final subCategories =
        controller.allCategories.expand((parent) => parent.children).toList();
    if (subCategories.isEmpty) return const SizedBox.shrink();

    final columns = _getGridColumns(context);

    return Container(
      margin: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionHeader(context, context.tr('home.all_categories'), null),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(
              spacing: 8,
              runSpacing: 12,
              children:
                  subCategories
                      .map(
                        (category) => SizedBox(
                          width:
                              (MediaQuery.of(context).size.width - 48) /
                              columns,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              AspectRatio(
                                aspectRatio: 1,
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(8),
                                  child:
                                      category.imageWithSizes != null
                                          ? AppNetworkImage(
                                            category.imageWithSizes!.thumb,
                                            fit: BoxFit.cover,
                                          )
                                          : Container(
                                            color: AppColors.getSkeletonColor(
                                              context,
                                            ),
                                            child: const Icon(Icons.category),
                                          ),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                category.nameFor(context.locale),
                                maxLines: 2,
                                textAlign: TextAlign.center,
                                overflow: TextOverflow.ellipsis,
                                style: kAppTextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  color: AppColors.getPrimaryTextColor(context),
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                      .toList(),
            ),
          ),
        ],
      ),
    );
  }

  // Brands Section - Auto-sizing horizontal scroll
  Widget _buildBrandsSection(BuildContext context, HomeController controller) {
    return Obx(() {
      if (controller.isLoading.value) return _buildBrandsSkeleton();
      if (controller.featuredBrands.isEmpty) return const SizedBox.shrink();

      return Container(
        margin: const EdgeInsets.only(bottom: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildSectionHeader(
              context,
              context.tr('home.featured_brands'),
              null,
            ),
            const SizedBox(height: 16),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children:
                    controller.featuredBrands
                        .map(
                          (brand) => Container(
                            width: 120,
                            margin: const EdgeInsets.only(right: 12),
                            child: _buildBrandCard(context, brand),
                          ),
                        )
                        .toList(),
              ),
            ),
          ],
        ),
      );
    });
  }

  Widget _buildBrandCard(BuildContext context, Brand brand) {
    return GestureDetector(
      onTap:
          () => Navigator.push(
            context,
            MaterialPageRoute(
              builder:
                  (context) => MainScreen(
                    initialIndex: 2,
                    productScreen: ProductScreen(
                      brandId: brand.id,
                      brandName: brand.name,
                    ),
                  ),
            ),
          ),
      child: AspectRatio(
        aspectRatio: 1,
        child: Container(
          decoration: BoxDecoration(
            color: AppColors.getCardBackgroundColor(context),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: AppColors.getBorderColor(context).withValues(alpha: 0.5),
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.primary.withValues(alpha: 0.08),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child:
              brand.logo != null && brand.logo!.isNotEmpty
                  ? Padding(
                    padding: const EdgeInsets.all(12),
                    child: AppNetworkImage(brand.logo!, fit: BoxFit.contain),
                  )
                  : Center(
                    child: Text(
                      brand.name,
                      style: kAppTextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primary,
                      ),
                      textAlign: TextAlign.center,
                      maxLines: 2,
                    ),
                  ),
        ),
      ),
    );
  }

  // Flash Sale Section - Auto height with wrap
  Widget _buildFlashSaleSection(
    BuildContext context,
    HomeController controller,
  ) {
    if (controller.flashSaleProducts.isEmpty) return const SizedBox.shrink();

    return Container(
      margin: const EdgeInsets.only(bottom: 24),
      child: Column(
        children: [
          // Header
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  AppColors.primary,
                  AppColors.primary.withValues(alpha: 0.8),
                ],
              ),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.flash_on_rounded,
                          color: Colors.white,
                          size: 20,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          controller.flashSaleName.value,
                          style: kAppTextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                    Text(
                      'Limited time offers',
                      style: kAppTextStyle(
                        fontSize: 12,
                        color: Colors.white.withValues(alpha: 0.8),
                      ),
                    ),
                  ],
                ),
                Obx(
                  () =>
                      controller.flashSaleEndTime.value != null
                          ? Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: CountdownTimer(
                              endTime: controller.flashSaleEndTime.value!,
                            ),
                          )
                          : const SizedBox.shrink(),
                ),
              ],
            ),
          ),

          // Products in wrap layout
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(
              spacing: 8,
              runSpacing: 12,
              children:
                  controller.flashSaleProducts
                      .map(
                        (product) => SizedBox(
                          width: (MediaQuery.of(context).size.width - 40) / 2,
                          child: _buildFlashSaleCard(context, product),
                        ),
                      )
                      .toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFlashSaleCard(
    BuildContext context,
    Map<String, dynamic> product,
  ) {
    final soldCount = int.tryParse(product['sold']?.toString() ?? '0') ?? 0;
    final leftCount =
        int.tryParse(product['sale_count_left']?.toString() ?? '1') ?? 1;
    final progress = soldCount / (soldCount + leftCount);

    return GestureDetector(
      onTap: () => _navigateToProduct(context, product),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.getCardBackgroundColor(context),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.primary.withValues(alpha: 0.2)),
          boxShadow: [
            BoxShadow(
              color: AppColors.primary.withValues(alpha: 0.1),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Image
            AspectRatio(
              aspectRatio: 1.2,
              child: Stack(
                children: [
                  ClipRRect(
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(16),
                    ),
                    child: AppNetworkImage(
                      product['image_with_sizes']?['origin']?[0] ?? '',
                      width: double.infinity,
                      height: double.infinity,
                      fit: BoxFit.cover,
                    ),
                  ),
                  Positioned(
                    top: 8,
                    left: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.red,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        'SALE',
                        style: kAppTextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Details
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    product['name'] ?? '',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: kAppTextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    product['price_formatted'] ??
                        '\$${(product['price'] ?? 0).toStringAsFixed(2)}',
                    style: kAppTextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: AppColors.priceColor,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text('Sold: $soldCount', style: kAppTextStyle(fontSize: 10)),
                  const SizedBox(height: 4),
                  LinearProgressIndicator(
                    value: progress.clamp(0.0, 1.0),
                    backgroundColor: AppColors.getBorderColor(context),
                    valueColor: AlwaysStoppedAnimation(AppColors.primary),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
  // PART 3: Skeleton loading, ads section, and main build method

  // Ads Section - Auto height
  Widget _buildAdsSection(BuildContext context, HomeController controller) {
    if (controller.adsLoading.value) return _buildAdsSkeleton();
    if (controller.adsError.value != null || controller.ads.isEmpty)
      return const SizedBox.shrink();

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      child: Column(
        children: [
          // Large ad
          if (controller.ads.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: GestureDetector(
                onTap: () {
                  if (controller.ads[0].link != null &&
                      controller.ads[0].link!.isNotEmpty) {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder:
                            (context) => WebViewScreen(
                              url: controller.ads[0].link!,
                              title: controller.ads[0].name,
                            ),
                      ),
                    );
                  }
                },
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: AppNetworkImage(
                      controller.ads[0].image,
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
              ),
            ),

          // Small ads in wrap
          if (controller.ads.length > 1)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children:
                    controller.ads
                        .skip(1)
                        .map(
                          (ad) => SizedBox(
                            width: (MediaQuery.of(context).size.width - 40) / 2,
                            child: GestureDetector(
                              onTap: () {
                                if (ad.link != null && ad.link!.isNotEmpty) {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder:
                                          (context) => WebViewScreen(
                                            url: ad.link!,
                                            title: ad.name,
                                          ),
                                    ),
                                  );
                                }
                              },
                              child: AspectRatio(
                                aspectRatio: 16 / 9,
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(12),
                                  child: AppNetworkImage(
                                    ad.image,
                                    fit: BoxFit.cover,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        )
                        .toList(),
              ),
            ),
        ],
      ),
    );
  }

  // Category Section for products
  Widget _buildCategorySection(
    BuildContext context,
    HomeController controller,
    Category category,
  ) {
    final products = controller.categoryProducts[category.id] ?? [];
    if (products.isEmpty) return const SizedBox.shrink();

    final productMaps =
        products
            .map(
              (product) => {
                'id': product.id,
                'slug': product.slug,
                'imageUrl': product.getThumbnailUrl(),
                'title': product.nameFor(context.locale),
                'price': product.price,
                'originalPrice': product.originalPrice,
                'rating': product.reviewsAvg,
                'reviews': product.reviewsCount,
                'seller': product.store?.name,
                'url': product.slug,
                'priceFormatted': product.priceFormatted,
                'originalPriceFormatted': product.originalPriceFormatted,
                'onTap':
                    () => _navigateToProduct(context, {
                      'id': product.id,
                      'slug': product.slug,
                      'image_with_sizes': product.imageWithSizes?.toJson(),
                      'image_url': product.imageUrl,
                    }),
              },
            )
            .toList();

    return Container(
      margin: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionHeader(context, category.nameFor(context.locale), null),
          const SizedBox(height: 16),
          ProductSlider(
            title: '',
            products: productMaps,
            onViewAll:
                () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder:
                        (context) => ProductScreen(categoryId: category.id),
                  ),
                ),
          ),
        ],
      ),
    );
  }

  // Simple skeleton widgets
  Widget _buildCategoriesSkeleton() {
    final columns = _getGridColumns(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Container(
              height: 24,
              width: 180,
              decoration: BoxDecoration(
                color: AppColors.getSkeletonColor(context),
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: List.generate(
                columns * 2,
                (index) => SizedBox(
                  width: (MediaQuery.of(context).size.width - 48) / columns,
                  child: AspectRatio(
                    aspectRatio: 0.8,
                    child: Container(
                      decoration: BoxDecoration(
                        color: AppColors.getSkeletonColor(context),
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBrandsSkeleton() {
    return Container(
      margin: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Container(
              height: 24,
              width: 140,
              decoration: BoxDecoration(
                color: AppColors.getSkeletonColor(context),
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
          const SizedBox(height: 16),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: List.generate(
                5,
                (index) => Container(
                  width: 120,
                  margin: const EdgeInsets.only(right: 12),
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: Container(
                      decoration: BoxDecoration(
                        color: AppColors.getSkeletonColor(context),
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAdsSkeleton() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: AspectRatio(
        aspectRatio: 16 / 9,
        child: Container(
          decoration: BoxDecoration(
            color: AppColors.getSkeletonColor(context),
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
    );
  }

  Widget _buildLoadingState() {
    return SingleChildScrollView(
      physics: const NeverScrollableScrollPhysics(),
      child: Column(
        children: [
          _buildAdsSkeleton(),
          const SizedBox(height: 24),
          _buildAdsSkeleton(), // Hero skeleton
          const SizedBox(height: 24),
          _buildCategoriesSkeleton(),
          const SizedBox(height: 24),
          _buildBrandsSkeleton(),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final HomeController controller = Get.put(HomeController());

    return Scaffold(
      body: Column(
        children: [
          // Header with animation
          AnimatedBuilder(
            animation: _headerAnimation,
            builder:
                (context, child) => Header(isCollapsed: _isHeaderCollapsed),
          ),

          Expanded(
            child: Obx(() {
              if (controller.isLoading.value) {
                return _buildLoadingState();
              }

              if (controller.error.value != null) {
                return Center(
                  child: Container(
                    padding: const EdgeInsets.all(24),
                    margin: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(
                      color: AppColors.getCardBackgroundColor(context),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: AppColors.error.withValues(alpha: 0.2),
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.error_outline_rounded,
                          size: 48,
                          color: AppColors.error,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          context.tr('home.error_loading'),
                          style: kAppTextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                            color: AppColors.getPrimaryTextColor(context),
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 20),
                        ElevatedButton.icon(
                          onPressed: controller.loadAllData,
                          icon: const Icon(Icons.refresh_rounded),
                          label: Text(context.tr('common.retry')),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 24,
                              vertical: 12,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }

              return RefreshIndicator(
                onRefresh: controller.loadAllData,
                color: AppColors.primary,
                backgroundColor: AppColors.getCardBackgroundColor(context),
                child: SingleChildScrollView(
                  controller: _scrollController,
                  physics: const AlwaysScrollableScrollPhysics(),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 8),

                      // All sections with auto heights
                      _buildAdsSection(context, controller),
                      _buildHeroSection(context),
                      _buildCategoriesSection(context, controller),
                      _buildAllCategoriesSection(context, controller),
                      _buildBrandsSection(context, controller),
                      _buildFlashSaleSection(context, controller),

                      // Product categories
                      Obx(
                        () => Column(
                          children:
                              controller.featuredCategories
                                  .map(
                                    (category) => _buildCategorySection(
                                      context,
                                      controller,
                                      category,
                                    ),
                                  )
                                  .toList(),
                        ),
                      ),

                      const SizedBox(height: 32),
                    ],
                  ),
                ),
              );
            }),
          ),
        ],
      ),

      // Floating Action Button
      floatingActionButton: AnimatedBuilder(
        animation: _fabAnimation,
        builder: (context, child) {
          if (_fabAnimation.value == 0.0) return const SizedBox.shrink();

          return Transform.scale(
            scale: _fabAnimation.value,
            child: FloatingActionButton(
              onPressed: _scrollToTop,
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              elevation: 8,
              child: const Icon(Icons.keyboard_arrow_up_rounded),
            ),
          );
        },
      ),
    );
  }
}
