import 'dart:core';

import 'package:martfury/src/service/base_service.dart';
import 'package:martfury/src/service/endpoints.dart';

import '../model/payment_type.dart';

class PaymentService extends BaseService {
  Future<List<PaymentType>> getPaymentTypes(double amount) async {
    final res = await get(ApiPaths.paymentTypes(amount));
    final List data =
        (res is Map && res['data'] is List) ? res['data'] as List : const [];
    return data
        .map((e) => PaymentType.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<Uri?> createCheckout({
    required int cartsId,
    required String paymentType,
    required int instalments,
    required String locale,
  }) async {
    final payload = {
      "locale": locale,
      "payment_type": paymentType,
      "instalments": instalments,
      "cartsId": cartsId,
    };

    final res = await post(ApiPaths.createCheckout, payload);
    final url = (res is Map) ? (res['data']?['checkoutUrl']?.toString()) : null;
    return (url == null || url.isEmpty) ? null : Uri.parse(url);
  }

  // في ملف payment_service.dart
  Future<Uri?> createGeideaCheckout({required int cartsId}) async {
    final payload = {"cartsId": cartsId};

    final res = await post(ApiPaths.createGeideaCheckout, payload);
    final url = (res is Map) ? (res['data']?['checkoutUrl']?.toString()) : null;
    return (url == null || url.isEmpty) ? null : Uri.parse(url);
  }
}
