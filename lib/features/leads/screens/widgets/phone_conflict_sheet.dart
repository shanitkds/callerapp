import 'package:flutter/material.dart';

import '../../../../core/api/api_exception.dart';
import '../../../../core/theme/app_theme.dart';
import '../../models/lead.dart';

/// What the user chose when a number already belongs to a customer.
sealed class PhoneConflictChoice {
  const PhoneConflictChoice();
}

/// Use this existing customer instead of creating one.
class UseExistingLead extends PhoneConflictChoice {
  const UseExistingLead(this.lead);
  final Lead lead;
}

/// Create another person on the same (shared family) number.
class AddAnotherPerson extends PhoneConflictChoice {
  const AddAnotherPerson();
}

/// The customers listed in a PHONE_ALREADY_EXISTS error.
List<Lead> conflictMatches(ApiException error) {
  final matches = error.details['matches'];
  if (matches is! List) return const [];
  return [for (final row in matches) if (row is Map<String, dynamic>) Lead.fromJson(row)];
}

/// Asks what to do when a number already has a customer. A family may share
/// one phone, so adding another person is allowed, but never by accident.
/// Returns `null` if the sheet is dismissed.
Future<PhoneConflictChoice?> showPhoneConflictSheet(
  BuildContext context, {
  required List<Lead> matches,
  String useExistingLabel = 'Open',
}) {
  return showModalBottomSheet<PhoneConflictChoice>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) {
      final theme = Theme.of(context);
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(AppSpacing.md, 0, AppSpacing.md, AppSpacing.md),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('This number is already saved', style: theme.textTheme.titleLarge),
              const SizedBox(height: AppSpacing.sm),
              Text(
                matches.length == 1
                    ? 'It belongs to the customer below. Is this the same person?'
                    : 'It belongs to these customers. Is it one of them?',
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: AppSpacing.md),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final lead in matches)
                      Card(
                        child: ListTile(
                          leading: const CircleAvatar(child: Icon(Icons.person)),
                          title: Text(lead.name),
                          subtitle: lead.locationAndPipeline.isEmpty ? null : Text(lead.locationAndPipeline),
                          trailing: TextButton(
                            onPressed: () => Navigator.of(context).pop(UseExistingLead(lead)),
                            child: Text(useExistingLabel),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              OutlinedButton.icon(
                onPressed: () => Navigator.of(context).pop(const AddAnotherPerson()),
                icon: const Icon(Icons.person_add_alt),
                label: const Text('No, add another person on this number'),
              ),
            ],
          ),
        ),
      );
    },
  );
}
