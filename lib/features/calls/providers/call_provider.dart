import 'package:flutter/foundation.dart';

import '../../../core/api/paginated.dart';
import '../../../core/utils/paged_list_mixin.dart';
import '../models/call_completion.dart';
import '../models/call_filters.dart';
import '../models/call_record.dart';
import '../services/call_service.dart';

/// The call history list with its filters, and the post-call form.
class CallProvider extends ChangeNotifier with PagedListMixin<CallRecord> {
  CallProvider(this._service);

  final CallService _service;

  /// Opens on the "All" tab: each phone number once.
  CallFilters _filters = const CallFilters(perNumber: true);

  CallFilters get filters => _filters;

  @override
  Future<Paginated<CallRecord>> fetchPage(int page) => _service.list(page: page, filters: _filters);

  Future<void> setFilters(CallFilters filters) async {
    _filters = filters;
    await refresh();
  }

  Future<CallRecord> fetch(String uniqueCallId) => _service.get(uniqueCallId);

  /// Every call from [phone], newest first (Staff: their own calls).
  Future<Paginated<CallRecord>> fetchByNumber(String phone) => _service.list(filters: CallFilters(phone: phone));

  /// Saves the post-call form and updates the call in the list.
  Future<CallRecord> complete(String uniqueCallId, CallCompletion form) async {
    final call = await _service.complete(uniqueCallId, form);
    if (_filters.status != null || _filters.followUp != null) {
      // The call may have left (or joined) the filtered list.
      await refresh();
    } else {
      final listed = items.where((item) => item.uniqueCallId == uniqueCallId).firstOrNull;
      replaceWhere((item) => item.uniqueCallId == uniqueCallId, call.withNumberCallCount(listed?.numberCallCount));
    }
    return call;
  }
}
