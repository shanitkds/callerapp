import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/routing/app_routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../auth/providers/auth_provider.dart';

/// The Admin's fifth tab. The router shows it only to Admin (Staff get their
/// Profile in this tab instead).
class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('More')),
      body: ListView(
        padding: AppSpacing.screen,
        children: [
          if (user != null)
            Card(
              child: ListTile(
                contentPadding: const EdgeInsets.all(AppSpacing.md),
                leading: CircleAvatar(
                  backgroundColor: theme.colorScheme.primaryContainer,
                  child: Text(user.initials),
                ),
                title: Text(user.displayName),
                subtitle: Text('${user.role.label} · @${user.username}'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push(AppRoutes.profile),
              ),
            ),
          const SizedBox(height: AppSpacing.md),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.manage_accounts_outlined),
                  title: const Text('Staff management'),
                  subtitle: const Text('Create, edit, activate and deactivate staff accounts'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push(AppRoutes.staff),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.alt_route),
                  title: const Text('Pipelines'),
                  subtitle: const Text('Create, rename and delete customer pipelines'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push(AppRoutes.pipelines),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.person_outline),
                  title: const Text('My profile'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push(AppRoutes.profile),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
