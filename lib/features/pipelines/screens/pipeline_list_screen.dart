import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../../../shared/widgets/state_views.dart';
import '../../../shared/widgets/status_chip.dart';
import '../models/pipeline.dart';
import '../providers/pipeline_provider.dart';

/// Admin only (guarded by the router): create, rename and delete pipelines.
///
/// The default pipeline (Direct Call) can be renamed but not deleted, and a
/// pipeline that still has customers cannot be deleted.
class PipelineListScreen extends StatefulWidget {
  const PipelineListScreen({super.key});

  @override
  State<PipelineListScreen> createState() => _PipelineListScreenState();
}

class _PipelineListScreenState extends State<PipelineListScreen> {
  @override
  void initState() {
    super.initState();
    // Always reload: the customer counts change as leads are saved.
    WidgetsBinding.instance.addPostFrameCallback((_) => context.read<PipelineProvider>().refresh());
  }

  Future<void> _create() async {
    final created = await showPipelineNameDialog(context);
    if (created != null && mounted) _toast('Pipeline "${created.name}" added.');
  }

  Future<void> _rename(Pipeline pipeline) async {
    final updated = await showPipelineNameDialog(context, pipeline: pipeline);
    if (updated != null && mounted) _toast('Pipeline renamed to "${updated.name}".');
  }

  Future<void> _delete(Pipeline pipeline) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Delete pipeline?',
      message: '"${pipeline.name}" will be removed. This cannot be undone.',
      confirmLabel: 'Delete',
      isDestructive: true,
    );
    if (!confirmed || !mounted) return;
    final provider = context.read<PipelineProvider>();
    try {
      await provider.delete(pipeline);
      if (mounted) _toast('Pipeline "${pipeline.name}" deleted.');
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == ApiErrorCode.pipelineInUse) {
        final count = (e.details['lead_count'] as num?)?.toInt();
        _toast(count == null
            ? e.message
            : "Can't delete: $count ${count == 1 ? 'customer uses' : 'customers use'} this pipeline. "
                'Move them to another pipeline first.');
        provider.refresh(); // the count on screen was out of date
      } else {
        _toast(e.message);
      }
    }
  }

  void _toast(String message) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<PipelineProvider>();

    return Scaffold(
      appBar: AppBar(title: const Text('Pipelines')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _create,
        icon: const Icon(Icons.add),
        label: const Text('Add pipeline'),
      ),
      body: _buildBody(provider),
    );
  }

  Widget _buildBody(PipelineProvider provider) {
    if (provider.isLoading && provider.items.isEmpty) return const LoadingView();
    if (provider.error != null && provider.items.isEmpty) {
      return ErrorView(message: provider.error!.message, onRetry: provider.refresh);
    }
    if (provider.items.isEmpty) {
      return const EmptyView(
        icon: Icons.alt_route,
        title: 'No pipelines yet',
        message: 'Tap "Add pipeline" to create one.',
      );
    }
    return RefreshIndicator(
      onRefresh: provider.refresh,
      child: ListView.separated(
        padding: const EdgeInsets.only(bottom: 88), // room for the button
        itemCount: provider.items.length,
        separatorBuilder: (context, index) => const Divider(height: 1),
        itemBuilder: (context, index) {
          final pipeline = provider.items[index];
          return _PipelineTile(
            pipeline: pipeline,
            onRename: () => _rename(pipeline),
            onDelete: () => _delete(pipeline),
          );
        },
      ),
    );
  }
}

class _PipelineTile extends StatelessWidget {
  const _PipelineTile({required this.pipeline, required this.onRename, required this.onDelete});

  final Pipeline pipeline;
  final VoidCallback onRename;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final count = pipeline.leadCount;
    return ListTile(
      leading: const CircleAvatar(child: Icon(Icons.alt_route)),
      title: Row(
        children: [
          Flexible(child: Text(pipeline.name, maxLines: 1, overflow: TextOverflow.ellipsis)),
          if (pipeline.isDefault) ...[
            const SizedBox(width: AppSpacing.sm),
            const StatusChip(label: 'Default', color: AppColors.info),
          ],
        ],
      ),
      subtitle: Text('$count ${count == 1 ? 'customer' : 'customers'}'),
      onTap: onRename,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(tooltip: 'Rename', icon: const Icon(Icons.edit_outlined), onPressed: onRename),
          IconButton(
            tooltip: pipeline.isDefault
                ? 'The default pipeline cannot be deleted'
                : count > 0
                    ? 'In use by customers'
                    : 'Delete',
            icon: const Icon(Icons.delete_outline),
            color: AppColors.danger,
            onPressed: pipeline.canDelete ? onDelete : null,
          ),
        ],
      ),
    );
  }
}

/// Asks for a pipeline name and saves it: creates a pipeline, or renames
/// [pipeline]. Server errors (e.g. a duplicate name) stay in the dialog.
/// Returns the saved pipeline, or `null` if cancelled.
Future<Pipeline?> showPipelineNameDialog(BuildContext context, {Pipeline? pipeline}) {
  return showDialog<Pipeline>(
    context: context,
    builder: (_) => ChangeNotifierProvider.value(
      value: context.read<PipelineProvider>(),
      child: _PipelineNameDialog(pipeline: pipeline),
    ),
  );
}

class _PipelineNameDialog extends StatefulWidget {
  const _PipelineNameDialog({this.pipeline});

  final Pipeline? pipeline;

  @override
  State<_PipelineNameDialog> createState() => _PipelineNameDialogState();
}

class _PipelineNameDialogState extends State<_PipelineNameDialog> {
  static const _maxLength = 80;

  late final _name = TextEditingController(text: widget.pipeline?.name ?? '');
  final _formKey = GlobalKey<FormState>();
  bool _isSaving = false;
  String? _serverError;

  bool get _isEdit => widget.pipeline != null;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _serverError = null);
    if (!_formKey.currentState!.validate()) return;
    final name = _name.text.trim();
    final original = widget.pipeline;
    if (original != null && name == original.name) {
      Navigator.of(context).pop();
      return;
    }

    setState(() => _isSaving = true);
    final provider = context.read<PipelineProvider>();
    try {
      final saved = original == null ? await provider.create(name) : await provider.rename(original, name);
      if (mounted) Navigator.of(context).pop(saved);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _serverError = e.fieldError('name') ?? e.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(_isEdit ? 'Rename pipeline' : 'Add pipeline'),
      content: Form(
        key: _formKey,
        child: TextFormField(
          controller: _name,
          autofocus: true,
          maxLength: _maxLength,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.done,
          decoration: InputDecoration(
            labelText: 'Pipeline name',
            hintText: 'e.g. Instagram Ads',
            errorText: _serverError,
          ),
          validator: (value) => (value == null || value.trim().isEmpty) ? 'Enter a name.' : null,
          onChanged: (_) {
            if (_serverError != null) setState(() => _serverError = null);
          },
          onFieldSubmitted: (_) => _isSaving ? null : _save(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _isSaving ? null : _save,
          child: _isSaving
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : Text(_isEdit ? 'Save' : 'Add'),
        ),
      ],
    );
  }
}
