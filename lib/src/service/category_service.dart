// lib/src/service/category_service.dart
import 'package:martfury/src/model/category.dart';
import 'package:martfury/src/service/base_service.dart';

class CategoryService extends BaseService {
  /// featured / all (fallback)
  Future<List<Category>> getCategories({
    bool? isFeatured,
    int limit = 8,
  }) async {
    try {
      // لو عندك endpoint صريح لكل الأقسام
      final res = await get('/api/categores/getAll');

      // دعم أكثر من شكل للرد
      final data = res['data'];
      final List<dynamic> raw =
          data is List ? data : (data?['items'] as List? ?? <dynamic>[]);

      final cats =
          raw.whereType<Map<String, dynamic>>().map(Category.fromJson).toList();

      if (isFeatured == true) {
        final featured = cats.where((c) => c.isFeatured).toList();
        if (featured.isNotEmpty) return featured.take(limit).toList();
        return cats.take(limit).toList(); // fallback
      }
      return cats;
    } catch (e) {
      // fallback أخير: هات الشجرة وخد أول limit
      final tree = await getCategoriesTree();
      return isFeatured == true
          ? (tree.where((c) => c.isFeatured).isNotEmpty
              ? tree.where((c) => c.isFeatured).take(limit).toList()
              : tree.take(limit).toList())
          : tree;
    }
  }

  Future<List<Category>> getCategoriesTree() async {
    const endpoint = '/api/categores/getTree';
    final response = await get(endpoint);
    final List<dynamic> categoriesJson = (response['data'] as List?) ?? [];
    return categoriesJson
        .whereType<Map<String, dynamic>>()
        .map(Category.fromJson)
        .toList();
  }

  Future<List<Category>> getAllCategories() async {
    const endpoint = '/api/categores/getAll';
    final response = await get(endpoint);
    final List<dynamic> categoriesJson = (response['data'] as List?) ?? [];
    return categoriesJson
        .whereType<Map<String, dynamic>>()
        .map(Category.fromJson)
        .toList();
  }

  Future<Map<String, dynamic>> getCategoryProducts({
    required String slug,
    String? parentSlug, // جديد: نمرّره عند الضغط على ابن
    int page = 1,
    int limit = 12,
  }) async {
    Future<Map<String, dynamic>> _hit(String s) async {
      final endpoint =
          '/api/categores/getData?limit=$limit&page=$page&slug=${Uri.encodeComponent(s)}';

      // ملاحظة: الـ API في الموقع بيستخدم POST بالـ querystring فقط
      final res = await post(endpoint, {}); // خلي body فاضي

      final data = (res['data'] as Map?) ?? const {};
      final list = (data['list'] as Map?) ?? const {};
      return {
        'items': (list['items'] as List?) ?? const [],
        'meta': (list['meta'] as Map?) ?? const {},
        'path': (data['path'] as List?) ?? const [],
      };
    }

    // 1) جرّب الـ slug كما هو
    var out = await _hit(slug);
    final items = out['items'] as List;

    if (items.isNotEmpty) return out;

    // 2) جرّب صور بديلة (لو في مسافات/حروف كبيرة)
    if (slug.trim() != slug) {
      out = await _hit(slug.trim());
      if ((out['items'] as List).isNotEmpty) return out;
    }
    final lower = slug.toLowerCase();
    if (lower != slug) {
      out = await _hit(lower);
      if ((out['items'] as List).isNotEmpty) return out;
    }

    // 3) لو مافيش منتجات على الإبن، جرّب الأب (زي ما الموقع بيعمل مع Wedding)
    if (parentSlug != null && parentSlug.isNotEmpty) {
      out = await _hit(parentSlug);
      if ((out['items'] as List).isNotEmpty) return out;
    }

    // لو مافيش برضه، رجّع نتيجة فاضية
    return out;
  }
}
