import 'package:intl/intl.dart';

/// Date and time formatting used across the app.
class AppDates {
  AppDates._();

  static final _apiDate = DateFormat('yyyy-MM-dd');
  static final _time = DateFormat.jm();
  static final _dayMonth = DateFormat('d MMM');
  static final _dayMonthYear = DateFormat('d MMM yyyy');

  /// `2026-12-22`: the format the API expects for date filters.
  static String apiDate(DateTime date) => _apiDate.format(date);

  /// Parses an API date (`2026-12-22`) as a local calendar date.
  static DateTime? parseApiDate(Object? value) =>
      value is String && value.isNotEmpty ? DateTime.tryParse(value) : null;

  /// Parses an API timestamp and converts it to local time.
  static DateTime? parseTimestamp(Object? value) =>
      value is String && value.isNotEmpty ? DateTime.tryParse(value)?.toLocal() : null;

  /// Midnight today in local time.
  static DateTime today() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  /// "Today, 10:42 AM", "Yesterday, 6:05 PM", "12 Dec, 9:00 AM" or
  /// "12 Dec 2025, 9:00 AM" for another year.
  static String relativeDateTime(DateTime value) {
    final local = value.toLocal();
    final day = DateTime(local.year, local.month, local.day);
    final difference = today().difference(day).inDays;
    final time = _time.format(local);
    if (difference == 0) return 'Today, $time';
    if (difference == 1) return 'Yesterday, $time';
    final date = local.year == DateTime.now().year ? _dayMonth.format(local) : _dayMonthYear.format(local);
    return '$date, $time';
  }

  /// "12 Dec 2026".
  static String date(DateTime value) => _dayMonthYear.format(value.toLocal());

  /// "3m 12s", "45s", "1h 2m".
  static String duration(int? seconds) {
    if (seconds == null || seconds <= 0) return '0s';
    final h = seconds ~/ 3600;
    final m = (seconds % 3600) ~/ 60;
    final s = seconds % 60;
    if (h > 0) return '${h}h ${m}m';
    if (m > 0) return '${m}m ${s}s';
    return '${s}s';
  }
}
