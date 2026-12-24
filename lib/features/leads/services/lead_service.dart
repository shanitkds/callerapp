import '../../../core/api/api_client.dart';
import '../../../core/api/api_endpoints.dart';
import '../../../core/api/paginated.dart';
import '../../calls/models/call_record.dart';
import '../models/caller_lookup.dart';
import '../models/lead.dart';

/// Customers. Admin and Staff can both see every customer (business rule),
/// so caller ID works for any number.
class LeadService {
  /// `GET /leads/?search=&pipeline=`. [search] matches name and location,
  /// and phone digits once at least 3 digits are typed.
  Future<Paginated<Lead>> list({int page = 1, String search = '', int? pipeline}) {
    return ApiClient.guard(() async {
      final response = await ApiClient.dio.get<Map<String, dynamic>>(
        ApiEndpoints.leads,
        queryParameters: {
          'page': page,
          if (search.trim().isNotEmpty) 'search': search.trim(),
          'pipeline': ?pipeline,
        },
      );
      return Paginated.fromJson(response.data!, Lead.fromJson);
    });
  }

  /// `GET /leads/{id}/`: includes the call summary.
  Future<Lead> get(int id) {
    return ApiClient.guard(() async {
      final response = await ApiClient.dio.get<Map<String, dynamic>>(ApiEndpoints.leadDetail(id));
      return Lead.fromJson(response.data!);
    });
  }

  /// `GET /leads/{id}/calls/`: the customer's calls with every staff member.
  Future<Paginated<CallRecord>> calls(int id, {int page = 1}) {
    return ApiClient.guard(() async {
      final response = await ApiClient.dio.get<Map<String, dynamic>>(
        ApiEndpoints.leadCalls(id),
        queryParameters: {'page': page},
      );
      return Paginated.fromJson(response.data!, CallRecord.fromJson);
    });
  }

  /// `GET /caller/lookup/?phone=`: customers on a number.
  Future<CallerLookup> lookup(String phone) {
    return ApiClient.guard(() async {
      final response = await ApiClient.dio.get<Map<String, dynamic>>(
        ApiEndpoints.callerLookup,
        queryParameters: {'phone': phone},
      );
      return CallerLookup.fromJson(response.data!);
    });
  }

  /// `POST /leads/`. A number that already has a customer fails with
  /// PHONE_ALREADY_EXISTS (matches in `details`) unless
  /// [confirmSharedPhone] says this is another person on that number.
  /// [pipeline] is a pipeline id; `null` gives the default pipeline.
  Future<Lead> create({
    required String name,
    required String phone,
    required String address,
    required String location,
    int? pipeline,
    List<LeadOtherDetail> otherDetails = const [],
    bool confirmSharedPhone = false,
  }) {
    return ApiClient.guard(() async {
      final response = await ApiClient.dio.post<Map<String, dynamic>>(
        ApiEndpoints.leads,
        data: {
          'name': name.trim(),
          'phone': phone.trim(),
          'address': address.trim(),
          'location': location.trim(),
          'pipeline': ?pipeline, // left out = the default pipeline
          if (otherDetails.isNotEmpty) 'other_details': [for (final d in otherDetails) d.toJson()],
          if (confirmSharedPhone) 'confirm_shared_phone': true,
        },
      );
      return Lead.fromJson(response.data!);
    });
  }

  /// `PATCH /leads/{id}/` with only the changed fields. [updatedAt] must be
  /// the value last read; a newer change by someone else fails with
  /// LEAD_MODIFIED.
  Future<Lead> update(int id, {required Map<String, dynamic> changes, required String updatedAt}) {
    return ApiClient.guard(() async {
      final response = await ApiClient.dio.patch<Map<String, dynamic>>(
        ApiEndpoints.leadDetail(id),
        data: {...changes, 'updated_at': updatedAt},
      );
      return Lead.fromJson(response.data!);
    });
  }
}
