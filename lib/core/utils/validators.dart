import 'package:flutter/widgets.dart';

/// Form validators shared by every screen. The backend validates again and
/// its messages are shown under the field when it disagrees.
class Validators {
  Validators._();

  static final _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  static FormFieldValidator<String> required(String label) {
    return (value) => value == null || value.trim().isEmpty ? '$label is required.' : null;
  }

  static String? email(String? value) {
    if (value == null || value.trim().isEmpty) return 'Email is required.';
    return _email.hasMatch(value.trim()) ? null : 'Enter a valid email address.';
  }

  /// [optional] allows an empty value (e.g. "leave blank to keep the
  /// current password"). The backend also applies Django's password rules.
  static FormFieldValidator<String> password({bool optional = false}) {
    return (value) {
      if (value == null || value.isEmpty) return optional ? null : 'Password is required.';
      return value.length < 8 ? 'Use at least 8 characters.' : null;
    };
  }
}
