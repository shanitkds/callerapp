import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// A backend choice value and its display label.
///
/// The values must match the Django `TextChoices` exactly
/// (backend/calls/models.py). Pipelines are not fixed choices: Admin manages
/// them, and the app loads them from `/pipelines/` (PipelineProvider).
class Choice {
  const Choice(this.value, this.label);

  final String value;
  final String label;
}

class AppChoices {
  AppChoices._();

  static const callTypes = [
    Choice('INCOMING', 'Incoming'),
    Choice('OUTGOING', 'Outgoing'),
  ];

  /// Workflow state of a call record.
  static const callStatuses = [
    Choice('RINGING', 'Ringing'),
    Choice('ANSWERED', 'Answered'),
    Choice('MISSED', 'Missed'),
    Choice('REJECTED', 'Rejected'),
    Choice('DISCONNECTED', 'Disconnected'),
    Choice('FORM_PENDING', 'Form pending'),
    Choice('COMPLETED', 'Completed'),
  ];

  /// Whether the call was answered. Never changes once the call ends.
  static const callOutcomes = [
    Choice('ANSWERED', 'Answered'),
    Choice('MISSED', 'Missed'),
    Choice('REJECTED', 'Rejected'),
  ];

  /// The business result staff pick in the post-call form.
  static const callResults = [
    Choice('INTERESTED', 'Interested'),
    Choice('NOT_INTERESTED', 'Not interested'),
    Choice('FOLLOW_UP_REQUIRED', 'Follow-up required'),
    Choice('NO_RESPONSE', 'No response'),
    Choice('COMPLETED', 'Completed'),
  ];

  static const followUpFilters = [
    Choice('pending', 'Pending'),
    Choice('overdue', 'Overdue'),
    Choice('today', 'Today'),
    Choice('upcoming', 'Upcoming'),
  ];

  /// Label for [value] in [choices]; falls back to the raw value.
  static String labelOf(List<Choice> choices, String? value) {
    if (value == null || value.isEmpty) return '—';
    for (final choice in choices) {
      if (choice.value == value) return choice.label;
    }
    return value;
  }

  static Color colorForStatus(String? status) {
    switch (status) {
      case 'COMPLETED':
        return AppColors.success;
      case 'FORM_PENDING':
        return AppColors.warning;
      case 'MISSED':
      case 'REJECTED':
        return AppColors.danger;
      case 'RINGING':
      case 'ANSWERED':
        return AppColors.info;
      default:
        return AppColors.neutral;
    }
  }

  static Color colorForOutcome(String? outcome) {
    switch (outcome) {
      case 'ANSWERED':
        return AppColors.success;
      case 'MISSED':
      case 'REJECTED':
        return AppColors.danger;
      default:
        return AppColors.neutral;
    }
  }
}
