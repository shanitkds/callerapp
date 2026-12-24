import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../core/permissions/role.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../../../shared/widgets/status_chip.dart';
import '../../auth/providers/auth_provider.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  Future<void> _logout(BuildContext context) async {
    final auth = context.read<AuthProvider>();
    final confirmed = await showConfirmDialog(
      context,
      title: 'Log out?',
      message: 'You will need to sign in again to use the app.',
      confirmLabel: 'Log out',
      isDestructive: true,
    );
    if (confirmed) await auth.logout();
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final user = auth.user;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: user == null
          ? const SizedBox.shrink()
          : RefreshIndicator(
              onRefresh: auth.reloadUser,
              child: ListView(
                padding: AppSpacing.screen,
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: Column(
                        children: [
                          CircleAvatar(
                            radius: 36,
                            backgroundColor: theme.colorScheme.primaryContainer,
                            child: Text(
                              user.initials,
                              style: theme.textTheme.headlineSmall?.copyWith(
                                color: theme.colorScheme.onPrimaryContainer,
                              ),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          Text(user.displayName, style: theme.textTheme.titleLarge),
                          const SizedBox(height: AppSpacing.sm),
                          StatusChip(
                            label: user.role.label,
                            color: user.role == Role.admin ? AppColors.info : AppColors.success,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Card(
                    child: Column(
                      children: [
                        _InfoTile(icon: Icons.alternate_email, label: 'Username', value: user.username),
                        _InfoTile(icon: Icons.email_outlined, label: 'Email', value: user.email),
                        _InfoTile(icon: Icons.phone_outlined, label: 'Phone', value: user.phone),
                        if (user.createdAt != null)
                          _InfoTile(
                            icon: Icons.calendar_today_outlined,
                            label: 'Member since',
                            value: DateFormat.yMMMd().format(user.createdAt!),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  AppButton(
                    label: 'Log out',
                    icon: Icons.logout,
                    variant: AppButtonVariant.danger,
                    onPressed: () => _logout(context),
                  ),
                ],
              ),
            ),
    );
  }
}

class _InfoTile extends StatelessWidget {
  const _InfoTile({required this.icon, required this.label, required this.value});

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
