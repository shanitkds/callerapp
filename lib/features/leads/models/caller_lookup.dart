import 'lead.dart';

enum LookupStatus { newUser, existingUser, multipleMatches }

/// Result of `GET /caller/lookup/?phone=` (also embedded in `/calls/start/`).
///
/// A family may share one number, so a number can match several customers.
class CallerLookup {
  const CallerLookup({required this.status, required this.phone, required this.matches});

  factory CallerLookup.fromJson(Map<String, dynamic> json) {
    final status = switch (json['status']) {
      'EXISTING_USER' => LookupStatus.existingUser,
      'MULTIPLE_MATCHES' => LookupStatus.multipleMatches,
      _ => LookupStatus.newUser,
    };
    final customer = json['customer'];
    final results = json['results'];
    return CallerLookup(
      status: status,
      phone: json['phone'] as String?,
      matches: [
        if (customer is Map<String, dynamic>) Lead.fromJson(customer),
        if (results is List)
          for (final row in results) Lead.fromJson(row as Map<String, dynamic>),
      ],
    );
  }

  final LookupStatus status;

  /// The normalized number, or `null` for a hidden number.
  final String? phone;

  /// Matching customers, most recently updated first. Empty for a new user.
  final List<Lead> matches;
}
