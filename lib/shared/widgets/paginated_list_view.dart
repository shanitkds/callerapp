import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// A list with pull-to-refresh that loads the next page as the user nears
/// the end. Pair it with a provider using `PagedListMixin`.
class PaginatedListView extends StatelessWidget {
  const PaginatedListView({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    required this.hasMore,
    required this.isLoadingMore,
    required this.loadMoreFailed,
    required this.onLoadMore,
    required this.onRefresh,
    this.header,
    this.padding = const EdgeInsets.only(bottom: 96),
  });

  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final bool hasMore;
  final bool isLoadingMore;
  final bool loadMoreFailed;
  final VoidCallback onLoadMore;
  final RefreshCallback onRefresh;

  /// Scrolls with the list, above the first item (e.g. a result count).
  final Widget? header;

  /// The default bottom padding keeps the last item clear of a FAB.
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final showFooter = hasMore || loadMoreFailed;
    final offset = header == null ? 0 : 1;

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (notification.metrics.extentAfter < 400 && hasMore && !isLoadingMore && !loadMoreFailed) {
            onLoadMore();
          }
          return false;
        },
        child: ListView.builder(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: padding,
          itemCount: offset + itemCount + (showFooter ? 1 : 0),
          itemBuilder: (context, index) {
            if (header != null && index == 0) return header!;
            final itemIndex = index - offset;
            if (itemIndex < itemCount) return itemBuilder(context, itemIndex);
            return _Footer(failed: loadMoreFailed, onRetry: onLoadMore);
          },
        ),
      ),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer({required this.failed, required this.onRetry});

  final bool failed;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Center(
        child: failed
            ? TextButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh),
                label: const Text("Couldn't load more. Tap to retry"),
              )
            : const SizedBox(
                height: 24,
                width: 24,
                child: CircularProgressIndicator(strokeWidth: 2.5),
              ),
      ),
    );
  }
}
