import 'package:flutter/foundation.dart';

import '../../../core/api/api_exception.dart';
import '../models/pipeline.dart';
import '../services/pipeline_service.dart';

/// The pipeline list, shared by the lead filters, the lead and post-call
/// forms, and the Admin's pipeline screen. Loaded once per session; Admin
/// changes update it in place.
class PipelineProvider extends ChangeNotifier {
  PipelineProvider(this._service);

  final PipelineService _service;

  List<Pipeline> _items = const [];
  bool _isLoading = false;
  bool _loaded = false;
  ApiException? _error;

  List<Pipeline> get items => _items;
  bool get isLoading => _isLoading;
  bool get isLoaded => _loaded;
  ApiException? get error => _error;

  Pipeline? get defaultPipeline {
    for (final pipeline in _items) {
      if (pipeline.isDefault) return pipeline;
    }
    return null;
  }

  /// Loads the list unless it is already loaded; [force] reloads it.
  Future<void> load({bool force = false}) async {
    if (_isLoading || (_loaded && !force)) return;
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      _items = await _service.list();
      _loaded = true;
    } on ApiException catch (e) {
      _error = e;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> refresh() => load(force: true);

  /// Admin only. Throws `ApiException` (e.g. a duplicate name).
  Future<Pipeline> create(String name) async {
    final created = await _service.create(name);
    _items = _sorted([..._items, created]);
    notifyListeners();
    return created;
  }

  /// Admin only. Throws `ApiException`.
  Future<Pipeline> rename(Pipeline pipeline, String name) async {
    final updated = await _service.rename(pipeline.id, name);
    _items = _sorted([for (final item in _items) item.id == updated.id ? updated : item]);
    notifyListeners();
    return updated;
  }

  /// Admin only. Throws `ApiException` (PIPELINE_IN_USE, DEFAULT_PIPELINE).
  Future<void> delete(Pipeline pipeline) async {
    await _service.delete(pipeline.id);
    _items = [for (final item in _items) if (item.id != pipeline.id) item];
    notifyListeners();
  }

  /// Default first, then by name (the server's order).
  static List<Pipeline> _sorted(List<Pipeline> items) => [...items]
    ..sort((a, b) {
      if (a.isDefault != b.isDefault) return a.isDefault ? -1 : 1;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
}
