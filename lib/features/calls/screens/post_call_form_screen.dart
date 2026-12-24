import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../app_services.dart';
import '../../../core/api/api_exception.dart';
import '../../../core/permissions/record_rules.dart';
import '../../../core/permissions/role.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/date_format.dart';
import '../../../core/utils/validators.dart';
import '../../../shared/constants/app_choices.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_text_field.dart';
import '../../../shared/widgets/message_banner.dart';
import '../../../shared/widgets/section_header.dart';
import '../../../shared/widgets/state_views.dart';
import '../../auth/providers/auth_provider.dart';
import '../../dashboard/providers/dashboard_provider.dart';
import '../../leads/models/caller_lookup.dart';
import '../../leads/models/lead.dart';
import '../../leads/providers/lead_provider.dart';
import '../../leads/screens/widgets/other_details_editor.dart';
import '../../leads/screens/widgets/phone_conflict_sheet.dart';
import '../../pipelines/screens/widgets/pipeline_dropdown.dart';
import '../models/call_completion.dart';
import '../models/call_record.dart';
import '../providers/call_provider.dart';
import 'widgets/earlier_calls.dart';

/// The post-call form, opened from either call notification.
///
/// * A new caller: enter their details, which are saved as a new customer.
/// * A saved customer: their details are shown read-only with an Edit button
///   to correct or fill in fields (with the usual Staff rules); changes are
///   saved with the call.
/// * Then the result, notes and an optional follow-up for this call.
///
/// It can be filled in while the call is still going; it is saved once the
/// call has ended. Saving completes this call's own record; earlier calls are
/// never changed.
class PostCallFormScreen extends StatefulWidget {
  const PostCallFormScreen({super.key, required this.uniqueCallId, this.initial});

  final String uniqueCallId;
  final CallRecord? initial;

  @override
  State<PostCallFormScreen> createState() => _PostCallFormScreenState();
}

class _PostCallFormScreenState extends State<PostCallFormScreen> {
  static const _newCustomer = -1;

  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _location = TextEditingController();
  final _address = TextEditingController();
  final _notes = TextEditingController();
  final _otherDetails = OtherDetailsController();

  /// Pipeline id for a new customer; `null` = the default pipeline.
  int? _pipeline;

  CallRecord? _call;
  ApiException? _loadError;

  // Who the caller is (only when the call has no customer yet).
  bool _lookupLoading = false;
  bool _lookupFailed = false;
  List<Lead> _matches = const [];
  int _selectedLeadId = _newCustomer;

  // A saved customer's full details, read-only until Edit is tapped.
  Lead? _customer;
  ApiException? _customerError;
  bool _editingCustomer = false;
  String? _notice;

  String? _result;
  bool _followUp = false;
  DateTime? _followUpDate;
  String? _followUpError;

