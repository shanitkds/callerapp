import '../../../core/utils/date_format.dart';

/// Filters for `GET /calls/`. `null` means "any".
class CallFilters {
  const CallFilters({
    this.status,
    this.outcome,
    this.result,
    this.followUp,
    this.dateFrom,
    this.dateTo,
    this.phone,
    this.perNumber = false,
  });

  /// e.g. `FORM_PENDING` for forms still to fill in.
  final String? status;
  final String? outcome;
  final String? result;

  /// `pending`, `overdue`, `today` or `upcoming`.
  final String? followUp;
  final DateTime? dateFrom;
  final DateTime? dateTo;

  /// Only calls from this number.
  final String? phone;

  /// One row per phone number (its newest call, with
  /// [CallRecord.numberCallCount]). Display only: each call is still stored
  /// as its own record.
  final bool perNumber;

  /// Number of filters set from the filter sheet (not the tabs).
  int get extraCount => [outcome, result, dateFrom, dateTo].where((v) => v != null).length;

  Map<String, dynamic> toQuery() => {
    'status': ?status,
    'outcome': ?outcome,
    'result': ?result,
    'follow_up': ?followUp,
    if (dateFrom != null) 'date_from': AppDates.apiDate(dateFrom!),
    if (dateTo != null) 'date_to': AppDates.apiDate(dateTo!),
    'phone': ?phone,
    if (perNumber) 'per_number': 'true',
  };

  /// Keeps the tab ([status], [followUp]) and replaces the sheet filters.
  CallFilters withExtras({String? outcome, String? result, DateTime? dateFrom, DateTime? dateTo}) => CallFilters(
    status: status,
    followUp: followUp,
    outcome: outcome,
    result: result,
    dateFrom: dateFrom,
    dateTo: dateTo,
    phone: phone,
    perNumber: perNumber,
  );

  /// Keeps the sheet filters and replaces the tab.
  CallFilters withTab({String? status, String? followUp, bool perNumber = false}) => CallFilters(
    status: status,
    followUp: followUp,
    outcome: outcome,
    result: result,
    dateFrom: dateFrom,
    dateTo: dateTo,
    phone: phone,
    perNumber: perNumber,
  );
}
