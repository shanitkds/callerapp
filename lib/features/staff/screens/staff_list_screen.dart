import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/routing/app_routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/paginated_list_view.dart';
import '../../../shared/widgets/state_views.dart';
import '../../../shared/widgets/status_chip.dart';
import '../../auth/models/user.dart';
import '../providers/staff_provider.dart';

/// Admin only (guarded by the router): every staff account.
class StaffListScreen extends StatefulWidget {
  const StaffListScreen({super.key});

  @override
  State<StaffListScreen> createState() => _StaffListScreenState();
}

class _StaffListScreenState extends State<StaffListScreen> {
  final _search = TextEditingController();
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    final provider = context.read<StaffProvider>();
    _search.text = provider.search;
    WidgetsBinding.instance.addPostFrameCallback((_) => provider.refresh());
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(
      const Duration(milliseconds: 400),
      () => context.read<StaffProvider>().setSearch(value),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<StaffProvider>();

    return Scaffold(
      appBar: AppBar(title: const Text('Staff')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push(AppRoutes.staffNew),
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text('Add staff'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.sm, AppSpacing.md, 0),
            child: TextField(
              controller: _search,
              onChanged: _onSearchChanged,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Search name, username, email or phone',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear',
                        icon: const Icon(Icons.close),
                        onPressed: () {
                          _search.clear();
                          _onSearchChanged('');
                          setState(() {});
                        },
                      ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
            child: Row(
              children: [
                for (final (label, value) in const [('All', null), ('Active', true), ('Inactive', false)])
                  Padding(
                    padding: const EdgeInsets.only(right: AppSpacing.sm),
                    child: ChoiceChip(
                      label: Text(label),
                      selected: provider.activeFilter == value,
                      onSelected: (_) => context.read<StaffProvider>().setActiveFilter(value),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(child: _buildList(provider)),
        ],
      ),
    );
  }

  Widget _buildList(StaffProvider provider) {
    if (provider.isLoading && provider.items.isEmpty) return const LoadingView();
    if (provider.error != null) {
      return ErrorView(message: provider.error!.message, onRetry: provider.refresh);
    }
    if (provider.isEmpty) {
      final filtered = provider.search.isNotEmpty || provider.activeFilter != null;
      return EmptyView(
        icon: Icons.group_outlined,
        title: filtered ? 'No matching staff' : 'No staff accounts yet',
        message: filtered ? 'Try a different search or filter.' : 'Tap "Add staff" to create the first account.',
      );
    }

    return PaginatedListView(
      itemCount: provider.items.length,
      hasMore: provider.hasMore,
      isLoadingMore: provider.isLoadingMore,
      loadMoreFailed: provider.loadMoreFailed,
      onLoadMore: provider.loadMore,
      onRefresh: provider.refresh,
      header: Padding(
        padding: const EdgeInsets.fromLTRB(AppSpacing.md, 0, AppSpacing.md, AppSpacing.xs),
        child: Text(
          '${provider.count} ${provider.count == 1 ? 'account' : 'accounts'}',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ),
      itemBuilder: (context, index) => _StaffTile(staff: provider.items[index]),
    );
  }
}

class _StaffTile extends StatelessWidget {
  const _StaffTile({required this.staff});

  final User staff;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      onTap: () => context.push(AppRoutes.staffDetail(staff.id)),
      leading: CircleAvatar(
        backgroundColor: staff.isActive ? scheme.primaryContainer : scheme.surfaceContainerHighest,
        child: Text(staff.initials),
      ),
      title: Text(staff.displayName, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        '@${staff.username}${staff.email.isEmpty ? '' : ' · ${staff.email}'}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: StatusChip(
        label: staff.isActive ? 'Active' : 'Inactive',
        color: staff.isActive ? AppColors.success : AppColors.neutral,
      ),
    );
  }
}
