import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/permissions/record_rules.dart';
import '../../../core/permissions/role.dart';
import '../../../core/routing/app_routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/validators.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_text_field.dart';
import '../../../shared/widgets/message_banner.dart';
import '../../../shared/widgets/state_views.dart';
import '../../auth/providers/auth_provider.dart';
import '../../pipelines/screens/widgets/pipeline_dropdown.dart';
import '../models/lead.dart';
import '../providers/lead_provider.dart';
import 'widgets/other_details_editor.dart';
import 'widgets/phone_conflict_sheet.dart';

/// Create a customer, or edit one when [leadId] is set.
///
/// * A number that already has a customer asks whether it is the same
///   person (open them) or another person on a shared number.
/// * Edits send only the changed fields plus the `updated_at` last read; if
///   someone else saved in between, the latest version is loaded instead.
/// * Fields this user may not change are disabled (RecordRules).
class LeadFormScreen extends StatefulWidget {
  const LeadFormScreen({super.key, this.leadId, this.initial});

  final int? leadId;
  final Lead? initial;

  bool get isEdit => leadId != null;

  @override
  State<LeadFormScreen> createState() => _LeadFormScreenState();
}

class _LeadFormScreenState extends State<LeadFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _location = TextEditingController();
  final _address = TextEditingController();
  final _otherDetails = OtherDetailsController();
  /// Pipeline id; `null` = the default pipeline.
  int? _pipeline;

  Lead? _original;
  ApiException? _loadError;
  bool _isSaving = false;
  String? _formError;
  String? _notice;
  Map<String, String> _fieldErrors = const {};

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    if (!widget.isEdit) return;
    if (initial != null && initial.id == widget.leadId && initial.updatedAtRaw != null) {
      _fill(initial);
    } else {
      _load();
    }
  }

  @override
  void dispose() {
    for (final c in [_name, _phone, _location, _address]) {
      c.dispose();
    }
    _otherDetails.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loadError = null);
    try {
      final lead = await context.read<LeadProvider>().fetch(widget.leadId!);
      if (mounted) setState(() => _fill(lead));
    } on ApiException catch (e) {
      if (mounted) setState(() => _loadError = e);
    }
  }

  void _fill(Lead lead) {
    _original = lead;
    _name.text = lead.name;
    _phone.text = lead.displayPhone;
    _location.text = lead.location;
    _address.text = lead.address;
    _pipeline = lead.pipeline;
    _otherDetails.setDetails(lead.otherDetails);
  }

  bool _canEdit(String field) {
    final original = _original;
    if (original == null) return true; // creating: every field is open
    final role = context.read<AuthProvider>().role ?? Role.staff;
    return RecordRules.canEditLeadField(role, field, pipelineIsDefault: original.pipelineIsDefault);
  }

  void _clearFieldError(String field) {
    if (_fieldErrors.containsKey(field)) setState(() => _fieldErrors = {..._fieldErrors}..remove(field));
  }

  Future<void> _save({bool confirmSharedPhone = false}) async {
    setState(() {
      _formError = null;
      _notice = null;
      _fieldErrors = const {};
    });
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();

    setState(() => _isSaving = true);
    try {
      if (widget.isEdit) {
        await _saveEdit();
      } else {
        await _saveNew(confirmSharedPhone);
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _saveNew(bool confirmSharedPhone) async {
    final provider = context.read<LeadProvider>();
    try {
      final lead = await provider.create(
        name: _name.text,
        phone: _phone.text,
        address: _address.text,
        location: _location.text,
        pipeline: _pipeline,
        otherDetails: _otherDetails.toDetails(),
        confirmSharedPhone: confirmSharedPhone,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Customer added.')));
      context.pushReplacement(AppRoutes.leadDetail(lead.id));
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == ApiErrorCode.phoneAlreadyExists) {
        await _resolvePhoneConflict(e);
      } else {
        _showError(e);
      }
    }
  }

  Future<void> _resolvePhoneConflict(ApiException e) async {
    // Not saving while the user decides.
    setState(() => _isSaving = false);
    final choice = await showPhoneConflictSheet(context, matches: conflictMatches(e));
    if (!mounted) return;
    switch (choice) {
      case UseExistingLead(:final lead):
        context.pushReplacement(AppRoutes.leadDetail(lead.id));
      case AddAnotherPerson():
        await _save(confirmSharedPhone: true);
      case null:
        break;
    }
  }

  Future<void> _saveEdit() async {
    final original = _original!;
    final changes = <String, dynamic>{
      if (_name.text.trim() != original.name) 'name': _name.text.trim(),
      if (_canEdit('phone') && _phone.text.trim() != original.displayPhone) 'phone': _phone.text.trim(),
      if (_location.text.trim() != original.location) 'location': _location.text.trim(),
      if (_address.text.trim() != original.address) 'address': _address.text.trim(),
      if (_canEdit('pipeline') && _pipeline != null && _pipeline != original.pipeline) 'pipeline': _pipeline,
      if (_canEdit('other_details') && _otherDetails.hasChangesFrom(original.otherDetails))
        'other_details': [for (final d in _otherDetails.toDetails()) d.toJson()],
    };
    if (changes.isEmpty) {
      context.pop(original);
      return;
    }

    final provider = context.read<LeadProvider>();
    try {
      final updated = await provider.update(original, changes);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Changes saved.')));
      context.pop(updated);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == ApiErrorCode.leadModified) {
        // Someone else saved first: show their version rather than overwrite it.
        try {
          final latest = await provider.fetch(original.id);
          if (!mounted) return;
          setState(() {
            _fill(latest);
            _notice = 'Someone else changed this customer while you were editing. '
                'Their latest details are shown; make your changes again.';
          });
        } on ApiException catch (reloadError) {
          _showError(reloadError);
        }
      } else {
        _showError(e);
      }
    }
  }

  void _showError(ApiException e) {
    setState(() {
      _fieldErrors = e.fieldErrors;
      if (e.code == ApiErrorCode.permissionDenied && e.details['fields'] is List) {
        _formError = "You can't change: ${(e.details['fields'] as List).join(', ')}.";
      } else if (e.isValidationError) {
        _formError = e.fieldError('non_field_errors') ?? 'Please correct the highlighted fields.';
      } else {
        _formError = e.message;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.isEdit ? 'Edit customer' : 'Add customer';
    if (widget.isEdit && _original == null) {
      return Scaffold(
        appBar: AppBar(title: Text(title)),
        body: _loadError != null ? ErrorView(message: _loadError!.message, onRetry: _load) : const LoadingView(),
      );
    }

    final canEditPhone = _canEdit('phone');
    final canEditPipeline = _canEdit('pipeline');

    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: AppSpacing.screen,
            children: [
              if (_notice != null) ...[
                MessageBanner(message: _notice!, type: MessageBannerType.info),
                const SizedBox(height: AppSpacing.md),
              ],
              if (_formError != null) ...[
                MessageBanner(message: _formError!),
                const SizedBox(height: AppSpacing.md),
              ],
              AppTextField(
                label: 'Customer name',
                controller: _name,
                prefixIcon: Icons.person_outline,
                textInputAction: TextInputAction.next,
                validator: Validators.required('Customer name'),
                serverError: _fieldErrors['name'],
                onChanged: (_) => _clearFieldError('name'),
              ),
              const SizedBox(height: AppSpacing.md),
              AppTextField(
                label: 'Phone number',
                controller: _phone,
                prefixIcon: Icons.phone_outlined,
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.next,
                enabled: canEditPhone,
                hint: '+91 98765 43210',
                validator: canEditPhone ? Validators.required('Phone number') : null,
                serverError: _fieldErrors['phone'],
                onChanged: (_) => _clearFieldError('phone'),
              ),
              if (!canEditPhone) const _Hint('Only an admin can change the phone number.'),
              const SizedBox(height: AppSpacing.md),
              AppTextField(
                label: 'Location',
                controller: _location,
                prefixIcon: Icons.place_outlined,
                textInputAction: TextInputAction.next,
                hint: 'e.g. Malappuram',
                serverError: _fieldErrors['location'],
                onChanged: (_) => _clearFieldError('location'),
              ),
              const SizedBox(height: AppSpacing.md),
              AppTextField(
                label: 'Address',
                controller: _address,
                prefixIcon: Icons.home_outlined,
                maxLines: 3,
                serverError: _fieldErrors['address'],
                onChanged: (_) => _clearFieldError('address'),
              ),
              const SizedBox(height: AppSpacing.md),
              PipelineDropdown(
                value: _pipeline,
                currentLabel: _original?.pipelineLabel ?? '',
                errorText: _fieldErrors['pipeline'],
                onChanged: canEditPipeline ? (value) => setState(() => _pipeline = value) : null,
              ),
              if (!canEditPipeline) const _Hint('Only an admin can change a pipeline once it is set.'),
              OtherDetailsEditor(
                controller: _otherDetails,
                errorText: _fieldErrors['other_details'],
                onChanged: () => _clearFieldError('other_details'),
              ),
              const SizedBox(height: AppSpacing.lg),
              AppButton(
                label: widget.isEdit ? 'Save changes' : 'Add customer',
                isLoading: _isSaving,
                onPressed: _save,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xs, left: AppSpacing.sm),
      child: Text(text, style: Theme.of(context).textTheme.bodySmall),
    );
  }
}
