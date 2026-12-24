import 'package:flutter/foundation.dart';

import '../../../core/api/paginated.dart';
import '../../../core/utils/paged_list_mixin.dart';
import '../../calls/models/call_record.dart';
import '../models/caller_lookup.dart';
import '../models/lead.dart';
import '../services/lead_service.dart';

/// The customer list (search and pipeline filter) and customer actions.
/// Failures are thrown as `ApiException` so screens can handle conflicts.
class LeadProvider extends ChangeNotifier with PagedListMixin<Lead> {
  LeadProvider(this._service);

  final LeadService _service;

  String _search = '';
  int? _pipeline;

  String get search => _search;

  /// The pipeline id the list is filtered by; `null` = all.
  int? get pipeline => _pipeline;

  @override
  Future<Paginated<Lead>> fetchPage(int page) =>
      _service.list(page: page, search: _search, pipeline: _pipeline);

  Future<void> setSearch(String value) async {
    if (value.trim() == _search) return;
    _search = value.trim();
    await refresh();
  }

  Future<void> setPipeline(int? value) async {
    if (value == _pipeline) return;
    _pipeline = value;
    await refresh();
  }

  Future<Lead> fetch(int id) => _service.get(id);

  Future<Paginated<CallRecord>> fetchCalls(int id, {int page = 1}) => _service.calls(id, page: page);

  Future<CallerLookup> lookup(String phone) => _service.lookup(phone);

  Future<Lead> create({
    required String name,
    required String phone,
    required String address,
    required String location,
    int? pipeline,
    List<LeadOtherDetail> otherDetails = const [],
    bool confirmSharedPhone = false,
  }) async {
    final lead = await _service.create(
      name: name,
      phone: phone,
      address: address,
      location: location,
      pipeline: pipeline,
      otherDetails: otherDetails,
      confirmSharedPhone: confirmSharedPhone,
    );
    insertFirst(lead);
    return lead;
  }

  Future<Lead> update(Lead lead, Map<String, dynamic> changes) async {
    final updated = await _service.update(lead.id, changes: changes, updatedAt: lead.updatedAtRaw!);
    replaceWhere((item) => item.id == lead.id, updated);
    return updated;
  }
}
