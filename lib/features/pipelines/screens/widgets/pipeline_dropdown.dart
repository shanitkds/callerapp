import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/pipeline.dart';
import '../../providers/pipeline_provider.dart';

/// Picks a pipeline from the Admin-managed list (loaded on first use).
///
/// [value] `null` shows the default pipeline. A pipeline missing from the
/// list (deleted meanwhile, or the list failed to load) is still shown with
/// [currentLabel], so an existing customer's pipeline never disappears.
/// [onChanged] `null` disables the field.
class PipelineDropdown extends StatefulWidget {
  const PipelineDropdown({
    super.key,
    required this.value,
    required this.onChanged,
    this.currentLabel = '',
    this.label = 'Pipeline',
    this.errorText,
  });

  final int? value;
  final ValueChanged<int>? onChanged;
  final String currentLabel;
  final String label;
  final String? errorText;

  @override
  State<PipelineDropdown> createState() => _PipelineDropdownState();
}

class _PipelineDropdownState extends State<PipelineDropdown> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<PipelineProvider>().load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<PipelineProvider>();
    final selected = widget.value ?? provider.defaultPipeline?.id;
    final items = [...provider.items];
    if (selected != null && !items.any((p) => p.id == selected)) {
      items.add(Pipeline(id: selected, name: widget.currentLabel.isEmpty ? 'Current pipeline' : widget.currentLabel));
    }

    String? helper;
    if (items.isEmpty) {
      helper = provider.error != null ? "Couldn't load pipelines. The default will be used." : 'Loading pipelines…';
    }

    return DropdownButtonFormField<int>(
      // Rebuild when the list arrives so the default shows as selected.
      key: ValueKey('pipeline-$selected-${items.length}'),
      initialValue: selected,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: widget.label,
        prefixIcon: const Icon(Icons.alt_route),
        errorText: widget.errorText,
        helperText: helper,
      ),
      items: [
        for (final pipeline in items)
          DropdownMenuItem(
            value: pipeline.id,
            child: Text(pipeline.name, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: widget.onChanged == null || items.isEmpty
          ? null
          : (value) {
              if (value != null) widget.onChanged!(value);
            },
    );
  }
}
