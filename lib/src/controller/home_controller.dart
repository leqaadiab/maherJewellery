import 'package:flutter/cupertino.dart';
import 'package:get/get.dart';
import 'package:martfury/src/model/ad.dart';
import 'package:martfury/src/model/brand.dart';
import 'package:martfury/src/model/category.dart';
import 'package:martfury/src/model/product.dart';
import 'package:martfury/src/service/ad_service.dart';
import 'package:martfury/src/service/brand_service.dart';
import 'package:martfury/src/service/category_service.dart';
import 'package:martfury/src/service/product_service.dart';

class HomeController extends GetxController {
  final CategoryService _categoryService = CategoryService();
  final ProductService _productService = ProductService();
  final AdService _adService = AdService();
  final BrandService _brandService = BrandService();

  // Reactive state variables
  final isLoading = true.obs;
  final adsLoading = true.obs;
  final error = RxnString(); // Rxn<String> for nullable string
  final adsError = RxnString(); // Added for ads error state
  final featuredCategories = <Category>[].obs;
  final featuredBrands = <Brand>[].obs;
  final flashSaleProducts = <Map<String, dynamic>>[].obs;
  final flashSaleEndTime =
      Rxn<DateTime>(); // Rxn<DateTime> for nullable DateTime
  final flashSaleName = ''.obs;
  final categoryProducts = <int, List<Product>>{}.obs;
  final ads = <Ad>[].obs;

  @override
  void onInit() {
    super.onInit();
    loadAllData();
    loadAds();
  }

  Future<void> loadAds() async {
    adsLoading.value = true;
    adsError.value = null;
    try {
      final fetchedAds = await _adService.getAds();

      ads.assignAll(fetchedAds);
    } catch (e) {
      adsError.value = e.toString();
      ads.assignAll([]); // Clear ads on error
    } finally {
      adsLoading.value = false;
    }
  }

  // home_controller.dart
  Future<void> loadAllData() async {
    isLoading.value = true;
    error.value = null;

    try {
      // 1) Flash sale
      // try {
      //   final flashSaleData = await _productService.getFlashSaleProducts();
      //   if (flashSaleData.isNotEmpty) {
      //     flashSaleEndTime.value = flashSaleData['endDate'] as DateTime?;
      //     flashSaleName.value = flashSaleData['name'] as String? ?? '';
      //     final list = (flashSaleData['products'] as List?) ?? const [];
      //     flashSaleProducts.assignAll(
      //       list.map<Map<String, dynamic>>((e) => Map<String, dynamic>.from(e)),
      //     );
      //   } else {
      //     flashSaleProducts.clear();
      //   }
      // } catch (e) {
      //   debugPrint('flashSale error: $e');
      //   flashSaleProducts.clear();
      // }

      // 2) Featured categories
      List<Category> categories = [];
      try {
        categories = await _categoryService.getCategoriesTree();
        featuredCategories.assignAll(categories);
      } catch (e) {
        debugPrint('categories error: $e');
        featuredCategories.clear();
      }

      // 3) Featured brands (ما نخليش أي error يطلع لفوق)
      try {
        final brands = await _brandService.getBrands(isFeatured: true);
        featuredBrands.assignAll(brands);
      } catch (e) {
        debugPrint('brands error: $e');
        featuredBrands.clear();
      }

      // 4) Products per category
      try {
        await Future.wait(categories.map((c) => loadProductsForCategory(c.id)));
      } catch (e) {
        debugPrint('category products error: $e');
      }
    } finally {
      isLoading.value = false;
    }
  }

  Future<void> loadProductsForCategory(int categoryId) async {
    try {
      final products = await _productService.getAllProducts(
        filter: {
          'categories': [categoryId],
        },
        order: 'default_sorting',
      );

      categoryProducts[categoryId] = products['data'];
      categoryProducts.refresh();
    } catch (e) {
      categoryProducts[categoryId] = [];
      categoryProducts.refresh();
    }
  }
}
