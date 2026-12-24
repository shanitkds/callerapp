import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/app_text_field.dart';
import '../../../../shared/widgets/section_header.dart';
import '../../models/lead.dart';

class _OtherDetailRow {
  _OtherDetailRow({required this.rowId, this.detailId, String keyText = '', String valueText = ''})
      : keyController = TextEditingController(text: keyText),
        valueController = TextEditingController(text: valueText);

  final int rowId;
  final int? detailId;
  final TextEditingController keyController;
  final TextEditingController valueController;

  void dispose() {
    keyController.dispose();
    valueController.dispose();
  }
}

/// Manages editable key-value rows for a customer's "Other details".
class OtherDetailsController extends ChangeNotifier {
  final List<_OtherDetailRow> _rows = [];
  int _nextRowId = 0;

  bool get isEmpty => _rows.isEmpty;
  int get length => _rows.length;

  /// Replaces all rows with [details] (used on initial load, cancel, or reload).
  void setDetails(List<LeadOtherDetail> details) {
    final old = List<_OtherDetailRow>.of(_rows);
    _rows
      ..clear()
      ..addAll([
        for (final d in details)
          _OtherDetailRow(rowId: _nextRowId++, detailId: d.id, keyText: d.key, valueText: d.value),
      ]);
    notifyListeners();
    _disposeAfterFrame(old);
  }

  /// Adds an empty key-value row.
  void addRow() {
    _rows.add(_OtherDetailRow(rowId: _nextRowId++));
    notifyListeners();
  }

  /// Removes the row at [index].
  void removeAt(int index) {
    if (index < 0 || index >= _rows.length) return;
    final removed = _rows.removeAt(index);
    notifyListeners();
    _disposeAfterFrame([removed]);
  }

  void clear() => setDetails(const []);

  /// Normalized list of entries suitable for sending to the API.
  List<LeadOtherDetail> toDetails() => [
        for (final row in _rows)
          LeadOtherDetail(
            id: row.detailId,
            key: row.keyController.text.trim().replaceAll(RegExp(r'\s+'), ' '),
            value: row.valueController.text.trim(),
          ),
      ];

  /// True when the current entries differ from [original].
  bool hasChangesFrom(List<LeadOtherDetail> original) => !LeadOtherDetail.sameEntries(toDetails(), original);

  bool _isDuplicateKey(int rowId, String raw) {
    final normalized = raw.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();
    if (normalized.isEmpty) return false;
    var count = 0;
    for (final row in _rows) {
      final candidate = row.keyController.text.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();
      if (candidate == normalized) {
        count += 1;
        if (count > 1) return true;
      }
    }
    return false;
  }

  void _disposeAfterFrame(List<_OtherDetailRow> rows) {
    if (rows.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final row in rows) {
        row.dispose();
      }
    });
  }

  @override
  void dispose() {
    for (final row in _rows) {
      row.dispose();
    }
    _rows.clear();
    super.dispose();
  }
}

/// Reusable key-value editor section for customer and post-call forms.
class OtherDetailsEditor extends StatelessWidget {
  const OtherDetailsEditor({
    super.key,
    required this.controller,
    this.errorText,
    this.onChanged,
  });

  final OtherDetailsController controller;
  final String? errorText;
  final VoidCallback? onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final rows = controller._rows;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionHeader(
              title: 'Other details',
              action: TextButton.icon(
                onPressed: () {
                  controller.addRow();
                  onChanged?.call();
                },
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Add detail'),
              ),
            ),
            if (rows.isEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                child: Text(
                  'Optional. Add extra details such as Testimonial, Father Name, etc.',
                  style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
              ),
            for (var i = 0; i < rows.length; i++) ...[
              _DetailRowTile(
                key: ValueKey('other-detail-${rows[i].rowId}'),
                row: rows[i],
                index: i,
                controller: controller,
                onChanged: onChanged,
              ),
              if (i < rows.length - 1) const SizedBox(height: AppSpacing.sm),
            ],
            if (errorText != null && errorText!.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.xs, left: AppSpacing.sm),
                child: Text(
                  errorText!,
                  style: theme.textTheme.bodySmall?.copyWith(color: AppColors.danger),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _DetailRowTile extends StatelessWidget {
  const _DetailRowTile({
    super.key,
    required this.row,
    required this.index,
    required this.controller,
    this.onChanged,
  });

  final _OtherDetailRow row;
  final int index;
  final OtherDetailsController controller;
  final VoidCallback? onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 2,
          child: AppTextField(
            label: 'Title',
            controller: row.keyController,
            hint: 'e.g. Testimonial',
            textInputAction: TextInputAction.next,
            onChanged: (_) => onChanged?.call(),
            validator: (value) {
              final text = value?.trim() ?? '';
              if (text.isEmpty) return 'Enter a title.';
              if (controller._isDuplicateKey(row.rowId, text)) return 'Duplicate title.';
              return null;
            },
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          flex: 3,
          child: AppTextField(
            label: 'Details',
            controller: row.valueController,
            hint: 'Enter details',
            textInputAction: TextInputAction.next,
            onChanged: (_) => onChanged?.call(),
            validator: (value) {
              if ((value?.trim() ?? '').isEmpty) return 'Enter details.';
              return null;
            },
          ),
        ),
        IconButton(
          tooltip: 'Remove detail',
          padding: const EdgeInsets.only(top: 12),
          icon: const Icon(Icons.delete_outline, color: AppColors.danger),
          onPressed: () {
            controller.removeAt(index);
            onChanged?.call();
          },
        ),
      ],
    );
  }
}

