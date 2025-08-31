import 'package:flutter/foundation.dart';
import 'package:martfury/src/model/brand.dart';
import 'package:martfury/src/service/base_service.dart';

class BrandService extends BaseService {
  // لو اللوجو بيرجع اسم ملف فقط من السيرفر
  static const String _uploadsBase =
      'https://maherjewellery.com.sa:4000/uploads/';

  Future<List<Brand>> getBrands({bool? isFeatured}) async {
    String endpoint = '/api/v1/ecommerce/brands';
    if (isFeatured != null) {
      endpoint += '?is_featured=${isFeatured ? '1' : '0'}';
    }

    try {
      final res = await get(endpoint);

      // استخرجي الليست بغضّ النظر عن شكل الريسبونس
      final List<dynamic> items = _extractItems(res);

      int _asInt(dynamic v) => int.tryParse(v?.toString() ?? '') ?? 0;
      String _asStr(dynamic v) => v?.toString() ?? '';

      String? _toAbsoluteLogo(dynamic v) {
        if (v == null) return null;
        final s = v.toString();
        if (s.isEmpty) return null;
        // لو مش URL، ابنِه على مجلّد الرفع
        return s.startsWith('http') ? s : '$_uploadsBase$s';
      }

      return items.map<Brand>((raw) {
        final m = Map<String, dynamic>.from(raw as Map);

        // نطبّع الفورمات للي Brand.fromJson متوقعه
        final normalized = <String, dynamic>{
          'id': _asInt(m['id']),
          'name': _asStr(m['name'] ?? m['nameEn']),
          'slug': _asStr(m['slug'] ?? m['nameEn'] ?? m['name']),
          'logo': _toAbsoluteLogo(m['logo'] ?? m['image'] ?? m['icon']),
          // لو API ما بيرجعش logo_with_sizes سيبها null
          'logo_with_sizes':
              (m['logo_with_sizes'] is Map) ? m['logo_with_sizes'] : null,
          'description': _asStr(m['description'] ?? m['descriptionEn']),
          // تقبّل 1/0 أو true/false
          'is_featured':
              (m['is_featured'] == 1 || m['isFeatured'] == true) ? 1 : 0,
          'website': _asStr(m['website']),
        };

        return Brand.fromJson(normalized);
      }).toList();
    } catch (e, st) {
      debugPrint('getBrands error: $e\n$st');
      // رجّعي List فاضية بدل ما تكسر الصفحة
      return [];
    }
  }

  // يدور على الليست بغض النظر عن عمقها
  List<dynamic> _extractItems(dynamic res) {
    dynamic d = res;
    if (d is Map && d['data'] != null) d = d['data'];
    if (d is Map && d['list'] != null) d = d['list'];
    if (d is Map && d['items'] != null) d = d['items'];
    if (d is List) return d;
    return const [];
  }
}
