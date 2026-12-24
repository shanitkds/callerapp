import '../../../core/api/api_client.dart';
import '../../../core/api/api_endpoints.dart';
import '../../../core/api/paginated.dart';
import '../../auth/models/user.dart';

/// The Admin-only staff section. The backend rejects these calls for Staff
/// and never lets the API create an admin.
///
/// Staff accounts have the same shape as the signed-in user, so they use the
/// [User] model.
class StaffService {
  /// `GET /staff/?search=&is_active=`
  Future<Paginated<User>> list({int page = 1, String search = '', bool? isActive}) {
    return ApiClient.guard(() async {
      final response = await ApiClient.dio.get<Map<String, dynamic>>(
        ApiEndpoints.staff,
        queryParameters: {
          'page': page,
          if (search.trim().isNotEmpty) 'search': search.trim(),
          'is_active': ?isActive,
        },
      );
      return Paginated.fromJson(response.data!, User.fromJson);
    });
  }

  /// `GET /staff/{id}/`
  Future<User> get(int id) {
    return ApiClient.guard(() async {
      final response = await ApiClient.dio.get<Map<String, dynamic>>(ApiEndpoints.staffDetail(id));
      return User.fromJson(response.data!);
    });
  }

  /// `POST /staff/`. The role is always STAFF; it cannot be chosen.
  Future<User> create({
    required String name,
    required String username,
    required String email,
    required String phone,
    required String password,
  }) {
    return ApiClient.guard(() async {
      final response = await ApiClient.dio.post<Map<String, dynamic>>(
        ApiEndpoints.staff,
        data: {
          'name': name.trim(),
          'username': username.trim(),
          'email': email.trim(),
          if (phone.trim().isNotEmpty) 'phone': phone.trim(),
          'password': password,
        },
      );
      return User.fromJson(response.data!);
    });
  }

  /// `PATCH /staff/{id}/`. The username cannot be changed. [password] is
  /// only sent when a new one was entered.
  Future<User> update(
    int id, {
    required String name,
    required String email,
    required String phone,
    String? password,
  }) {
    return ApiClient.guard(() async {
      final response = await ApiClient.dio.patch<Map<String, dynamic>>(
        ApiEndpoints.staffDetail(id),
        data: {
          'name': name.trim(),
          'email': email.trim(),
          'phone': phone.trim(),
          if (password != null && password.isNotEmpty) 'password': password,
        },
      );
      return User.fromJson(response.data!);
    });
  }

  /// `PATCH /staff/{id}/status/`. Deactivating also signs the person out
  /// on every device (the backend revokes their tokens).
  Future<User> setActive(int id, {required bool isActive}) {
    return ApiClient.guard(() async {
      final response = await ApiClient.dio.patch<Map<String, dynamic>>(
        ApiEndpoints.staffStatus(id),
        data: {'is_active': isActive},
      );
      return User.fromJson(response.data!);
    });
  }
}