  bool _isSaving = false;
  String? _formError;
  Map<String, String> _fieldErrors = const {};

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    if (initial != null && initial.uniqueCallId == widget.uniqueCallId) {
      _start(initial);
    } else {
      _loadCall();
    }
  }

  @override
  void dispose() {
    for (final c in [_name, _phone, _location, _address, _notes]) {
      c.dispose();
    }
    _otherDetails.dispose();
    super.dispose();
  }

  Future<void> _loadCall() async {
    setState(() => _loadError = null);
    try {
      final call = await context.read<CallProvider>().fetch(widget.uniqueCallId);
      if (mounted) setState(() => _start(call));
    } on ApiException catch (e) {
      if (mounted) setState(() => _loadError = e);
    }
  }

  void _start(CallRecord call) {
    _call = call;
    _phone.text = call.phoneNumber ?? '';
    if (call.lead != null) {
      _loadCustomer(call.lead!.id);
    } else if (call.phoneNumber != null) {
      _lookUpCaller(call.phoneNumber!);
    }
  }

  /// The saved customer this call is for, if any.
  int? get _existingLeadId {
    final call = _call;
    if (call == null) return null;
    return call.lead?.id ?? (_selectedLeadId == _newCustomer ? null : _selectedLeadId);
  }

  /// Loads a saved customer's details (with `updated_at`) into the fields.
  Future<void> _loadCustomer(int id) async {
    setState(() => _customerError = null);
    try {
      final lead = await context.read<LeadProvider>().fetch(id);
      if (!mounted || _existingLeadId != id) return; // another choice was made meanwhile
      setState(() {
        _customer = lead;
        _name.text = lead.name;
        _location.text = lead.location;
        _address.text = lead.address;
        _pipeline = lead.pipeline;
        _otherDetails.setDetails(lead.otherDetails);
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _customerError = e);
    }
  }

  void _selectCustomer(int value) {
    setState(() {
      _selectedLeadId = value;
      _customer = null;
      _customerError = null;
      _editingCustomer = false;
      _name.clear();
      _location.clear();
      _address.clear();
      _pipeline = null;
      _otherDetails.clear();
    });
    if (value != _newCustomer) _loadCustomer(value);
  }

  void _cancelCustomerEdit() {
    final customer = _customer;
    setState(() {
      _editingCustomer = false;
      if (customer != null) {
        _name.text = customer.name;
        _location.text = customer.location;
        _address.text = customer.address;
        _pipeline = customer.pipeline;
        _otherDetails.setDetails(customer.otherDetails);
      }
      _fieldErrors = {
        for (final entry in _fieldErrors.entries)
          if (!entry.key.startsWith('lead_update.')) entry.key: entry.value,
      };
    });
  }

  bool _canEditCustomer(String field) {
    final customer = _customer;
    if (customer == null) return false;
    final role = context.read<AuthProvider>().role ?? Role.staff;
    return RecordRules.canEditLeadField(role, field, pipelineIsDefault: customer.pipelineIsDefault);
  }

  /// Only the customer details that differ from what was loaded.
  Map<String, dynamic> _customerChanges() {
    final customer = _customer;
    if (customer == null) return const {};
    return {
      if (_name.text.trim() != customer.name) 'name': _name.text.trim(),
      if (_location.text.trim() != customer.location) 'location': _location.text.trim(),
      if (_address.text.trim() != customer.address) 'address': _address.text.trim(),
      if (_canEditCustomer('pipeline') && _pipeline != null && _pipeline != customer.pipeline) 'pipeline': _pipeline,
      if (_canEditCustomer('other_details') && _otherDetails.hasChangesFrom(customer.otherDetails))
        'other_details': [for (final d in _otherDetails.toDetails()) d.toJson()],
    };
  }

  /// The call is still ringing or in progress: the form can be filled in but
  /// not saved yet.
  bool get _callOngoing {
    final call = _call;
    return call != null && call.callStatus != 'COMPLETED' && !RecordRules.isCallOpenForForm(call.callStatus);
  }

  /// Suggests existing customers on the caller's number.
  Future<void> _lookUpCaller(String phone) async {
    setState(() {
      _lookupLoading = true;
      _lookupFailed = false;
    });
    try {
      final lookup = await context.read<LeadProvider>().lookup(phone);
      if (!mounted) return;
      setState(() => _matches = lookup.matches);
      // One match: very likely the same person. Several: let staff choose.
      if (lookup.status == LookupStatus.existingUser) _selectCustomer(lookup.matches.first.id);
    } on ApiException {
      if (mounted) setState(() => _lookupFailed = true);
    } finally {
      if (mounted) setState(() => _lookupLoading = false);
    }
  }

  bool get _isNewCustomer => _call?.lead == null && _selectedLeadId == _newCustomer;

  Future<void> _pickFollowUpDate() async {
    final today = AppDates.today();
    final picked = await showDatePicker(
      context: context,
      firstDate: today,
      lastDate: today.add(const Duration(days: 365)),
      initialDate: _followUpDate ?? today.add(const Duration(days: 1)),
    );
    if (picked != null) {
      setState(() {
        _followUpDate = picked;
        _followUpError = null;
      });
    }
  }

  Future<void> _save({bool confirmSharedPhone = false}) async {
    setState(() {
      _formError = null;
      _fieldErrors = const {};
      _followUpError = _followUp && _followUpDate == null ? 'Pick a follow-up date.' : null;
    });
    final valid = _formKey.currentState!.validate();
    if (!valid || _followUpError != null) return;
    FocusScope.of(context).unfocus();

    if (_callOngoing && !await _callHasEnded()) return;
    if (!mounted) return;

    final call = _call!;
    final leadId = _existingLeadId;
    final changes = leadId == null ? const <String, dynamic>{} : _customerChanges();
    final form = CallCompletion(
      leadId: leadId,
      leadUpdate: changes.isEmpty ? null : {...changes, 'updated_at': _customer!.updatedAtRaw},
      newLead: leadId != null
          ? null
          : NewLeadInput(
              name: _name.text,
              // The server uses the caller's number when none is sent.
              phone: call.phoneNumber == null ? _phone.text : '',
              address: _address.text,
              location: _location.text,
              pipeline: _pipeline,
              otherDetails: _otherDetails.toDetails(),
              confirmSharedPhone: confirmSharedPhone,
            ),
      callResult: _result!,
      notes: _notes.text,
      followUpRequired: _followUp,
      followUpDate: _followUp ? _followUpDate : null,
    );

    setState(() => _isSaving = true);
    try {
      final saved = await context.read<CallProvider>().complete(call.uniqueCallId, form);
      if (!mounted) return;
      final dashboard = context.read<DashboardProvider>();
      if (dashboard.data != null) {
        unawaited(dashboard.load(isAdmin: context.read<AuthProvider>().isAdmin));
      }
      // The "complete the call record" notification is done with.
      unawaited(context.read<AppServices>().monitoring.dismissCallNotification(call.uniqueCallId));
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Call record saved.')));
      context.pop(saved);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      await _handleError(e);
    } finally {
      if (mounted && _isSaving) setState(() => _isSaving = false);
    }
  }

  /// Checks with the server whether the call has ended since the form opened.
  Future<bool> _callHasEnded() async {
    const waitMessage = "The call hasn't ended yet. Save again once it ends; what you entered is kept.";
    setState(() => _isSaving = true);
    try {
      final fresh = await context.read<CallProvider>().fetch(widget.uniqueCallId);
      if (!mounted) return false;
      setState(() => _call = fresh);
      if (fresh.callStatus == 'COMPLETED') return false; // the build shows "already complete"
      if (!RecordRules.isCallOpenForForm(fresh.callStatus)) {
        setState(() => _formError = waitMessage);
        return false;
      }
      return true;
    } on ApiException catch (e) {
      if (mounted) setState(() => _formError = e.isNetworkError ? waitMessage : e.message);
      return false;
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _handleError(ApiException e) async {
    switch (e.code) {
      case ApiErrorCode.leadModified:
        // Someone else saved this customer first: show their version.
        setState(() {
          _editingCustomer = false;
          _notice =
              'Someone else changed this customer while you were filling in the form. '
              'Their latest details are shown; check them and save again.';
        });
        final id = _existingLeadId;
        if (id != null) await _loadCustomer(id);
      case ApiErrorCode.permissionDenied when e.details['fields'] is List:
        setState(() => _formError = "You can't change: ${(e.details['fields'] as List).join(', ')}.");
      case ApiErrorCode.phoneAlreadyExists:
        final matches = conflictMatches(e);
        final choice = await showPhoneConflictSheet(context, matches: matches, useExistingLabel: 'Use');
        if (!mounted) return;
        switch (choice) {
          case UseExistingLead(:final lead):
            setState(() {
              if (_matches.every((m) => m.id != lead.id)) _matches = [..._matches, lead];
            });
            _selectCustomer(lead.id);
            setState(() => _notice = 'This customer is now selected. Check their details and save again.');
          case AddAnotherPerson():
            await _save(confirmSharedPhone: true);
          case null:
            break;
        }
      case ApiErrorCode.invalidCallTransition:
        setState(() => _formError = 'This call has not ended yet, so its record cannot be completed.');
      default:
        setState(() {
          _fieldErrors = e.fieldErrors;
          if (e.fieldErrors.keys.any((key) => key.startsWith('lead_update.'))) {
            _editingCustomer = true;
          }
          _followUpError = e.fieldError('follow_up_date');
          _formError = e.isValidationError
              ? (e.fieldError('non_field_errors') ??
                    e.fieldError('lead_id') ??
                    'Please correct the highlighted fields.')
              : e.message;
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final call = _call;
    if (call == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Complete call')),
        body: _loadError != null ? ErrorView(message: _loadError!.message, onRetry: _loadCall) : const LoadingView(),
      );
    }
    if (call.callStatus == 'COMPLETED') {
      return Scaffold(
        appBar: AppBar(title: const Text('Complete call')),
        body: const EmptyView(icon: Icons.task_alt, title: 'This call record is already complete'),
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(_callOngoing ? 'Call in progress' : 'Complete call')),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: AppSpacing.screen,
            children: [
              _CallSummary(call: call),
              if (_callOngoing) ...[
                const SizedBox(height: AppSpacing.md),
                const MessageBanner(
                  message: 'The call is still going. You can fill this in now and save once it ends.',
                  type: MessageBannerType.info,
                ),
              ],
              if (_notice != null) ...[
                const SizedBox(height: AppSpacing.md),
                MessageBanner(message: _notice!, type: MessageBannerType.info),
              ],
              if (_formError != null) ...[const SizedBox(height: AppSpacing.md), MessageBanner(message: _formError!)],
              SectionHeader(title: 'Customer', action: _customerHeaderAction()),
              _buildCustomer(call),
              const SectionHeader(title: 'Call result'),
              DropdownButtonFormField<String>(
                initialValue: _result,
                decoration: InputDecoration(
                  labelText: 'Result',
                  prefixIcon: const Icon(Icons.flag_outlined),
                  errorText: _fieldErrors['call_result'],
                ),
                items: [
                  for (final choice in AppChoices.callResults)
                    DropdownMenuItem(value: choice.value, child: Text(choice.label)),
                ],
                validator: (value) => value == null ? 'Choose a result.' : null,
                onChanged: (value) => setState(() {
                  _result = value;
                  // The backend treats this result as needing a follow-up.
                  if (value == 'FOLLOW_UP_REQUIRED') _followUp = true;
                }),
              ),
              const SizedBox(height: AppSpacing.md),
              AppTextField(
                label: 'Notes',
                controller: _notes,
                prefixIcon: Icons.notes,
                maxLines: 4,
                hint: 'What was discussed?',
                serverError: _fieldErrors['notes'],
              ),
              const SizedBox(height: AppSpacing.sm),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Follow-up required'),
                value: _followUp,
                onChanged: _result == 'FOLLOW_UP_REQUIRED'
                    ? null
                    : (on) => setState(() {
                        _followUp = on;
                        if (!on) _followUpError = null;
                      }),
              ),
              if (_followUp)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.event),
                  title: Text(_followUpDate == null ? 'Choose a follow-up date' : AppDates.date(_followUpDate!)),
                  subtitle: _followUpError == null
                      ? null
                      : Text(_followUpError!, style: const TextStyle(color: AppColors.danger)),
                  trailing: TextButton(onPressed: _pickFollowUpDate, child: const Text('Pick date')),
                  onTap: _pickFollowUpDate,
                ),
              const SizedBox(height: AppSpacing.lg),
              AppButton(label: 'Save call record', isLoading: _isSaving, onPressed: _save),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCustomer(CallRecord call) {
    if (call.lead != null) return _buildSavedCustomer();
    if (_lookupLoading) {
      return const Padding(
        padding: EdgeInsets.all(AppSpacing.md),
        child: LoadingView(message: 'Checking the number…'),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_lookupFailed)
          const Padding(
            padding: EdgeInsets.only(bottom: AppSpacing.md),
            child: MessageBanner(
              message: "Couldn't check for existing customers. You can still save; a duplicate number will be caught.",
              type: MessageBannerType.info,
            ),
          ),
        if (_matches.isNotEmpty)
          Card(
            child: RadioGroup<int>(
              groupValue: _selectedLeadId,
              onChanged: (value) => _selectCustomer(value ?? _newCustomer),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.md, AppSpacing.md, 0),
                    child: Text(
                      _matches.length == 1
                          ? 'This number belongs to a saved customer:'
                          : 'This number is shared by ${_matches.length} customers. Who called?',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ),
                  for (final lead in _matches)
                    RadioListTile<int>(
                      value: lead.id,
                      title: Text(lead.name),
                      subtitle: lead.locationAndPipeline.isEmpty ? null : Text(lead.locationAndPipeline),
                    ),
                  const RadioListTile<int>(value: _newCustomer, title: Text('Someone new on this number')),
                ],
              ),
            ),
          ),
        if (_isNewCustomer) ...[
          if (_matches.isNotEmpty) const SizedBox(height: AppSpacing.md),
          AppTextField(
            label: 'Customer name',
            controller: _name,
            prefixIcon: Icons.person_outline,
            textInputAction: TextInputAction.next,
            validator: Validators.required('Customer name'),
            serverError: _fieldErrors['new_lead.name'],
          ),
          const SizedBox(height: AppSpacing.md),
          AppTextField(
            label: 'Phone number',
            controller: _phone,
            prefixIcon: Icons.phone_outlined,
            keyboardType: TextInputType.phone,
            enabled: call.phoneNumber == null,
            hint: '+91 98765 43210',
            validator: call.phoneNumber == null ? Validators.required('Phone number') : null,
            serverError: _fieldErrors['new_lead.phone'],
          ),
          const SizedBox(height: AppSpacing.md),
          AppTextField(
            label: 'Location',
            controller: _location,
            prefixIcon: Icons.place_outlined,
            textInputAction: TextInputAction.next,
            serverError: _fieldErrors['new_lead.location'],
          ),
          const SizedBox(height: AppSpacing.md),
          AppTextField(
            label: 'Address',
            controller: _address,
            prefixIcon: Icons.home_outlined,
            maxLines: 2,
            serverError: _fieldErrors['new_lead.address'],
          ),
          const SizedBox(height: AppSpacing.md),
          PipelineDropdown(
            value: _pipeline,
            label: 'Pipeline / source',
            errorText: _fieldErrors['new_lead.pipeline'],
            onChanged: (value) => setState(() => _pipeline = value),
          ),
          OtherDetailsEditor(
            controller: _otherDetails,
            errorText: _fieldErrors['new_lead.other_details'],
          ),
        ],
        if (!_isNewCustomer) ...[const SizedBox(height: AppSpacing.md), _buildSavedCustomer()],
      ],
    );
  }

  Widget? _customerHeaderAction() {
    if (_isNewCustomer || _customer == null) return null;
    if (_editingCustomer) {
      return TextButton(onPressed: _cancelCustomerEdit, child: const Text('Cancel'));
    }
    return TextButton.icon(
      onPressed: () => setState(() => _editingCustomer = true),
      icon: const Icon(Icons.edit_outlined, size: 18),
      label: const Text('Edit'),
    );
  }

  /// A saved customer's details: read-only by default, editable after Edit.
  Widget _buildSavedCustomer() {
    final customer = _customer;
    if (customer == null) {
      if (_customerError != null) {
        return MessageBanner(
          message:
              "Couldn't load this customer's details (${_customerError!.message}). "
              'You can still save the call for them.',
        );
      }
      return const Padding(
        padding: EdgeInsets.all(AppSpacing.md),
        child: LoadingView(message: 'Loading customer…'),
      );
    }
    final canEditPipeline = _canEditCustomer('pipeline');
    final hint = Theme.of(context).textTheme.bodySmall;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!_editingCustomer)
          Card(
            child: Column(
              children: [
                _CustomerInfoTile(icon: Icons.person_outline, label: 'Customer name', value: customer.name),
                _CustomerInfoTile(icon: Icons.phone_outlined, label: 'Phone number', value: customer.displayPhone),
                _CustomerInfoTile(icon: Icons.place_outlined, label: 'Location', value: customer.location),
                _CustomerInfoTile(icon: Icons.home_outlined, label: 'Address', value: customer.address),
                _CustomerInfoTile(icon: Icons.alt_route, label: 'Pipeline / source', value: customer.pipelineLabel),
                for (final detail in customer.otherDetails)
                  _CustomerInfoTile(icon: Icons.label_outline, label: detail.key, value: detail.value),
              ],
            ),
          )
        else ...[
          Text('Fill in anything missing or correct it; changes are saved with this call.', style: hint),
          const SizedBox(height: AppSpacing.md),
          AppTextField(
            label: 'Customer name',
            controller: _name,
            prefixIcon: Icons.person_outline,
            textInputAction: TextInputAction.next,
            validator: Validators.required('Customer name'),
            serverError: _fieldErrors['lead_update.name'],
          ),
          const SizedBox(height: AppSpacing.md),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.phone_outlined),
            title: Text(customer.displayPhone),
            subtitle: const Text('The phone number is changed on the customer screen'),
          ),
          AppTextField(
            label: 'Location',
            controller: _location,
            prefixIcon: Icons.place_outlined,
            textInputAction: TextInputAction.next,
            hint: 'e.g. Malappuram',
            serverError: _fieldErrors['lead_update.location'],
          ),
          const SizedBox(height: AppSpacing.md),
          AppTextField(
            label: 'Address',
            controller: _address,
            prefixIcon: Icons.home_outlined,
            maxLines: 2,
            serverError: _fieldErrors['lead_update.address'],
          ),
          const SizedBox(height: AppSpacing.md),
          PipelineDropdown(
            value: _pipeline,
            label: 'Pipeline / source',
            currentLabel: customer.pipelineLabel,
            errorText: _fieldErrors['lead_update.pipeline'],
            onChanged: canEditPipeline ? (value) => setState(() => _pipeline = value) : null,
          ),
          if (!canEditPipeline)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs, left: AppSpacing.sm),
              child: Text('Only an admin can change a pipeline once it is set.', style: hint),
            ),
          OtherDetailsEditor(
            controller: _otherDetails,
            errorText: _fieldErrors['lead_update.other_details'],
          ),
        ],
        EarlierCalls(key: ValueKey('earlier-${customer.id}'), leadId: customer.id, currentCallId: widget.uniqueCallId),
      ],
    );
  }
}

class _CustomerInfoTile extends StatelessWidget {
  const _CustomerInfoTile({required this.icon, required this.label, required this.value});

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon),
      title: Text(label),
      subtitle: Text(value.isEmpty ? 'Not set' : value),
    );
  }
}

class _CallSummary extends StatelessWidget {
  const _CallSummary({required this.call});

  final CallRecord call;

  @override
  Widget build(BuildContext context) {
    final details = [
      AppDates.relativeDateTime(call.callStartedAt),
      AppChoices.labelOf(AppChoices.callOutcomes, call.callOutcome),
      if (call.callOutcome == 'ANSWERED') AppDates.duration(call.duration),
    ].join(' · ');
    return Card(
      child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.call)),
        title: Text(call.phoneNumber ?? 'Hidden number'),
        subtitle: Text(details),
      ),
    );
  }
}
