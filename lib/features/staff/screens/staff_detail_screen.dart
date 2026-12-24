import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/routing/app_routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/date_format.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../../../shared/widgets/state_views.dart';
import '../../../shared/widgets/status_chip.dart';
import '../../auth/models/user.dart';
import '../providers/staff_provider.dart';

/// Admin only: one staff account, with edit and activate/deactivate.
class StaffDetailScreen extends StatefulWidget {
  const StaffDetailScreen({super.key, required this.staffId});

  final int staffId;

  @override
  State<StaffDetailScreen> createState() => _StaffDetailScreenState();
}

class _StaffDetailScreenState extends State<StaffDetailScreen> {
  User? _staff;
  ApiException? _error;
  bool _isChangingStatus = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final staff = await context.read<StaffProvider>().fetch(widget.staffId);
      if (mounted) setState(() => _staff = staff);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _edit() async {
    final updated = await context.push<User>(AppRoutes.staffEdit(widget.staffId), extra: _staff);
    if (updated != null && mounted) setState(() => _staff = updated);
  }

  Future<void> _toggleStatus() async {
    final staff = _staff!;
    final activate = !staff.isActive;
    final confirmed = await showConfirmDialog(
      context,
      title: activate ? 'Activate ${staff.displayName}?' : 'Deactivate ${staff.displayName}?',
      message: activate
          ? 'They will be able to sign in again.'
          : 'They will be signed out on every device and cannot sign in until reactivated. '
              'Their call history is kept.',
      confirmLabel: activate ? 'Activate' : 'Deactivate',
      isDestructive: !activate,
    );
    if (!confirmed || !mounted) return;

    setState(() => _isChangingStatus = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final updated = await context.read<StaffProvider>().setActive(staff, isActive: activate);
      if (!mounted) return;
      setState(() => _staff = updated);
      messenger.showSnackBar(
        SnackBar(content: Text(activate ? 'Account activated.' : 'Account deactivated.')),
      );
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _isChangingStatus = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final staff = _staff;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Staff details'),
        actions: [
          if (staff != null)
            IconButton(tooltip: 'Edit', icon: const Icon(Icons.edit_outlined), onPressed: _edit),
        ],
      ),
      body: staff == null
          ? (_error != null ? ErrorView(message: _error!.message, onRetry: _load) : const LoadingView())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: AppSpacing.screen,
                children: [
                  _Header(staff: staff),
                  const SizedBox(height: AppSpacing.md),
                  Card(
                    child: Column(
                      children: [
                        _Info(icon: Icons.alternate_email, label: 'Username', value: staff.username),
                        _Info(icon: Icons.email_outlined, label: 'Email', value: staff.email),
                        _Info(icon: Icons.phone_outlined, label: 'Phone', value: staff.phone),
                        _Info(
                          icon: Icons.login,
                          label: 'Last sign-in',
                          value: staff.lastLogin == null ? 'Never' : AppDates.relativeDateTime(staff.lastLogin!),
                        ),
                        if (staff.createdAt != null)
                          _Info(
                            icon: Icons.calendar_today_outlined,
                            label: 'Created',
                            value: AppDates.date(staff.createdAt!),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  AppButton(
                    label: 'Edit details',
                    icon: Icons.edit_outlined,
                    variant: AppButtonVariant.secondary,
                    onPressed: _edit,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AppButton(
                    label: staff.isActive ? 'Deactivate account' : 'Activate account',
                    icon: staff.isActive ? Icons.block : Icons.check_circle_outline,
                    variant: staff.isActive ? AppButtonVariant.danger : AppButtonVariant.primary,
                    isLoading: _isChangingStatus,
                    onPressed: _toggleStatus,
                  ),
                ],
              ),
            ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.staff});

  final User staff;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          children: [
            CircleAvatar(
              radius: 36,
              backgroundColor: theme.colorScheme.primaryContainer,
              child: Text(staff.initials, style: theme.textTheme.headlineSmall),
            ),
            const SizedBox(height: AppSpacing.md),
            Text(staff.displayName, style: theme.textTheme.titleLarge, textAlign: TextAlign.center),
            const SizedBox(height: AppSpacing.sm),
            StatusChip(
              label: staff.isActive ? 'Active' : 'Inactive',
              color: staff.isActive ? AppColors.success : AppColors.neutral,
            ),
          ],
        ),
      ),
    );
  }
}

class _Info extends StatelessWidget {
  const _Info({required this.icon, required this.label, required this.value});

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
