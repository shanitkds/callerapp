/// One page of a DRF paginated list: `{count, next, previous, results}`.
class Paginated<T> {
  const Paginated({required this.count, required this.results, this.hasMore = false});

  factory Paginated.fromJson(
    Map<String, dynamic> json,
    T Function(Map<String, dynamic> item) fromItem,
  ) {
    return Paginated(
      count: json['count'] as int,
      hasMore: json['next'] != null,
      results: (json['results'] as List)
          .map((item) => fromItem(item as Map<String, dynamic>))
          .toList(),
    );
  }

  /// Total matching items on the server, across all pages.
  final int count;
  final List<T> results;
  final bool hasMore;
}
