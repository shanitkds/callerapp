import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/routing/app_routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/date_format.dart';
import '../../../shared/constants/app_choices.dart';
import '../../../shared/widgets/paginated_list_view.dart';
import '../../../shared/widgets/state_views.dart';
import '../../auth/providers/auth_provider.dart';
import '../models/call_filters.dart';
import '../providers/call_provider.dart';
import 'widgets/call_tile.dart';

enum _CallTab { all, formsPending, followUps }

/// Call history. Admin sees every call; Staff see their own (the backend
/// decides). Tabs for forms still to fill in and open follow-ups.
///
/// "All" and "Follow-ups" show each phone number once (its newest call and
/// how many calls it had); the call page lists the number's other calls.
/// "Forms pending" lists every call, because each one needs its own form.
class CallListScreen extends StatefulWidget {
  const CallListScreen({super.key});

  @override
  State<CallListScreen> createState() => _CallListScreenState();
}

class _CallListScreenState extends State<CallListScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => context.read<CallProvider>().refresh());
  }

  _CallTab _tabOf(CallFilters filters) {
    if (filters.status == 'FORM_PENDING') return _CallTab.formsPending;
    if (filters.followUp != null) return _CallTab.followUps;
    return _CallTab.all;
  }

  void _selectTab(_CallTab tab) {
    final provider = context.read<CallProvider>();
    final filters = provider.filters;
    provider.setFilters(switch (tab) {
      _CallTab.all => filters.withTab(perNumber: true),
      _CallTab.formsPending => filters.withTab(status: 'FORM_PENDING'),
      _CallTab.followUps => filters.withTab(followUp: 'pending', perNumber: true),
    });
  }

  Future<void> _openFilters() async {
    final provider = context.read<CallProvider>();
    final updated = await showModalBottomSheet<CallFilters>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _FilterSheet(initial: provider.filters),
    );
    if (updated != null) await provider.setFilters(updated);
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<CallProvider>();
    final isAdmin = context.watch<AuthProvider>().isAdmin;
    final filters = provider.filters;
    final tab = _tabOf(filters);

    return Scaffold(
      appBar: AppBar(
        title: Text(isAdmin ? 'All calls' : 'My calls'),
        actions: [
          IconButton(
            tooltip: 'Filters',
            onPressed: _openFilters,
            icon: Badge(
              isLabelVisible: filters.extraCount > 0,
              label: Text('${filters.extraCount}'),
              child: const Icon(Icons.filter_list),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.sm, AppSpacing.md, 0),
            child: SegmentedButton<_CallTab>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: _CallTab.all, label: Text('All')),
                ButtonSegment(value: _CallTab.formsPending, label: Text('Forms pending')),
                ButtonSegment(value: _CallTab.followUps, label: Text('Follow-ups')),
              ],
              selected: {tab},
              onSelectionChanged: (selection) => _selectTab(selection.first),
            ),
          ),
          if (tab == _CallTab.followUps)
            SizedBox(
              height: 52,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
                children: [
                  for (final choice in AppChoices.followUpFilters)
                    Padding(
                      padding: const EdgeInsets.only(right: AppSpacing.sm),
                      child: ChoiceChip(
                        label: Text(choice.label),
                        selected: filters.followUp == choice.value,
                        onSelected: (_) =>
                            provider.setFilters(filters.withTab(followUp: choice.value, perNumber: true)),
                      ),
                    ),
                ],
              ),
            )
          else
            const SizedBox(height: AppSpacing.sm),
          Expanded(child: _buildList(provider, tab, isAdmin)),
        ],
      ),
    );
  }

  Widget _buildList(CallProvider provider, _CallTab tab, bool isAdmin) {
    if (provider.isLoading && provider.items.isEmpty) return const LoadingView();
    if (provider.error != null) {
      return ErrorView(message: provider.error!.message, onRetry: provider.refresh);
    }
    if (provider.isEmpty) {
      return switch (tab) {
        _CallTab.formsPending => const EmptyView(
          icon: Icons.task_alt,
          title: 'No forms pending',
          message: 'Every finished call has its post-call form.',
        ),
        _CallTab.followUps => const EmptyView(icon: Icons.event_available, title: 'No follow-ups here'),
        _CallTab.all => EmptyView(
          icon: Icons.call_outlined,
          title: provider.filters.extraCount > 0 ? 'No calls match these filters' : 'No calls yet',
          message: provider.filters.extraCount > 0 ? null : 'Calls appear here once monitoring records them.',
        ),
      };
    }

    return PaginatedListView(
      itemCount: provider.items.length,
      hasMore: provider.hasMore,
      isLoadingMore: provider.isLoadingMore,
      loadMoreFailed: provider.loadMoreFailed,
      onLoadMore: provider.loadMore,
      onRefresh: provider.refresh,
      padding: const EdgeInsets.only(bottom: AppSpacing.lg),
      header: Padding(
        padding: const EdgeInsets.fromLTRB(AppSpacing.md, 0, AppSpacing.md, AppSpacing.xs),
        child: Text(
          provider.filters.perNumber
              ? '${provider.count} ${provider.count == 1 ? 'number' : 'numbers'}'
              : '${provider.count} ${provider.count == 1 ? 'call' : 'calls'}',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ),
      itemBuilder: (context, index) {
        final call = provider.items[index];
        return CallTile(
          call: call,
          showStaff: isAdmin,
          onTap: () => context.push(AppRoutes.callDetail(call.uniqueCallId), extra: call),
        );
      },
    );
  }
}

/// Outcome, result and date range.
class _FilterSheet extends StatefulWidget {
  const _FilterSheet({required this.initial});

  final CallFilters initial;

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late String? _outcome = widget.initial.outcome;
  late String? _result = widget.initial.result;
  late DateTimeRange? _range = widget.initial.dateFrom == null || widget.initial.dateTo == null
      ? null
      : DateTimeRange(start: widget.initial.dateFrom!, end: widget.initial.dateTo!);

  Future<void> _pickRange() async {
    final today = AppDates.today();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(today.year - 2),
      lastDate: today,
      initialDateRange: _range,
    );
    if (picked != null) setState(() => _range = picked);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(AppSpacing.md, 0, AppSpacing.md, AppSpacing.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Filter calls', style: theme.textTheme.titleLarge),
            const SizedBox(height: AppSpacing.md),
            Text('Outcome', style: theme.textTheme.labelLarge),
            Wrap(
              spacing: AppSpacing.sm,
              children: [
                for (final choice in AppChoices.callOutcomes)
                  FilterChip(
                    label: Text(choice.label),
                    selected: _outcome == choice.value,
                    onSelected: (on) => setState(() => _outcome = on ? choice.value : null),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Text('Result', style: theme.textTheme.labelLarge),
            Wrap(
              spacing: AppSpacing.sm,
              children: [
                for (final choice in AppChoices.callResults)
                  FilterChip(
                    label: Text(choice.label),
                    selected: _result == choice.value,
                    onSelected: (on) => setState(() => _result = on ? choice.value : null),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            OutlinedButton.icon(
              onPressed: _pickRange,
              icon: const Icon(Icons.date_range),
              label: Text(
                _range == null ? 'Any date' : '${AppDates.date(_range!.start)} – ${AppDates.date(_range!.end)}',
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed: () => Navigator.of(context).pop(widget.initial.withExtras()),
                    child: const Text('Clear'),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: FilledButton(
                    onPressed: () => Navigator.of(context).pop(
                      widget.initial.withExtras(
                        outcome: _outcome,
                        result: _result,
                        dateFrom: _range?.start,
                        dateTo: _range?.end,
                      ),
                    ),
                    child: const Text('Apply'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
