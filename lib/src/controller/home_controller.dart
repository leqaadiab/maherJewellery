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
  final error = RxnString();
  final adsError = RxnString();

  final featuredCategories = <Category>[].obs;
  final allCategories = <Category>[].obs; // 👈 جديد: كل الفئات
  final featuredBrands = <Brand>[].obs;

  final flashSaleProducts = <Map<String, dynamic>>[].obs;
  final flashSaleEndTime = Rxn<DateTime>();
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
      ads.assignAll([]);
    } finally {
      adsLoading.value = false;
    }
  }

  Future<void> loadAllData() async {
    isLoading.value = true;
    error.value = null;

    try {
      // 1) Featured categories
      List<Category> categories = [];
      try {
        categories = await _categoryService.getCategoriesTree();

        // 👇 نخلي أول 8 بس للأقسام المميزة
        if (categories.length > 8) {
          featuredCategories.assignAll(categories.take(8));
        } else {
          featuredCategories.assignAll(categories);
        }

        // 👇 كل الفئات للجزء الجديد
        allCategories.assignAll(categories);
      } catch (e) {
        debugPrint('categories error: $e');
        featuredCategories.clear();
        allCategories.clear();
      }

      // 2) Featured brands
      try {
        final brands = await _brandService.getBrands(isFeatured: true);
        featuredBrands.assignAll(brands);
      } catch (e) {
        debugPrint('brands error: $e');
        featuredBrands.clear();
      }

      // 3) Products per category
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
