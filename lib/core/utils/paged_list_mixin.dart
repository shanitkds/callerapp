import 'package:flutter/foundation.dart';

import '../api/api_exception.dart';
import '../api/paginated.dart';

/// Paging state for a provider that shows a server list (staff, leads, calls).
///
/// The provider implements [fetchPage]; screens call [refresh] and
/// [loadMore]. A newer [refresh] (e.g. a new search) discards the results of
/// any request still in flight, so out-of-order responses never mix.
mixin PagedListMixin<T> on ChangeNotifier {
  List<T> _items = [];
  int _count = 0;
  int _page = 0;
  bool _hasMore = false;
  bool _isLoading = false;
  bool _isLoadingMore = false;
  bool _loadMoreFailed = false;
  ApiException? _error;
  int _generation = 0;

  List<T> get items => List.unmodifiable(_items);
  int get count => _count;
  bool get hasMore => _hasMore;
  bool get isLoading => _isLoading;
  bool get isLoadingMore => _isLoadingMore;

  /// The last [loadMore] failed; the list footer offers a retry.
  bool get loadMoreFailed => _loadMoreFailed;

  /// The first page failed to load.
  ApiException? get error => _error;

  /// True once a load finished with no results.
  bool get isEmpty => !_isLoading && _error == null && _items.isEmpty;

  @protected
  Future<Paginated<T>> fetchPage(int page);

  /// Loads the first page again, replacing the list.
  Future<void> refresh() async {
    final generation = ++_generation;
    _isLoading = true;
    _isLoadingMore = false;
    _loadMoreFailed = false;
    _error = null;
    notifyListeners();
    try {
      final page = await fetchPage(1);
      if (generation != _generation) return;
      _items = [...page.results];
      _count = page.count;
      _page = 1;
      _hasMore = page.hasMore;
    } on ApiException catch (e) {
      if (generation != _generation) return;
      _error = e;
    } finally {
      if (generation == _generation) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  /// Appends the next page. Does nothing while another load is running.
  Future<void> loadMore() async {
    if (!_hasMore || _isLoading || _isLoadingMore) return;
    final generation = _generation;
    _isLoadingMore = true;
    _loadMoreFailed = false;
    notifyListeners();
    try {
      final page = await fetchPage(_page + 1);
      if (generation != _generation) return;
      _items.addAll(page.results);
      _count = page.count;
      _page += 1;
      _hasMore = page.hasMore;
    } on ApiException {
      if (generation != _generation) return;
      _loadMoreFailed = true;
    } finally {
      if (generation == _generation) {
        _isLoadingMore = false;
        notifyListeners();
      }
    }
  }

  /// Replaces the first item matching [test] (after an edit).
  @protected
  void replaceWhere(bool Function(T item) test, T updated) {
    final index = _items.indexWhere(test);
    if (index == -1) return;
    _items[index] = updated;
    notifyListeners();
  }

  /// Adds a newly created item at the top.
  @protected
  void insertFirst(T item) {
    _items.insert(0, item);
    _count += 1;
    notifyListeners();
  }
}
