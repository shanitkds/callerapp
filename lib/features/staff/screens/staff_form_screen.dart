import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/validators.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_text_field.dart';
import '../../../shared/widgets/message_banner.dart';
import '../../../shared/widgets/state_views.dart';
import '../../auth/models/user.dart';
import '../providers/staff_provider.dart';

/// Admin only: create a staff account, or edit one when [staffId] is set.
///
/// The username cannot be changed after creation, and the role is always
/// STAFF (the backend never lets the API create an admin).
class StaffFormScreen extends StatefulWidget {
  const StaffFormScreen({super.key, this.staffId, this.initial});

  final int? staffId;

  /// The account as already loaded by the detail screen, to skip a reload.
  final User? initial;

  bool get isEdit => staffId != null;

  @override
  State<StaffFormScreen> createState() => _StaffFormScreenState();
}

class _StaffFormScreenState extends State<StaffFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _username = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();

  bool _loaded = false;
  ApiException? _loadError;
  bool _isSaving = false;
  String? _formError;
  Map<String, String> _fieldErrors = const {};

  @override
  void initState() {
    super.initState();
    if (!widget.isEdit) {
      _loaded = true;
    } else if (widget.initial != null && widget.initial!.id == widget.staffId) {
      _fill(widget.initial!);
    } else {
      _load();
    }
  }

  @override
  void dispose() {
    for (final controller in [_name, _username, _email, _phone, _password]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loadError = null);
    try {
      final staff = await context.read<StaffProvider>().fetch(widget.staffId!);
      if (mounted) setState(() => _fill(staff));
    } on ApiException catch (e) {
      if (mounted) setState(() => _loadError = e);
    }
  }

  void _fill(User staff) {
    _name.text = staff.name;
    _username.text = staff.username;
    _email.text = staff.email;
    _phone.text = staff.phone;
    _loaded = true;
  }

  void _clearFieldError(String field) {
    if (_fieldErrors.containsKey(field)) {
      setState(() => _fieldErrors = {..._fieldErrors}..remove(field));
    }
  }

  Future<void> _save() async {
    setState(() {
      _formError = null;
      _fieldErrors = const {};
    });
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();

    setState(() => _isSaving = true);
    final provider = context.read<StaffProvider>();
    final messenger = ScaffoldMessenger.of(context);
    try {
      final User saved;
      if (widget.isEdit) {
        saved = await provider.update(
          widget.staffId!,
          name: _name.text,
          email: _email.text,
          phone: _phone.text,
          password: _password.text,
        );
      } else {
        saved = await provider.create(
          name: _name.text,
          username: _username.text,
          email: _email.text,
          phone: _phone.text,
          password: _password.text,
        );
      }
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text(widget.isEdit ? 'Changes saved.' : 'Staff account created.')),
      );
      context.pop(saved);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _fieldErrors = e.fieldErrors;
        final general = e.fieldError('non_field_errors');
        _formError = e.isValidationError
            ? (general ?? 'Please correct the highlighted fields.')
            : e.message;
      });
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.isEdit ? 'Edit staff' : 'Add staff';

    if (!_loaded) {
      return Scaffold(
        appBar: AppBar(title: Text(title)),
        body: _loadError != null ? ErrorView(message: _loadError!.message, onRetry: _load) : const LoadingView(),
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: AppSpacing.screen,
            children: [
              if (_formError != null) ...[
                MessageBanner(message: _formError!),
                const SizedBox(height: AppSpacing.md),
              ],
              AppTextField(
                label: 'Full name',
                controller: _name,
                prefixIcon: Icons.badge_outlined,
                textInputAction: TextInputAction.next,
                validator: Validators.required('Full name'),
                serverError: _fieldErrors['name'],
                onChanged: (_) => _clearFieldError('name'),
              ),
              const SizedBox(height: AppSpacing.md),
              AppTextField(
                label: 'Username',
                controller: _username,
                prefixIcon: Icons.alternate_email,
                textInputAction: TextInputAction.next,
                enabled: !widget.isEdit,
                hint: widget.isEdit ? null : 'Used to sign in',
                validator: widget.isEdit ? null : Validators.required('Username'),
                serverError: _fieldErrors['username'],
                onChanged: (_) => _clearFieldError('username'),
              ),
              if (widget.isEdit)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.xs, left: AppSpacing.sm),
                  child: Text('The username cannot be changed.', style: Theme.of(context).textTheme.bodySmall),
                ),
              const SizedBox(height: AppSpacing.md),
              AppTextField(
                label: 'Email',
                controller: _email,
                prefixIcon: Icons.email_outlined,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                validator: Validators.email,
                serverError: _fieldErrors['email'],
                onChanged: (_) => _clearFieldError('email'),
              ),
              const SizedBox(height: AppSpacing.md),
              AppTextField(
                label: 'Phone (optional)',
                controller: _phone,
                prefixIcon: Icons.phone_outlined,
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.next,
                hint: '+91 98765 43210',
                serverError: _fieldErrors['phone'],
                onChanged: (_) => _clearFieldError('phone'),
              ),
              const SizedBox(height: AppSpacing.md),
              AppTextField(
                label: widget.isEdit ? 'New password (optional)' : 'Password',
                controller: _password,
                prefixIcon: Icons.lock_outline,
                isPassword: true,
                textInputAction: TextInputAction.done,
                hint: widget.isEdit ? 'Leave blank to keep the current password' : 'At least 8 characters',
                validator: Validators.password(optional: widget.isEdit),
                serverError: _fieldErrors['password'],
                onChanged: (_) => _clearFieldError('password'),
              ),
              const SizedBox(height: AppSpacing.lg),
              AppButton(
                label: widget.isEdit ? 'Save changes' : 'Create account',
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
