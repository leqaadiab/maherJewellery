import 'package:martfury/src/service/base_service.dart';
import 'package:martfury/src/service/endpoints.dart';

import '../model/shipping_method.dart';

class ShippingService extends BaseService {
  /// GET /api/shippingMethods
  Future<List<ShippingMethod>> getShippingMethods() async {
    final res = await get(ApiPaths.shippingMethods);
    final List data =
        (res is Map && res['data'] is List) ? res['data'] as List : const [];
    return data
        .map((e) => ShippingMethod.fromJson(e as Map<String, dynamic>))
        .toList();
  }
}
