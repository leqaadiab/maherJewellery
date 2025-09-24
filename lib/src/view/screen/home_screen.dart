import 'dart:ui' as ui;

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

    // Initialize animations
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

    // Header collapse animation
    if (offset > 100 && !_isHeaderCollapsed) {
      setState(() {
        _isHeaderCollapsed = true;
      });
      _headerAnimationController.forward();
    } else if (offset <= 100 && _isHeaderCollapsed) {
      setState(() {
        _isHeaderCollapsed = false;
      });
      _headerAnimationController.reverse();
    }

    // Scroll to top FAB animation
    if (offset > 300 && !_showScrollToTop) {
      setState(() {
        _showScrollToTop = true;
      });
      _fabAnimationController.forward();
    } else if (offset <= 300 && _showScrollToTop) {
      setState(() {
        _showScrollToTop = false;
      });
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

  // Enhanced Hero Section with parallax effect
  Widget _buildEnhancedHeroSection(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 24),
      child: Stack(
        children: [
          // Main hero carousel with enhanced styling
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: AppColors.primary.withValues(alpha: 0.2),
                  blurRadius: 20,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: HeroCarousel(
                slides: _heroSlides,
                height: 200,
                borderRadius: 20,
                autoPlay: true,
                autoPlayInterval: const Duration(seconds: 5),
                accent: AppColors.primary,
                overlayFrom: Colors.black.withValues(alpha: 0.3),
                contentPadding: const EdgeInsets.symmetric(horizontal: 16),
              ),
            ),
          ),

          // Floating quick action buttons
          // Positioned(
          //   bottom: 16,
          //   right: 16,
          //   child: Row(
          //     mainAxisSize: MainAxisSize.min,
          //     children: [
          //       _buildQuickActionButton(Icons.search_rounded, 'Search', () {
          //         // Navigate to search
          //       }),
          //       const SizedBox(width: 8),
          //       _buildQuickActionButton(Icons.favorite_rounded, 'Wishlist', () {
          //         // Navigate to wishlist
          //       }),
          //     ],
          //   ),
          // ),
        ],
      ),
    );
  }

  // Widget _buildQuickActionButton(
  //   IconData icon,
  //   String tooltip,
  //   VoidCallback onTap,
  // ) {
  //   return Container(
  //     decoration: BoxDecoration(
  //       color: AppColors.getCardBackgroundColor(context).withValues(alpha: 0.9),
  //       borderRadius: BorderRadius.circular(12),
  //       border: Border.all(
  //         color: AppColors.getBorderColor(context).withValues(alpha: 0.5),
  //         width: 1,
  //       ),
  //       boxShadow: [
  //         BoxShadow(
  //           color: Colors.black.withValues(alpha: 0.1),
  //           blurRadius: 8,
  //           offset: const Offset(0, 2),
  //         ),
  //       ],
  //     ),
  //     child: Material(
  //       color: Colors.transparent,
  //       borderRadius: BorderRadius.circular(12),
  //       child: InkWell(
  //         borderRadius: BorderRadius.circular(12),
  //         onTap: onTap,
  //         child: Padding(
  //           padding: const EdgeInsets.all(8),
  //           child: Icon(icon, size: 20, color: AppColors.primary),
  //         ),
  //       ),
  //     ),
  //   );
  // }

  // Enhanced Categories Section with improved animation
  Widget _buildEnhancedCategoriesSection(
    BuildContext context,
    HomeController controller,
  ) {
    return Obx(() {
      if (controller.isLoading.value) {
        return _buildCategoriesSkeleton();
      }

      if (controller.featuredCategories.isEmpty) {
        return const SizedBox.shrink();
      }

      final totalPages = (controller.featuredCategories.length / 8).ceil();

      return Container(
        margin: const EdgeInsets.only(bottom: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Enhanced section header
            _buildSectionHeader(
              context,
              context.tr('home.featured_categories'),
              'Explore categories',
              totalPages > 1 ? '${_currentCategoryPage + 1}/$totalPages' : null,
            ),

            const SizedBox(height: 16),

            // Categories grid with improved layout
            SizedBox(
              height: 300,
              child: PageView.builder(
                controller: _categoriesPageController,
                itemCount: totalPages,
                onPageChanged: (page) {
                  setState(() {
                    _currentCategoryPage = page;
                  });
                },
                itemBuilder: (context, pageIndex) {
                  final startIndex = pageIndex * 8;
                  final endIndex = (startIndex + 8).clamp(
                    0,
                    controller.featuredCategories.length,
                  );
                  final pageCategories = controller.featuredCategories.sublist(
                    startIndex,
                    endIndex,
                  );

                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: GridView.builder(
                      padding: EdgeInsets.zero,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 3,
                            childAspectRatio: 0.85,
                            crossAxisSpacing: 8,
                            mainAxisSpacing: 8,
                          ),
                      itemCount: pageCategories.length,
                      itemBuilder: (context, index) {
                        final category = pageCategories[index];
                        return _buildEnhancedCategoryCard(context, category);
                      },
                    ),
                  );
                },
              ),
            ),

            // Enhanced page indicators
            if (totalPages > 1) ...[
              const SizedBox(height: 16),
              _buildPageIndicators(totalPages, _currentCategoryPage),
            ],
          ],
        ),
      );
    });
  }

  Widget _buildEnhancedCategoryCard(BuildContext context, Category category) {
    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder:
                (context) => MainScreen(
                  initialIndex: 2,
                  productScreen: ProductScreen(
                    categoryId: category.id,
                    categoryName: category.nameFor(context.locale),
                    categorySlug: category.slug,
                  ),
                ),
          ),
        );
      },
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.getCardBackgroundColor(context),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: AppColors.getBorderColor(context).withValues(alpha: 0.5),
            width: 1,
          ),
          boxShadow: [
            BoxShadow(
              color: AppColors.primary.withValues(alpha: 0.08),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          children: [
            Expanded(
              flex: 3,
              child: Container(
                margin: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      AppColors.primary.withValues(alpha: 0.1),
                      AppColors.primary.withValues(alpha: 0.05),
                    ],
                  ),
                ),
                child:
                    category.imageWithSizes?.medium != null
                        ? ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: AppNetworkImage(
                            category.imageWithSizes!.medium,
                            fit: BoxFit.cover,
                            width: double.infinity,
                            height: double.infinity,
                            errorBuilder: (context, error, stackTrace) {
                              return _buildCategoryPlaceholder(context);
                            },
                          ),
                        )
                        : _buildCategoryPlaceholder(context),
              ),
            ),
            Expanded(
              flex: 2,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                child: Text(
                  category.nameFor(context.locale),
                  maxLines: 2,
                  style: kAppTextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppColors.getSecondaryTextColor(context),
                  ),
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCategoryPlaceholder(BuildContext context) {
    return Container(
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(12)),
      child: Icon(
        Icons.category_outlined,
        size: 24,
        color: AppColors.primary.withValues(alpha: 0.6),
      ),
    );
  }

  // Enhanced Flash Sale Section
  Widget _buildEnhancedFlashSaleSection(
    BuildContext context,
    HomeController controller,
  ) {
    if (controller.flashSaleProducts.isEmpty) {
      return const SizedBox.shrink();
    }

    final totalPages = (controller.flashSaleProducts.length / 2).ceil();

    return Container(
      margin: const EdgeInsets.only(bottom: 24),
      child: Column(
        children: [
          // Flash sale header with countdown
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  AppColors.primary,
                  AppColors.primary.withValues(alpha: 0.8),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: AppColors.primary.withValues(alpha: 0.3),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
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
                    const SizedBox(height: 2),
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

          // Flash sale products with page view
          SizedBox(
            height: 320,
            child: PageView.builder(
              controller: _flashSalePageController,
              itemCount: totalPages,
              onPageChanged: (page) {
                setState(() {
                  _currentFlashSalePage = page;
                });
              },
              itemBuilder: (context, pageIndex) {
                return _buildFlashSalePageContent(
                  context,
                  controller,
                  pageIndex,
                );
              },
            ),
          ),

          // Page indicators for flash sale
          if (totalPages > 1) ...[
            const SizedBox(height: 16),
            _buildPageIndicators(totalPages, _currentFlashSalePage),
          ],
        ],
      ),
    );
  }

  Widget _buildFlashSalePageContent(
    BuildContext context,
    HomeController controller,
    int pageIndex,
  ) {
    final startIndex = pageIndex * 2;
    final endIndex = (startIndex + 2).clamp(
      0,
      controller.flashSaleProducts.length,
    );
    final pageProducts = controller.flashSaleProducts.sublist(
      startIndex,
      endIndex,
    );

    final isRtl = Directionality.of(context) == ui.TextDirection.rtl;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: List.generate(2, (index) {
          if (index >= pageProducts.length) {
            return const Expanded(child: SizedBox.shrink());
          }

          final product = pageProducts[index];
          return Expanded(
            child: Padding(
              padding: EdgeInsets.only(
                right:
                    isRtl ? (index == 1 ? 8.0 : 0.0) : (index == 0 ? 8.0 : 0.0),
                left:
                    isRtl ? (index == 0 ? 8.0 : 0.0) : (index == 1 ? 8.0 : 0.0),
              ),
              child: _buildEnhancedFlashSaleCard(context, product),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildEnhancedFlashSaleCard(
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
          border: Border.all(
            color: AppColors.primary.withValues(alpha: 0.2),
            width: 1.5,
          ),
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
          children: [
            // Product image with sale badge
            Stack(
              children: [
                ClipRRect(
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(16),
                    topRight: Radius.circular(16),
                  ),
                  child: AppNetworkImage(
                    product['image_with_sizes']?['origin']?[0] ?? '',
                    width: double.infinity,
                    height: 160,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) {
                      return Container(
                        height: 160,
                        color: AppColors.getSurfaceColor(context),
                        child: Icon(
                          Icons.image_not_supported,
                          size: 40,
                          color: AppColors.getHintTextColor(context),
                        ),
                      );
                    },
                  ),
                ),

                // Sale badge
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
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.flash_on,
                          size: 12,
                          color: Colors.white,
                        ),
                        const SizedBox(width: 2),
                        Text(
                          'SALE',
                          style: kAppTextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),

            // Product details
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Product title
                    Flexible(
                      child: Text(
                        product['name'] ?? '',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: kAppTextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.getPrimaryTextColor(context),
                        ),
                      ),
                    ),

                    const SizedBox(height: 8),

                    // Price section
                    Row(
                      children: [
                        Text(
                          product['price_formatted'] ??
                              '\$${(product['price'] ?? 0).toStringAsFixed(2)}',
                          style: kAppTextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: AppColors.priceColor,
                          ),
                        ),
                        if (product['original_price'] != null &&
                            double.parse((product['price'] ?? 0).toString()) !=
                                double.parse(
                                  product['original_price'].toString(),
                                )) ...[
                          const SizedBox(width: 6),
                          Text(
                            product['original_price_formatted'] ??
                                '\$${product['original_price'].toStringAsFixed(2)}',
                            style: kAppTextStyle(
                              fontSize: 12,
                              decoration: TextDecoration.lineThrough,
                              color: AppColors.originalPriceColor,
                            ),
                          ),
                        ],
                      ],
                    ),

                    const Spacer(),

                    // Progress bar with sold count
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Sold: $soldCount',
                          style: kAppTextStyle(
                            fontSize: 10,
                            color: AppColors.getSecondaryTextColor(context),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Stack(
                          children: [
                            Container(
                              width: double.infinity,
                              height: 6,
                              decoration: BoxDecoration(
                                color: AppColors.getBorderColor(context),
                                borderRadius: BorderRadius.circular(3),
                              ),
                            ),
                            FractionallySizedBox(
                              widthFactor: progress.clamp(0.0, 1.0),
                              child: Container(
                                height: 6,
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: [
                                      AppColors.primary,
                                      AppColors.primary.withValues(alpha: 0.8),
                                    ],
                                  ),
                                  borderRadius: BorderRadius.circular(3),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Enhanced Brands Section
  Widget _buildEnhancedBrandsSection(
    BuildContext context,
    HomeController controller,
  ) {
    return Obx(() {
      if (controller.isLoading.value) {
        return _buildBrandsSkeleton();
      }

      if (controller.featuredBrands.isEmpty) {
        return const SizedBox.shrink();
      }

      return Container(
        margin: const EdgeInsets.only(bottom: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildSectionHeader(
              context,
              context.tr('home.featured_brands'),
              'Top brands',
              null,
            ),

            const SizedBox(height: 16),

            SizedBox(
              height: 90,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: controller.featuredBrands.length,
                itemBuilder: (context, index) {
                  final brand = controller.featuredBrands[index];
                  return _buildEnhancedBrandCard(context, brand);
                },
              ),
            ),
          ],
        ),
      );
    });
  }

  Widget _buildEnhancedBrandCard(BuildContext context, Brand brand) {
    final isRtl = Directionality.of(context) == ui.TextDirection.rtl;

    return GestureDetector(
      onTap: () {
        Navigator.push(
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
        );
      },
      child: Container(
        width: 120,
        margin: EdgeInsets.only(
          right: isRtl ? 0.0 : 12.0,
          left: isRtl ? 12.0 : 0.0,
        ),
        decoration: BoxDecoration(
          color: AppColors.getCardBackgroundColor(context),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: AppColors.getBorderColor(context).withValues(alpha: 0.5),
            width: 1,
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
                  child: AppNetworkImage(
                    brand.logo!,
                    fit: BoxFit.contain,
                    errorBuilder: (context, error, stackTrace) {
                      return _buildBrandPlaceholder(context, brand.name);
                    },
                  ),
                )
                : _buildBrandPlaceholder(context, brand.name),
      ),
    );
  }

  Widget _buildBrandPlaceholder(BuildContext context, String brandName) {
    return Container(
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
      ),
      child: Center(
        child: Text(
          brandName,
          style: kAppTextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: AppColors.primary,
          ),
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }

  // Enhanced Section Header
  Widget _buildSectionHeader(
    BuildContext context,
    String title,
    String subtitle,
    String? pageInfo,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: kAppTextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: AppColors.getPrimaryTextColor(context),
                  ),
                ),
                // Text(
                //   subtitle,
                //   style: kAppTextStyle(
                //     fontSize: 14,
                //     color: AppColors.getSecondaryTextColor(context),
                //   ),
                // ),
              ],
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

  // Enhanced Page Indicators
  Widget _buildPageIndicators(int totalPages, int currentPage) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(totalPages, (index) {
        final isActive = currentPage == index;
        return GestureDetector(
          onTap: () {
            if (_categoriesPageController.hasClients) {
              _categoriesPageController.animateToPage(
                index,
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeInOut,
              );
            }
          },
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

  // Enhanced Category Section for product categories
  Widget _buildEnhancedCategorySection(
    BuildContext context,
    HomeController controller,
    Category category,
  ) {
    final products = controller.categoryProducts[category.id] ?? [];

    if (products.isEmpty) {
      return const SizedBox.shrink();
    }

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
                'onTap': () {
                  _navigateToProduct(context, {
                    'id': product.id,
                    'slug': product.slug,
                    'image_with_sizes': product.imageWithSizes?.toJson(),
                    'image_url': product.imageUrl,
                  });
                },
              },
            )
            .toList();

    return Container(
      margin: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionHeader(
            context,
            category.nameFor(context.locale),
            'Discover amazing products',
            null,
          ),
          const SizedBox(height: 16),
          ProductSlider(
            title: '',
            products: productMaps,
            onViewAll: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => ProductScreen(categoryId: category.id),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  // Enhanced Ads Section
  Widget _buildEnhancedAdsSection(
    BuildContext context,
    HomeController controller,
  ) {
    if (controller.adsLoading.value) {
      return _buildAdsSkeleton();
    }
    if (controller.adsError.value != null) {
      return const SizedBox.shrink();
    }
    if (controller.ads.isEmpty) {
      return const SizedBox.shrink();
    }

    final ads = controller.ads;

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      child: Column(
        children: [
          // Large featured ad if available
          if (ads.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: GestureDetector(
                onTap: () {
                  if (ads[0].link != null && ads[0].link!.isNotEmpty) {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder:
                            (context) => WebViewScreen(
                              url: ads[0].link!,
                              title: ads[0].name,
                            ),
                      ),
                    );
                  }
                },
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.primary.withValues(alpha: 0.1),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: AppNetworkImage(
                      ads[0].image,
                      fit: BoxFit.cover,
                      width: double.infinity,
                      height: 120,
                      errorBuilder: (context, error, stackTrace) {
                        return Container(
                          height: 120,
                          color: AppColors.getSurfaceColor(context),
                          child: Icon(
                            Icons.image_not_supported,
                            size: 40,
                            color: AppColors.getHintTextColor(context),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ],

          // Grid of smaller ads
          if (ads.length > 1) ...[
            ..._buildEnhancedSmallAdsRows(context, ads.skip(1).toList()),
          ],
        ],
      ),
    );
  }

  List<Widget> _buildEnhancedSmallAdsRows(
    BuildContext context,
    List<dynamic> ads,
  ) {
    final List<Widget> rows = [];
    final isRtl = Directionality.of(context) == ui.TextDirection.rtl;

    for (int i = 0; i < ads.length; i += 2) {
      final hasSecondAd = i + 1 < ads.length;

      rows.add(
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Row(
            children: [
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(
                    right: isRtl ? 0.0 : 6.0,
                    left: isRtl ? 6.0 : 0.0,
                  ),
                  child: _buildSmallAdCard(context, ads[i]),
                ),
              ),
              if (hasSecondAd)
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(
                      left: isRtl ? 0.0 : 6.0,
                      right: isRtl ? 6.0 : 0.0,
                    ),
                    child: _buildSmallAdCard(context, ads[i + 1]),
                  ),
                ),
            ],
          ),
        ),
      );
    }

    return rows;
  }

  Widget _buildSmallAdCard(BuildContext context, dynamic ad) {
    return GestureDetector(
      onTap: () {
        if (ad.link != null && ad.link!.isNotEmpty) {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder:
                  (context) => WebViewScreen(url: ad.link!, title: ad.name),
            ),
          );
        }
      },
      child: Container(
        height: 80,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
              color: AppColors.primary.withValues(alpha: 0.08),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: AppNetworkImage(
            ad.image,
            fit: BoxFit.cover,
            width: double.infinity,
            height: 80,
            errorBuilder: (context, error, stackTrace) {
              return Container(
                height: 80,
                color: AppColors.getSurfaceColor(context),
                child: Icon(
                  Icons.image_not_supported,
                  size: 24,
                  color: AppColors.getHintTextColor(context),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  // Enhanced Loading State
  Widget _buildEnhancedLoadingState() {
    return SingleChildScrollView(
      physics: const NeverScrollableScrollPhysics(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildAdsSkeleton(),
          const SizedBox(height: 24),
          _buildHeroSkeleton(),
          const SizedBox(height: 24),
          _buildCategoriesSkeleton(),
          const SizedBox(height: 24),
          _buildBrandsSkeleton(),
          const SizedBox(height: 24),
          _buildFlashSaleSkeleton(),
          const SizedBox(height: 24),
          _buildProductSectionSkeleton(),
          _buildProductSectionSkeleton(),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  // Enhanced Skeleton Components
  Widget _buildHeroSkeleton() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        height: 200,
        decoration: BoxDecoration(
          color: AppColors.getSkeletonColor(context),
          borderRadius: BorderRadius.circular(20),
        ),
      ),
    );
  }

  Widget _buildCategoriesSkeleton() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                height: 24,
                width: 180,
                decoration: BoxDecoration(
                  color: AppColors.getSkeletonColor(context),
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              const SizedBox(height: 4),
              Container(
                height: 16,
                width: 120,
                decoration: BoxDecoration(
                  color: AppColors.getSkeletonColor(context),
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Container(
          height: 280,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: GridView.builder(
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 4,
              childAspectRatio: 0.85,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
            ),
            itemCount: 8,
            itemBuilder: (context, index) {
              return Container(
                decoration: BoxDecoration(
                  color: AppColors.getSkeletonColor(context),
                  borderRadius: BorderRadius.circular(16),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(3, (index) {
            return Container(
              margin: const EdgeInsets.symmetric(horizontal: 4),
              width: index == 0 ? 24 : 8,
              height: 8,
              decoration: BoxDecoration(
                color: AppColors.getSkeletonColor(context),
                borderRadius: BorderRadius.circular(4),
              ),
            );
          }),
        ),
      ],
    );
  }

  Widget _buildBrandsSkeleton() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                height: 24,
                width: 140,
                decoration: BoxDecoration(
                  color: AppColors.getSkeletonColor(context),
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              const SizedBox(height: 4),
              Container(
                height: 16,
                width: 100,
                decoration: BoxDecoration(
                  color: AppColors.getSkeletonColor(context),
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 90,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: 5,
            itemBuilder: (context, index) {
              final isRtl = Directionality.of(context) == ui.TextDirection.rtl;
              return Container(
                width: 120,
                margin: EdgeInsets.only(
                  right: isRtl ? 0.0 : 12.0,
                  left: isRtl ? 12.0 : 0.0,
                ),
                decoration: BoxDecoration(
                  color: AppColors.getSkeletonColor(context),
                  borderRadius: BorderRadius.circular(16),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildFlashSaleSkeleton() {
    return Column(
      children: [
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          padding: const EdgeInsets.all(16),
          height: 80,
          decoration: BoxDecoration(
            color: AppColors.getSkeletonColor(context),
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        SizedBox(
          height: 320,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(
                  child: Container(
                    margin: const EdgeInsets.only(right: 8),
                    decoration: BoxDecoration(
                      color: AppColors.getSkeletonColor(context),
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                ),
                Expanded(
                  child: Container(
                    margin: const EdgeInsets.only(left: 8),
                    decoration: BoxDecoration(
                      color: AppColors.getSkeletonColor(context),
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildProductSectionSkeleton() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                height: 24,
                width: 160,
                decoration: BoxDecoration(
                  color: AppColors.getSkeletonColor(context),
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              const SizedBox(height: 4),
              Container(
                height: 16,
                width: 140,
                decoration: BoxDecoration(
                  color: AppColors.getSkeletonColor(context),
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 280,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: 3,
            itemBuilder: (context, index) {
              final isRtl = Directionality.of(context) == ui.TextDirection.rtl;
              return Container(
                width: 160,
                margin: EdgeInsets.only(
                  right: isRtl ? 0.0 : 12.0,
                  left: isRtl ? 12.0 : 0.0,
                ),
                decoration: BoxDecoration(
                  color: AppColors.getSkeletonColor(context),
                  borderRadius: BorderRadius.circular(16),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _buildAdsSkeleton() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Container(
        height: 120,
        decoration: BoxDecoration(
          color: AppColors.getSkeletonColor(context),
          borderRadius: BorderRadius.circular(16),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final HomeController controller = Get.put(HomeController());

    return Scaffold(
      body: Column(
        children: [
          // Enhanced Header with animation
          AnimatedBuilder(
            animation: _headerAnimation,
            builder: (context, child) {
              return Header(isCollapsed: _isHeaderCollapsed);
            },
          ),

          Expanded(
            child: Obx(() {
              if (controller.isLoading.value) {
                return _buildEnhancedLoadingState();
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
                        width: 1,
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
                        const SizedBox(height: 8),
                        Text(
                          'Please check your connection and try again',
                          style: kAppTextStyle(
                            fontSize: 14,
                            color: AppColors.getSecondaryTextColor(context),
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

                      // Enhanced Ads Section
                      _buildEnhancedAdsSection(context, controller),

                      // Enhanced Hero Section
                      _buildEnhancedHeroSection(context),

                      // Enhanced Categories Section
                      _buildEnhancedCategoriesSection(context, controller),

                      // Enhanced Brands Section
                      _buildEnhancedBrandsSection(context, controller),

                      // Enhanced Flash Sale Section
                      _buildEnhancedFlashSaleSection(context, controller),

                      // Enhanced Product Categories
                      Obx(
                        () => Column(
                          children:
                              controller.featuredCategories
                                  .map(
                                    (category) => _buildEnhancedCategorySection(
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

      // Enhanced Floating Action Button
      floatingActionButton: AnimatedBuilder(
        animation: _fabAnimation,
        builder: (context, child) {
          if (_fabAnimation.value == 0.0) {
            return const SizedBox.shrink();
          }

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
