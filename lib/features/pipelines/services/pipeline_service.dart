import '../../../core/api/api_client.dart';
import '../../../core/api/api_endpoints.dart';
import '../models/pipeline.dart';

/// Pipelines. Everyone can read them; only Admin may create, rename or
/// delete (the backend refuses Staff).
class PipelineService {
  /// `GET /pipelines/`: every pipeline, default first (not paged).
  Future<List<Pipeline>> list() {
    return ApiClient.guard(() async {
      final response = await ApiClient.dio.get<Map<String, dynamic>>(ApiEndpoints.pipelines);
      final results = (response.data!['results'] as List?) ?? const [];
      return [for (final item in results) Pipeline.fromJson(Map<String, dynamic>.from(item as Map))];
    });
  }

  /// `POST /pipelines/`. A name already used (ignoring case) fails with a
  /// VALIDATION_ERROR on `name`.
  Future<Pipeline> create(String name) {
    return ApiClient.guard(() async {
      final response = await ApiClient.dio.post<Map<String, dynamic>>(
        ApiEndpoints.pipelines,
        data: {'name': name.trim()},
      );
      return Pipeline.fromJson(response.data!);
    });
  }

  /// `PATCH /pipelines/{id}/`: rename.
  Future<Pipeline> rename(int id, String name) {
    return ApiClient.guard(() async {
      final response = await ApiClient.dio.patch<Map<String, dynamic>>(
        ApiEndpoints.pipelineDetail(id),
        data: {'name': name.trim()},
      );
      return Pipeline.fromJson(response.data!);
    });
  }

  /// `DELETE /pipelines/{id}/`. Fails with PIPELINE_IN_USE while customers
  /// use it, and with DEFAULT_PIPELINE for the default one.
  Future<void> delete(int id) {
    return ApiClient.guard(() async {
      await ApiClient.dio.delete<void>(ApiEndpoints.pipelineDetail(id));
    });
  }
}
