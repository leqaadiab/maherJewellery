import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:martfury/src/service/product_service.dart';
import 'package:martfury/src/theme/app_colors.dart';
import 'package:martfury/src/theme/app_fonts.dart';

class FilterScreen extends StatefulWidget {
  final int? categoryId;
  final int? brandId;

  const FilterScreen({super.key, this.categoryId, this.brandId});

  @override
  State<FilterScreen> createState() => _FilterScreenState();
}

class _FilterScreenState extends State<FilterScreen> {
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

  // ScrollControllers (fix Scrollbar assertion)
  late final ScrollController _colorsScrollController;
  late final ScrollController _stonesScrollController;

  // UI state
  final Map<String, bool> _expandedSections = {};
  int? _selectedCategoryId;

  @override
  void initState() {
    super.initState();
    _selectedCategoryId = widget.categoryId;
    _colorsScrollController = ScrollController();
    _stonesScrollController = ScrollController();

    _fetchFilterData();
    _fetchColorsAndStones();
  }

  @override
  void dispose() {
    _colorsScrollController.dispose();
    _stonesScrollController.dispose();
    super.dispose();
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
      // يمكن إظهار تنبيه بسيط إن رغبت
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

      final Map<String, dynamic> safe =
          filters is Map<String, dynamic> ? filters : <String, dynamic>{};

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
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _filtersError = e.toString();
        _isLoadingFilters = false;
        _filterData = <String, dynamic>{};
      });
    }
  }

  void _handleBrandSelection(String brandId) {
    setState(() {
      const filterKey = 'brands';
      _selectedFilters.putIfAbsent(filterKey, () => []);
      if (_selectedFilters[filterKey]!.contains(brandId)) {
        _selectedFilters[filterKey]!.remove(brandId);
        if (_selectedFilters[filterKey]!.isEmpty) {
          _selectedFilters.remove(filterKey);
        }
      } else {
        _selectedFilters[filterKey]!.add(brandId);
      }
    });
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

  @override
  Widget build(BuildContext context) {
    final List<Widget> filterSections = [];

    if (_isLoadingFilters) {
      filterSections.addAll(_buildLoadingState());
    } else if (_filtersError != null) {
      filterSections.add(
        Padding(
          padding: const EdgeInsets.all(16.0),
          child: Text('Error loading filters: $_filtersError'),
        ),
      );
    } else {
      // === By Category ===
      if (_filterData.containsKey('categories') &&
          _filterData['categories'] is List &&
          (_filterData['categories'] as List).isNotEmpty) {
        filterSections.add(
          _buildSection(
            'By Category',
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                border: Border.all(color: AppColors.getBorderColor(context)),
                borderRadius: BorderRadius.circular(8),
                color: AppColors.getSurfaceColor(context),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String?>(
                  isExpanded: true,
                  value: _selectedCategoryId?.toString(),
                  hint: Text(
                    'Select Category',
                    style: kAppTextStyle(
                      color: AppColors.getHintTextColor(context),
                      fontSize: 14,
                    ),
                  ),
                  items: <DropdownMenuItem<String?>>[
                    DropdownMenuItem<String?>(
                      value: null,
                      child: Text(
                        'All Categories',
                        style: kAppTextStyle(
                          fontSize: 14,
                          color: AppColors.getPrimaryTextColor(context),
                        ),
                      ),
                    ),
                    ...(_filterData['categories'] as List<dynamic>)
                        .map<DropdownMenuItem<String?>>((category) {
                          final String name =
                              category['name']?.toString() ??
                              'Unnamed Category';
                          final String id = category['id']?.toString() ?? '';
                          if (id.isEmpty) {
                            return const DropdownMenuItem(
                              value: null,
                              child: SizedBox.shrink(),
                            );
                          }
                          return DropdownMenuItem<String?>(
                            value: id,
                            child: Text(
                              name,
                              style: kAppTextStyle(
                                fontSize: 14,
                                color: AppColors.getPrimaryTextColor(context),
                              ),
                            ),
                          );
                        })
                        .toList(),
                  ],
                  onChanged: (String? value) {
                    setState(() {
                      if (value == null || value.isEmpty) {
                        _selectedFilters.remove('categories');
                        _selectedCategoryId = null;
                      } else {
                        _selectedFilters['categories'] = [value];
                        _selectedCategoryId = int.tryParse(value);
                      }
                    });
                    _fetchFilterData();
                  },
                ),
              ),
            ),
          ),
        );
      }

      // === Colors (radio) ===
      filterSections.add(
        _buildSection(
          'Colors',
          _colors.isEmpty
              ? const Padding(
                padding: EdgeInsets.symmetric(vertical: 8.0),
                child: Text('No colors available.'),
              )
              : _buildRadioList(
                items: _colors,
                selectedId: _selectedColorId,
                onChanged: (val) => setState(() => _selectedColorId = val),
                controller: _colorsScrollController, // 👈 مهم
              ),
        ),
      );

      // === Stones (radio) ===
      filterSections.add(
        _buildSection(
          'Stones',
          _stones.isEmpty
              ? const Padding(
                padding: EdgeInsets.symmetric(vertical: 8.0),
                child: Text('No stones available.'),
              )
              : _buildRadioList(
                items: _stones,
                selectedId: _selectedStoneId,
                onChanged: (val) => setState(() => _selectedStoneId = val),
                controller: _stonesScrollController, // 👈 مهم
              ),
        ),
      );

      // === Tags ===
      if (_filterData.containsKey('tags') &&
          _filterData['tags'] is List &&
          (_filterData['tags'] as List).isNotEmpty) {
        filterSections.add(
          _buildSection(
            'By Tag',
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children:
                  (_filterData['tags'] as List<dynamic>).map<Widget>((tag) {
                    final String name =
                        tag['name']?.toString() ?? 'Unnamed Tag';
                    final String slug = tag['slug']?.toString() ?? '';
                    if (slug.isEmpty) return const SizedBox.shrink();
                    final bool isSelected =
                        _selectedFilters['tags']?.contains(slug) ?? false;
                    return _buildChip(
                      name,
                      isSelected,
                      (String _) => _handleTagSelection(slug),
                    );
                  }).toList(),
            ),
          ),
        );
      }

      // === Attributes ===
      if (_filterData.containsKey('attributes') &&
          _filterData['attributes'] is List) {
        for (final attributeSet in (_filterData['attributes'] as List)) {
          final String sectionTitle =
              attributeSet['title']?.toString() ?? 'Unknown Attribute';
          final String attributeSetKey =
              attributeSet['slug']?.toString() ??
              attributeSet['id']?.toString() ??
              sectionTitle.toLowerCase().replaceAll(' ', '_');
          final List<dynamic>? attributeValues =
              attributeSet['attributes'] as List<dynamic>?;

          if (attributeValues != null && attributeValues.isNotEmpty) {
            filterSections.add(
              _buildSection(
                'By $sectionTitle',
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children:
                      attributeValues.map<Widget>((attrValue) {
                        final String valueName =
                            attrValue['title']?.toString() ?? 'Unnamed';
                        final String valueId =
                            attrValue['slug']?.toString() ?? '';
                        if (valueId.isEmpty) return const SizedBox.shrink();

                        final String filterMapKey = 'attr_set_$attributeSetKey';
                        final bool isSelected =
                            _selectedFilters[filterMapKey]?.contains(valueId) ??
                            false;

                        return _buildChip(
                          valueName,
                          isSelected,
                          (String _) => _handleAttributeSetSelection(
                            attributeSetKey,
                            valueId,
                          ),
                        );
                      }).toList(),
                ),
              ),
            );
          } else {
            filterSections.add(
              _buildSection(
                'By $sectionTitle',
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8.0),
                  child: Text('No $sectionTitle available.'),
                ),
              ),
            );
          }
        }
      }
    }

    return Scaffold(
      backgroundColor: AppColors.getBackgroundColor(context),
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        elevation: 0,
        automaticallyImplyLeading: false,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.black),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'filter.title'.tr(),
          style: kAppTextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: Colors.black,
          ),
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [...filterSections, const SizedBox(height: 16)],
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.getSurfaceColor(context),
              boxShadow: [
                BoxShadow(
                  color: AppColors.getBorderColor(context).withOpacity(0.3),
                  spreadRadius: 1,
                  blurRadius: 4,
                  offset: const Offset(0, -1),
                ),
              ],
            ),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {
                      setState(() {
                        _selectedFilters.clear();
                        _priceRange = RangeValues(0, _maxPrice);
                        _selectedColorId = null;
                        _selectedStoneId = null;
                      });
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.getPrimaryTextColor(context),
                      backgroundColor: AppColors.getSurfaceColor(context),
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      side: BorderSide(
                        color: AppColors.getBorderColor(context),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    child: Text(
                      'filter.clear_all'.tr(),
                      style: kAppTextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: AppColors.getPrimaryTextColor(context),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () {
                      final Map<String, dynamic> appliedFilters = Map.from(
                        _selectedFilters,
                      );

                      if (_selectedColorId != null) {
                        appliedFilters['colorId'] = _selectedColorId;
                      } else {
                        appliedFilters.remove('colorId');
                      }

                      if (_selectedStoneId != null) {
                        appliedFilters['stoneId'] = _selectedStoneId;
                      } else {
                        appliedFilters.remove('stoneId');
                      }

                      Navigator.pop(context, appliedFilters);
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    child: Text(
                      'filter.view_results'.tr(),
                      style: kAppTextStyle(
                        fontSize: 16,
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
      ),
    );
  }

  Widget _buildSection(String title, Widget content) {
    final bool isExpanded = _expandedSections.putIfAbsent(title, () => true);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          onTap: () => _toggleSectionExpansion(title),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  title,
                  style: kAppTextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppColors.getPrimaryTextColor(context),
                  ),
                ),
                Icon(
                  isExpanded
                      ? Icons.keyboard_arrow_up
                      : Icons.keyboard_arrow_down,
                  color: AppColors.getSecondaryTextColor(context),
                ),
              ],
            ),
          ),
        ),
        if (isExpanded)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: content,
          ),
        const Divider(height: 32),
      ],
    );
  }

  Widget _buildChip(
    String label,
    bool isSelected,
    ValueChanged<String> onSelected,
  ) {
    return FilterChip(
      label: Text(
        label,
        style: kAppTextStyle(
          color:
              isSelected
                  ? Colors.black
                  : AppColors.getSecondaryTextColor(context),
          fontSize: 14,
        ),
      ),
      selected: isSelected,
      onSelected: (bool selected) => onSelected(label),
      backgroundColor: AppColors.getSurfaceColor(context),
      selectedColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color:
              isSelected
                  ? AppColors.primary
                  : AppColors.getBorderColor(context),
        ),
      ),
      showCheckmark: false,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    );
  }

  /// قائمة راديو للّون/الحجر مع Scrollbar له نفس الـ controller
  Widget _buildRadioList({
    required List<Map<String, dynamic>> items,
    required int? selectedId,
    required ValueChanged<int?> onChanged,
    required ScrollController controller,
    double maxHeight = 280,
  }) {
    return Container(
      constraints: BoxConstraints(maxHeight: maxHeight),
      decoration: BoxDecoration(
        border: Border.all(color: AppColors.getBorderColor(context)),
        borderRadius: BorderRadius.circular(8),
        color: AppColors.getSurfaceColor(context),
      ),
      child: Scrollbar(
        controller: controller, // 👈 مهم
        thumbVisibility: true,
        child: ListView(
          controller: controller, // 👈 مهم
          shrinkWrap: true,
          children: [
            RadioListTile<int?>(
              value: null,
              groupValue: selectedId,
              onChanged: onChanged,
              title: Text('All', style: kAppTextStyle(fontSize: 14)),
              dense: true,
              visualDensity: VisualDensity.compact,
            ),
            ...items.map((m) {
              final int? id = m['id'] as int?;
              final String name = (m['nameEn'] ?? m['name'] ?? '').toString();
              if (id == null) return const SizedBox.shrink();
              return RadioListTile<int?>(
                value: id,
                groupValue: selectedId,
                onChanged: onChanged,
                title: Text(name, style: kAppTextStyle(fontSize: 14)),
                dense: true,
                visualDensity: VisualDensity.compact,
              );
            }).whereType<Widget>(),
          ],
        ),
      ),
    );
  }

  // ===== Skeletons =====
  List<Widget> _buildLoadingState() {
    return [
      _buildCategorySkeletonSection(),
      _buildBrandSkeletonSection(),
      _buildPriceSkeletonSection(),
      _buildTagSkeletonSection(),
      _buildAttributeSkeletonSection(),
      _buildAttributeSkeletonSection(),
    ];
  }

  Widget _buildCategorySkeletonSection() {
    return _buildSkeletonSection(
      'By Category',
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
        decoration: BoxDecoration(
          border: Border.all(color: AppColors.getBorderColor(context)),
          borderRadius: BorderRadius.circular(8),
          color: AppColors.getSurfaceColor(context),
        ),
        child: Row(
          children: [
            Expanded(
              child: Container(
                height: 16,
                decoration: BoxDecoration(
                  color: AppColors.getSkeletonColor(context),
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                color: AppColors.getSkeletonColor(context),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBrandSkeletonSection() {
    return _buildSkeletonSection(
      'By Brand',
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: List.generate(6, (index) => _buildChipSkeleton(index)),
      ),
    );
  }

  Widget _buildPriceSkeletonSection() {
    return _buildSkeletonSection(
      'By Price',
      Column(
        children: [
          Container(
            height: 40,
            margin: const EdgeInsets.symmetric(horizontal: 16),
            child: Stack(
              children: [
                Positioned(
                  top: 18,
                  left: 0,
                  right: 0,
                  child: Container(
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.getSkeletonColor(context),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Positioned(
                  top: 12,
                  left: 20,
                  child: Container(
                    width: 16,
                    height: 16,
                    decoration: BoxDecoration(
                      color: AppColors.getSkeletonColor(context),
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
                Positioned(
                  top: 12,
                  right: 40,
                  child: Container(
                    width: 16,
                    height: 16,
                    decoration: BoxDecoration(
                      color: AppColors.getSkeletonColor(context),
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  width: 40,
                  height: 14,
                  decoration: BoxDecoration(
                    color: AppColors.getSkeletonColor(context),
                    borderRadius: BorderRadius.circular(7),
                  ),
                ),
                Container(
                  width: 50,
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
    );
  }

  Widget _buildTagSkeletonSection() {
    return _buildSkeletonSection(
      'By Tag',
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: List.generate(4, (index) => _buildChipSkeleton(index)),
      ),
    );
  }

  Widget _buildAttributeSkeletonSection() {
    return _buildSkeletonSection(
      'By Attribute',
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: List.generate(5, (index) => _buildChipSkeleton(index)),
      ),
    );
  }

  Widget _buildSkeletonSection(String title, Widget content) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                width: 120,
                height: 16,
                decoration: BoxDecoration(
                  color: AppColors.getSkeletonColor(context),
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: AppColors.getSkeletonColor(context),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: content,
        ),
        const Divider(height: 32),
      ],
    );
  }

  Widget _buildChipSkeleton(int index) {
    final widths = [50.0, 70.0, 60.0, 80.0, 55.0, 65.0];
    final width = widths[index % widths.length];

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.getSurfaceColor(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.getBorderColor(context)),
      ),
      child: Container(
        width: width,
        height: 14,
        decoration: BoxDecoration(
          color: AppColors.getSkeletonColor(context),
          borderRadius: BorderRadius.circular(7),
        ),
      ),
    );
  }
}
