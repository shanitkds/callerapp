/// Where a customer came from (backend `leads.Pipeline`). Admin creates,
/// renames and deletes them; everyone picks from them.
class Pipeline {
  const Pipeline({required this.id, required this.name, this.isDefault = false, this.leadCount = 0});

  factory Pipeline.fromJson(Map<String, dynamic> json) => Pipeline(
        id: json['id'] as int,
        name: (json['name'] as String?) ?? '',
        isDefault: (json['is_default'] as bool?) ?? false,
        leadCount: (json['lead_count'] as num?)?.toInt() ?? 0,
      );

  final int id;
  final String name;

  /// The pipeline new customers get when none is chosen (Direct Call). It can
  /// be renamed but never deleted.
  final bool isDefault;

  /// How many customers use it. A pipeline with customers cannot be deleted.
  final int leadCount;

  bool get canDelete => !isDefault && leadCount == 0;
}
