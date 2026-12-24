import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/routing/app_routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/paginated_list_view.dart';
import '../../../shared/widgets/state_views.dart';
import '../../../shared/widgets/status_chip.dart';
import '../../pipelines/providers/pipeline_provider.dart';
import '../models/lead.dart';
import '../providers/lead_provider.dart';

/// Every customer, with search by name, phone or location.
class LeadListScreen extends StatefulWidget {
  const LeadListScreen({super.key});

  @override
  State<LeadListScreen> createState() => _LeadListScreenState();
}

class _LeadListScreenState extends State<LeadListScreen> {
  final _search = TextEditingController();
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    final provider = context.read<LeadProvider>();
    _search.text = provider.search;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      provider.refresh();
      context.read<PipelineProvider>().load();
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    setState(() {}); // show or hide the clear button
    _debounce?.cancel();
    _debounce = Timer(
      const Duration(milliseconds: 400),
      () => context.read<LeadProvider>().setSearch(value),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<LeadProvider>();
    final pipelines = context.watch<PipelineProvider>().items;

    return Scaffold(
      appBar: AppBar(title: const Text('Leads')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push(AppRoutes.leadNew),
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text('Add lead'),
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
                hintText: 'Search name, phone or location',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear',
                        icon: const Icon(Icons.close),
                        onPressed: () {
                          _search.clear();
                          _onSearchChanged('');
                        },
                      ),
              ),
            ),
          ),
          SizedBox(
            height: 52,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
              children: [
                _PipelineChip(label: 'All', value: null, selected: provider.pipeline == null),
                for (final pipeline in pipelines)
                  _PipelineChip(
                    label: pipeline.name,
                    value: pipeline.id,
                    selected: provider.pipeline == pipeline.id,
                  ),
              ],
            ),
          ),
          Expanded(child: _buildList(provider)),
        ],
      ),
    );
  }

  Widget _buildList(LeadProvider provider) {
    if (provider.isLoading && provider.items.isEmpty) return const LoadingView();
    if (provider.error != null) {
      return ErrorView(message: provider.error!.message, onRetry: provider.refresh);
    }
    if (provider.isEmpty) {
      final filtered = provider.search.isNotEmpty || provider.pipeline != null;
      return EmptyView(
        icon: Icons.people_outline,
        title: filtered ? 'No matching customers' : 'No customers yet',
        message: filtered
            ? 'Try another name or number. Phone search needs at least 3 digits.'
            : 'Customers appear here after calls, or tap "Add lead".',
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
          '${provider.count} ${provider.count == 1 ? 'customer' : 'customers'}',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ),
      itemBuilder: (context, index) => LeadTile(lead: provider.items[index]),
    );
  }
}

class _PipelineChip extends StatelessWidget {
  const _PipelineChip({required this.label, required this.value, required this.selected});

  final String label;
  final int? value;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: AppSpacing.sm),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => context.read<LeadProvider>().setPipeline(value),
      ),
    );
  }
}

/// One customer in a list.
class LeadTile extends StatelessWidget {
  const LeadTile({super.key, required this.lead, this.onTap});

  final Lead lead;

  /// Defaults to opening the customer's details.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final initial = lead.name.trim().isEmpty ? '?' : lead.name.trim()[0].toUpperCase();
    return ListTile(
      onTap: onTap ?? () => context.push(AppRoutes.leadDetail(lead.id)),
      leading: CircleAvatar(child: Text(initial)),
      title: Text(lead.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        [lead.displayPhone, if (lead.location.isNotEmpty) lead.location].join(' · '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: StatusChip(label: lead.pipelineLabel, color: AppColors.info),
    );
  }
}
