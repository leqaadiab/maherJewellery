import 'package:martfury/src/model/address.dart';
import 'package:martfury/src/service/base_service.dart';

class AddressService extends BaseService {
  /// GET /api/addresses?usersId=34
  Future<List<Address>> getAddresses({required int usersId}) async {
    try {
      final res = await get('/api/addresses?usersId=$usersId');
      final List data = (res['data'] ?? []) as List;
      return data
          .map((e) => Address.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (e) {
      throw Exception('Failed to fetch addresses: $e');
    }
  }

  /// GET /api/addresses/{id}
  Future<Address> getAddress(int id) async {
    try {
      final res = await get('/api/addresses/$id');
      final Map<String, dynamic> data =
          (res['data'] ?? {}) as Map<String, dynamic>;
      return Address.fromJson(data);
    } catch (e) {
      throw Exception('Failed to fetch address: $e');
    }
  }

  /// POST /api/addresses
  Future<Address> createAddress({
    required String name,
    required String firstName,
    required String lastName,
    String company = '',
    required String address,
    String apartment = '',
    String zip = '',
    required String phone,
    required String email,
    required int citiesId,
  }) async {
    try {
      final payload = {
        "name": name,
        "firstName": firstName,
        "lastName": lastName,
        "company": company,
        "address": address,
        "apartment": apartment,
        "zip": zip,
        "phone": phone,
        "email": email,
        "citiesId": citiesId,
      };
      final res = await post('/api/addresses', payload);
      final Map<String, dynamic> data =
          (res['data'] ?? {}) as Map<String, dynamic>;
      return Address.fromJson(data);
    } catch (e) {
      throw Exception('Failed to create address: $e');
    }
  }

  /// PUT /api/addresses/{id}
  Future<bool> updateAddress({
    required int id,
    required String name,
    required String firstName,
    required String lastName,
    String company = '',
    required String address,
    String apartment = '',
    String zip = '',
    required String phone,
    required String email,
    required int citiesId,
  }) async {
    try {
      final payload = {
        "id": id,
        "name": name,
        "firstName": firstName,
        "lastName": lastName,
        "company": company,
        "address": address,
        "apartment": apartment,
        "zip": zip,
        "phone": phone,
        "email": email,
        "citiesId": citiesId,
      };
      final res = await put('/api/addresses/$id', payload);

      int affected = 0;
      if (res is Map && res['affected'] != null) {
        affected = (res['affected'] as num).toInt();
      } else if (res is Map &&
          res['data'] is Map &&
          res['data']['affected'] != null) {
        affected = (res['data']['affected'] as num).toInt();
      }
      return affected > 0;
    } catch (e) {
      throw Exception('Failed to update address: $e');
    }
  }

  /// DELETE /api/addresses/{id}
  Future<bool> deleteAddress(int id) async {
    try {
      final res = await delete('/api/addresses/$id', {});
      if (res is Map && res['data'] is Map) {
        final data = res['data'] as Map;
        final affected = (data['affected'] ?? 0) as int;
        return affected > 0;
      }
      return true;
    } catch (e) {
      throw Exception('Failed to delete address: $e');
    }
  }
}
