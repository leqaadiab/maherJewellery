// lib/src/service/user_service.dart
import 'package:martfury/src/service/base_service.dart';

import 'endpoints.dart';

class UserService extends BaseService {
  int? _cachedUserId;

  Future<int> getMyId() async {
    if (_cachedUserId != null) return _cachedUserId!;
    final res = await get(ApiPaths.getProfile); // لازم Authorization
    final id = (res['data']?['id'] as num?)?.toInt();
    if (id == null) {
      throw Exception('لازم تسجيل دخول قبل استخدام المفضلة');
    }
    _cachedUserId = id;
    return id;
  }
}
