import 'package:flutter/foundation.dart';
import 'package:martfury/src/model/ad.dart';
import 'package:martfury/src/service/base_service.dart';

class AdService extends BaseService {
  static const String _uploadsBase =
      'https:maherjewellery.com.sa:4000/uploads/';

  Future<List<Ad>> getAds({String? position}) async {
    String endpoint = '/api/v1/ecommerce/ads';
    if (position != null && position.isNotEmpty) {
      endpoint += '?position=$position';
    }

    try {
      final res = await get(endpoint);

      final List<dynamic> items = _extractItems(res);

      String _asStr(dynamic v) => v?.toString() ?? '';
      int _asInt(dynamic v) => int.tryParse(v?.toString() ?? '') ?? 0;

      String? _abs(dynamic v) {
        if (v == null) return null;
        final s = v.toString();
        if (s.isEmpty) return null;
        return s.startsWith('http') ? s : '$_uploadsBase$s';
      }

      return items
          .map<Ad>((raw) {
            final m = Map<String, dynamic>.from(raw as Map);

            final id = _asInt(m['id']);
            final name = _asStr(m['name'] ?? m['title'] ?? m['key'] ?? '');
            final image =
                _abs(
                  m['image'] ??
                      m['img'] ??
                      m['banner'] ??
                      m['banar'] ??
                      m['url'],
                ) ??
                '';
            final link = _asStr(
              m['link'] ?? m['href'] ?? m['target_url'] ?? m['url_link'],
            );
            final pos = _asStr(m['position'] ?? m['key'] ?? m['place']);

            return Ad(
              id: id,
              name: name,
              image: image,
              link: link.isEmpty ? null : link,
              position: pos.isEmpty ? null : pos,
            );
          })
          .where((a) => a.image.isNotEmpty)
          .toList();
    } catch (e, st) {
      debugPrint('getAds error: $e\n$st');
      return [];
    }
  }

  List<dynamic> _extractItems(dynamic res) {
    dynamic d = res;
    if (d is Map && d['data'] != null) d = d['data'];
    if (d is Map && d['list'] != null) d = d['list'];
    if (d is Map && d['items'] != null) d = d['items'];
    if (d is Map && d['rows'] != null) d = d['rows'];
    if (d is List) return d;

    if (d is Map) {
      return d.values.where((v) => v is Map).cast<Map>().toList();
    }
    return const [];
  }
}
