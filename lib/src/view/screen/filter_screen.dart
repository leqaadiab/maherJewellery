import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:martfury/src/service/product_service.dart';
import 'package:martfury/src/theme/app_colors.dart';
import 'package:martfury/src/theme/app_fonts.dart';

class FilterScreen extends StatefulWidget {
  final int? categoryId;
  final int? brandId;
  final Map<String, dynamic>? initialFilters; // إضافة هذا

  const FilterScreen({
    super.key,
    this.categoryId,
    this.brandId,
    this.initialFilters,
  });

  @override
  State<FilterScreen> createState() => _FilterScreenState();
}

class _FilterScreenState extends State<FilterScreen>
    with TickerProviderStateMixin {
  // Animation Controllers
  late AnimationController _fadeAnimationController;
  late AnimationController _slideAnimationController;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;

  // Price
  RangeValues _priceRange = const RangeValues(0, 0);
  double _maxPrice = 5000.0;

  // Loading + data
  bool _isLoadingFilters = true;
  String? _filtersError;
  Map<String, dynamic> _filterData = {};
  final ProductService _productService = ProductService();
  final Map<String, List<String>> _selectedFilters = {};

  // Colors & Stones
  List<Map<String, dynamic>> _colors = [];
  List<Map<String, dynamic>> _stones = [];
  int? _selectedColorId;
  int? _selectedStoneId;

  // ScrollControllers
  late final ScrollController _colorsScrollController;
  late final ScrollController _stonesScrollController;
  late final ScrollController _mainScrollController;

  // UI state
  final Map<String, bool> _expandedSections = {};
  int? _selectedCategoryId;

  // Filter count for badge
  int get _activeFiltersCount {
    int count = 0;
    count += _selectedFilters.values.fold(0, (sum, list) => sum + list.length);
    if (_selectedColorId != null) count++;
    if (_selectedStoneId != null) count++;
    if (_priceRange.start > 0 || _priceRange.end < _maxPrice) count++;
    return count;
  }

  @override
  void initState() {
    super.initState();
    _selectedCategoryId = widget.categoryId;
    _initializeFromInitialFilters();

    // Initialize controllers
    _colorsScrollController = ScrollController();
    _stonesScrollController = ScrollController();
    _mainScrollController = ScrollController();

    // Initialize animations
    _fadeAnimationController = AnimationController(
      duration: const Duration(milliseconds: 600),
      vsync: this,
    );

    _slideAnimationController = AnimationController(
      duration: const Duration(milliseconds: 400),
      vsync: this,
    );

    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _fadeAnimationController, curve: Curves.easeOut),
    );

    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 0.3),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _slideAnimationController,
        curve: Curves.easeOutCubic,
      ),
    );

    _fetchFilterData();
    _fetchColorsAndStones();
  }

  @override
  void dispose() {
    _colorsScrollController.dispose();
    _stonesScrollController.dispose();
    _mainScrollController.dispose();
    _fadeAnimationController.dispose();
    _slideAnimationController.dispose();
    super.dispose();
  }

  void _initializeFromInitialFilters() {
    if (widget.initialFilters != null) {
      // معالجة colorId
      if (widget.initialFilters!['colorId'] != null) {
        _selectedColorId = int.tryParse(
          widget.initialFilters!['colorId'].toString(),
        );
      }

      // معالجة stoneId
      if (widget.initialFilters!['stoneId'] != null) {
        _selectedStoneId = int.tryParse(
          widget.initialFilters!['stoneId'].toString(),
        );
      }

      // معالجة priceRange
      if (widget.initialFilters!['priceRange'] != null) {
        final priceRange =
            widget.initialFilters!['priceRange'] as Map<String, dynamic>;
        _priceRange = RangeValues(
          (priceRange['min'] as num).toDouble(),
          (priceRange['max'] as num).toDouble(),
        );
      }

      // معالجة الفلاتر الأخرى (tags, attributes, etc.)
      widget.initialFilters!.forEach((key, value) {
        if (key.startsWith('attr_set_') && value is List) {
          _selectedFilters[key] = List<String>.from(value);
        } else if (key == 'tags' && value is List) {
          _selectedFilters[key] = List<String>.from(value);
        }
      });
    }
  }

  Future<void> _fetchColorsAndStones() async {
    try {
      final colors = await _productService.getColors();
      final stones = await _productService.getStones();
      if (!mounted) return;
      setState(() {
        _colors = colors;
        _stones = stones;
      });
    } catch (_) {
      // Handle error silently or show a snackbar
    }
  }

  Future<void> _fetchFilterData() async {
    try {
      setState(() {
        _isLoadingFilters = true;
        _filtersError = null;
      });

      final filters = await _productService.getFilters(_selectedCategoryId);
      if (!mounted) return;

      final Map<String, dynamic> safe;
      safe = filters;

      setState(() {
        _filterData = safe;

        final rawMaxPrice = _filterData['max_price'];
        if (rawMaxPrice is num) {
          _maxPrice = rawMaxPrice.toDouble();
        } else {
          _maxPrice = 5000.0;
        }

        _priceRange = RangeValues(
          _priceRange.start.clamp(0, _maxPrice),
          _maxPrice,
        );

        _isLoadingFilters = false;
      });

      // Start animations after data is loaded
      _fadeAnimationController.forward();
      _slideAnimationController.forward();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _filtersError = e.toString();
        _isLoadingFilters = false;
        _filterData = <String, dynamic>{};
      });
    }
  }

  void _handleTagSelection(String tagId) {
    setState(() {
      const filterKey = 'tags';
      _selectedFilters.putIfAbsent(filterKey, () => []);
      if (_selectedFilters[filterKey]!.contains(tagId)) {
        _selectedFilters[filterKey]!.remove(tagId);
        if (_selectedFilters[filterKey]!.isEmpty) {
          _selectedFilters.remove(filterKey);
        }
      } else {
        _selectedFilters[filterKey]!.add(tagId);
      }
    });
  }

  void _handleAttributeSetSelection(
    String attributeSetKey,
    String attributeValueId,
  ) {
    setState(() {
      final filterKey = 'attr_set_$attributeSetKey';
      _selectedFilters.putIfAbsent(filterKey, () => []);
      if (_selectedFilters[filterKey]!.contains(attributeValueId)) {
        _selectedFilters[filterKey]!.remove(attributeValueId);
        if (_selectedFilters[filterKey]!.isEmpty) {
          _selectedFilters.remove(filterKey);
        }
      } else {
        _selectedFilters[filterKey]!.add(attributeValueId);
      }
    });
  }

  void _toggleSectionExpansion(String title) {
    setState(() {
      _expandedSections[title] = !(_expandedSections[title] ?? true);
    });
  }

  void _clearAllFilters() {
    setState(() {
      _selectedFilters.clear();
      _priceRange = RangeValues(0, _maxPrice);
      _selectedColorId = null;
      _selectedStoneId = null;
    });

    // Show feedback
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('all_filters_cleared'.tr(), style: kAppTextStyle()),
        backgroundColor: AppColors.success,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.getBackgroundColor(context),
      body: CustomScrollView(
        controller: _mainScrollController,
        slivers: [
          // Enhanced App Bar with gradient
          SliverAppBar(
            leading: IconButton(
              icon: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.grey[100],
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.arrow_back_ios,
                  color: Colors.grey[700],
                  size: 20,
                ),
              ),
              onPressed: () => Navigator.pop(context),
            ),
            expandedHeight: 80,
            floating: false,
            pinned: true,
            elevation: 0,
            backgroundColor: Colors.transparent,
            automaticallyImplyLeading: false,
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
              child: FlexibleSpaceBar(
                titlePadding: const EdgeInsets.only(
                  left: 60,
                  right: 60,
                  bottom: 16,
                ),
                title: Row(
                  children: [
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'filter.title'.tr(),
                            style: kAppTextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: AppColors.getPrimaryTextColor(context),
                            ),
                          ),
                          if (_activeFiltersCount > 0)
                            Container(
                              margin: const EdgeInsets.only(top: 4),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                tr(
                                  'filter.active_count',
                                  namedArgs: {'count': '$_activeFiltersCount'},
                                ),
                                style: kAppTextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.primary,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Filter Content
          SliverToBoxAdapter(
            child: AnimatedBuilder(
              animation: _fadeAnimation,
              builder: (context, child) {
                return FadeTransition(
                  opacity: _fadeAnimation,
                  child: SlideTransition(
                    position: _slideAnimation,
                    child: _buildFilterContent(),
                  ),
                );
              },
            ),
          ),
        ],
      ),

      // Enhanced Bottom Action Bar
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: AppColors.getCardBackgroundColor(context),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.1),
              blurRadius: 20,
              offset: const Offset(0, -5),
            ),
          ],
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(24),
            topRight: Radius.circular(24),
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              children: [
                // Clear All Button
                Expanded(
                  flex: 2,
                  child: OutlinedButton.icon(
                    onPressed:
                        _activeFiltersCount > 0 ? _clearAllFilters : null,
                    icon: Icon(
                      Icons.clear_all_rounded,
                      size: 18,
                      color:
                          _activeFiltersCount > 0
                              ? AppColors.getPrimaryTextColor(context)
                              : AppColors.getHintTextColor(context),
                    ),
                    label: Text(
                      'filter.clear_all'.tr(),
                      style: kAppTextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color:
                            _activeFiltersCount > 0
                                ? AppColors.getPrimaryTextColor(context)
                                : AppColors.getHintTextColor(context),
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      side: BorderSide(
                        color:
                            _activeFiltersCount > 0
                                ? AppColors.getBorderColor(context)
                                : AppColors.getBorderColor(
                                  context,
                                ).withValues(alpha: 0.5),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                  ),
                ),

                const SizedBox(width: 12),

                // Apply Filters Button
                Expanded(
                  flex: 3,
                  child: ElevatedButton.icon(
                    onPressed: _applyFilters,
                    icon: const Icon(Icons.tune_rounded, size: 18),
                    label: Text(
                      _activeFiltersCount > 0
                          ? '($_activeFiltersCount)'
                          : 'filter.view_results'.tr(),
                      style: kAppTextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      elevation: 8,
                      shadowColor: AppColors.primary.withValues(alpha: 0.4),
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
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

  void _applyFilters() {
    final Map<String, dynamic> appliedFilters = Map.from(_selectedFilters);

    if (_selectedColorId != null) {
      appliedFilters['colorId'] = _selectedColorId; // رقم وليس قائمة
    } else {
      appliedFilters.remove('colorId');
    }

    if (_selectedStoneId != null) {
      appliedFilters['stoneId'] = _selectedStoneId; // رقم وليس قائمة
    } else {
      appliedFilters.remove('stoneId');
    }

    // Add price range if not default
    if (_priceRange.start > 0 || _priceRange.end < _maxPrice) {
      appliedFilters['priceRange'] = {
        'min': _priceRange.start,
        'max': _priceRange.end,
      };
    }

    Navigator.pop(context, appliedFilters);
  }

  Widget _buildFilterContent() {
    if (_isLoadingFilters) {
      return _buildEnhancedLoadingState();
    } else if (_filtersError != null) {
      return _buildErrorState();
    }

    final List<Widget> filterSections = [];

    // Colors Section
    filterSections.add(_buildEnhancedColorsSection());

    // Stones Section
    filterSections.add(_buildEnhancedStonesSection());

    // Attributes Sections
    if (_filterData.containsKey('attributes') &&
        _filterData['attributes'] is List) {
      for (final attributeSet in (_filterData['attributes'] as List)) {
        filterSections.add(_buildEnhancedAttributeSection(attributeSet));
      }
    }

    return Column(
      children: [
        ...filterSections,
        const SizedBox(height: 100), // Space for bottom bar
      ],
    );
  }

  Widget _buildEnhancedColorsSection() {
    return _buildEnhancedSection(
      title: 'colors'.tr(),
      icon: Icons.palette_rounded,
      content:
          _colors.isEmpty
              ? _buildEmptyState('')
              : _buildEnhancedRadioList(
                items: _colors,
                selectedId: _selectedColorId,
                onChanged: (val) => setState(() => _selectedColorId = val),
                controller: _colorsScrollController,
              ),
    );
  }

  Widget _buildEnhancedStonesSection() {
    return _buildEnhancedSection(
      title: 'stones'.tr(),
      icon: Icons.diamond_rounded,
      content:
          _stones.isEmpty
              ? _buildEmptyState('')
              : _buildEnhancedRadioList(
                items: _stones,
                selectedId: _selectedStoneId,
                onChanged: (val) => setState(() => _selectedStoneId = val),
                controller: _stonesScrollController,
              ),
    );
  }

  Widget _buildEnhancedAttributeSection(Map<String, dynamic> attributeSet) {
    final String sectionTitle =
        attributeSet['title']?.toString() ?? 'Unknown Attribute';
    final String attributeSetKey =
        attributeSet['slug']?.toString() ??
        attributeSet['id']?.toString() ??
        sectionTitle.toLowerCase().replaceAll(' ', '_');
    final List<dynamic>? attributeValues =
        attributeSet['attributes'] as List<dynamic>?;

    if (attributeValues == null || attributeValues.isEmpty) {
      return _buildEnhancedSection(
        title: sectionTitle,
        icon: Icons.tune_rounded,
        content: _buildEmptyState('No $sectionTitle available'),
      );
    }

    return _buildEnhancedSection(
      title: sectionTitle,
      icon: Icons.tune_rounded,
      content: Wrap(
        spacing: 8,
        runSpacing: 8,
        children:
            attributeValues.map<Widget>((attrValue) {
              final String valueName =
                  attrValue['title']?.toString() ?? 'Unnamed';
              final String valueId = attrValue['slug']?.toString() ?? '';
              if (valueId.isEmpty) return const SizedBox.shrink();

              final String filterMapKey = 'attr_set_$attributeSetKey';
              final bool isSelected =
                  _selectedFilters[filterMapKey]?.contains(valueId) ?? false;

              return _buildEnhancedChip(
                valueName,
                isSelected,
                () => _handleAttributeSetSelection(attributeSetKey, valueId),
              );
            }).toList(),
      ),
    );
  }

  Widget _buildEnhancedSection({
    required String title,
    required IconData icon,
    required Widget content,
  }) {
    final bool isExpanded = _expandedSections.putIfAbsent(title, () => true);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.getCardBackgroundColor(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: AppColors.getBorderColor(context).withValues(alpha: 0.3),
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          // Enhanced Section Header
          InkWell(
            onTap: () => _toggleSectionExpansion(title),
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(20),
              topRight: Radius.circular(20),
            ),
            child: Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    AppColors.primary.withValues(alpha: 0.05),
                    AppColors.primary.withValues(alpha: 0.02),
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(20),
                  topRight: Radius.circular(20),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(icon, size: 20, color: AppColors.primary),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      title,
                      style: kAppTextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppColors.getPrimaryTextColor(context),
                      ),
                    ),
                  ),
                  AnimatedRotation(
                    turns: isExpanded ? 0.5 : 0.0,
                    duration: const Duration(milliseconds: 200),
                    child: Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: AppColors.getSecondaryTextColor(context),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Section Content with Animation
          AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeInOut,
            height: isExpanded ? null : 0,
            child:
                isExpanded
                    ? Padding(padding: const EdgeInsets.all(20), child: content)
                    : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }

  Widget _buildEnhancedChip(String label, bool isSelected, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color:
              isSelected
                  ? AppColors.primary.withValues(alpha: 0.1)
                  : AppColors.getSurfaceColor(context),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color:
                isSelected
                    ? AppColors.primary
                    : AppColors.getBorderColor(context).withValues(alpha: 0.5),
            width: isSelected ? 2 : 1,
          ),
          boxShadow:
              isSelected
                  ? [
                    BoxShadow(
                      color: AppColors.primary.withValues(alpha: 0.2),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ]
                  : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isSelected) ...[
              const Icon(
                Icons.check_circle_rounded,
                size: 16,
                color: AppColors.primary,
              ),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: kAppTextStyle(
                color:
                    isSelected
                        ? AppColors.primary
                        : AppColors.getSecondaryTextColor(context),
                fontSize: 14,
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEnhancedRadioList({
    required List<Map<String, dynamic>> items,
    required int? selectedId,
    required ValueChanged<int?> onChanged,
    required ScrollController controller,
    double maxHeight = 280,
  }) {
    return Container(
      constraints: BoxConstraints(maxHeight: maxHeight),
      decoration: BoxDecoration(
        color: AppColors.getSurfaceColor(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppColors.getBorderColor(context).withValues(alpha: 0.5),
        ),
      ),
      child: Scrollbar(
        controller: controller,
        thumbVisibility: true,
        child: ListView(
          controller: controller,
          shrinkWrap: true,
          children: [
            // All option
            Container(
              decoration: BoxDecoration(
                color:
                    selectedId == null
                        ? AppColors.primary.withValues(alpha: 0.1)
                        : Colors.transparent,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(16),
                  topRight: Radius.circular(16),
                ),
              ),
              child: RadioListTile<int?>(
                value: null,
                groupValue: selectedId,
                onChanged: onChanged,
                title: Text(
                  'All',
                  style: kAppTextStyle(
                    fontSize: 14,
                    fontWeight:
                        selectedId == null ? FontWeight.w600 : FontWeight.w500,
                    color:
                        selectedId == null
                            ? AppColors.primary
                            : AppColors.getPrimaryTextColor(context),
                  ),
                ),
                activeColor: AppColors.primary,
                dense: true,
                visualDensity: VisualDensity.compact,
              ),
            ),

            // Divider
            Divider(
              height: 1,
              color: AppColors.getBorderColor(context).withValues(alpha: 0.3),
            ),

            // Items
            ...items.map((item) {
              final int? id = item['id'] as int?;
              final String name =
                  (item['nameEn'] ?? item['name'] ?? '').toString();
              if (id == null) return const SizedBox.shrink();

              final bool isSelected = selectedId == id;

              return Container(
                decoration: BoxDecoration(
                  color:
                      isSelected
                          ? AppColors.primary.withValues(alpha: 0.1)
                          : Colors.transparent,
                ),
                child: RadioListTile<int?>(
                  value: id,
                  groupValue: selectedId,
                  onChanged: onChanged,
                  title: Text(
                    name,
                    style: kAppTextStyle(
                      fontSize: 14,
                      fontWeight:
                          isSelected ? FontWeight.w600 : FontWeight.w500,
                      color:
                          isSelected
                              ? AppColors.primary
                              : AppColors.getPrimaryTextColor(context),
                    ),
                  ),
                  activeColor: AppColors.primary,
                  dense: true,
                  visualDensity: VisualDensity.compact,
                ),
              );
            }).whereType<Widget>(),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(String message) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppColors.getSurfaceColor(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppColors.getBorderColor(context).withValues(alpha: 0.3),
        ),
      ),
      child: Column(
        children: [
          Icon(
            Icons.inbox_rounded,
            size: 48,
            color: AppColors.getHintTextColor(context),
          ),
          const SizedBox(height: 12),
          Text(
            message,
            style: kAppTextStyle(
              fontSize: 14,
              color: AppColors.getSecondaryTextColor(context),
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildErrorState() {
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppColors.getCardBackgroundColor(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.error.withValues(alpha: 0.2)),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.error_outline_rounded,
            size: 48,
            color: AppColors.error,
          ),
          const SizedBox(height: 16),
          Text(
            'Error Loading Filters',
            style: kAppTextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: AppColors.getPrimaryTextColor(context),
            ),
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
            onPressed: _fetchFilterData,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Retry'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Enhanced Loading State
  Widget _buildEnhancedLoadingState() {
    return Column(
      children: [
        _buildLoadingSectionSkeleton('Price Range', Icons.attach_money_rounded),
        _buildLoadingSectionSkeleton('Category', Icons.category_rounded),
        _buildLoadingSectionSkeleton('Colors', Icons.palette_rounded),
        _buildLoadingSectionSkeleton('Stones', Icons.diamond_rounded),
        _buildLoadingSectionSkeleton('Tags', Icons.label_rounded),
        _buildLoadingSectionSkeleton('Attributes', Icons.tune_rounded),
        const SizedBox(height: 100),
      ],
    );
  }

  Widget _buildLoadingSectionSkeleton(String title, IconData icon) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.getCardBackgroundColor(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: AppColors.getBorderColor(context).withValues(alpha: 0.3),
        ),
      ),
      child: Column(
        children: [
          // Header skeleton
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppColors.getSkeletonColor(context).withValues(alpha: 0.3),
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(20),
                topRight: Radius.circular(20),
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: AppColors.getSkeletonColor(context),
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Container(
                    height: 20,
                    decoration: BoxDecoration(
                      color: AppColors.getSkeletonColor(context),
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
                Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: AppColors.getSkeletonColor(context),
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ],
            ),
          ),

          // Content skeleton
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                if (title == 'Price Range') ...[
                  // Price range specific skeleton
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        width: 60,
                        height: 30,
                        decoration: BoxDecoration(
                          color: AppColors.getSkeletonColor(context),
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      Container(
                        width: 60,
                        height: 30,
                        decoration: BoxDecoration(
                          color: AppColors.getSkeletonColor(context),
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Container(
                    height: 40,
                    decoration: BoxDecoration(
                      color: AppColors.getSkeletonColor(context),
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
                ] else if (title == 'Category') ...[
                  // Dropdown skeleton
                  Container(
                    height: 48,
                    decoration: BoxDecoration(
                      color: AppColors.getSkeletonColor(context),
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                ] else ...[
                  // Chips skeleton
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: List.generate(6, (index) {
                      final widths = [60.0, 80.0, 70.0, 90.0, 65.0, 75.0];
                      final width = widths[index % widths.length];
                      return Container(
                        width: width,
                        height: 36,
                        decoration: BoxDecoration(
                          color: AppColors.getSkeletonColor(context),
                          borderRadius: BorderRadius.circular(12),
                        ),
                      );
                    }),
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
