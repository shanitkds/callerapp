import 'dart:async';

import 'package:app/core/api/api_exception.dart';
import 'package:app/core/api/paginated.dart';
import 'package:app/core/utils/paged_list_mixin.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

/// A list whose pages are answered by hand through completers.
class _TestList extends ChangeNotifier with PagedListMixin<String> {
  final pending = <int, Completer<Paginated<String>>>{};
  final requested = <int>[];

  @override
  Future<Paginated<String>> fetchPage(int page) {
    requested.add(page);
    final completer = Completer<Paginated<String>>();
    pending[requested.length] = completer;
    return completer.future;
  }

  void answer(int request, List<String> items, {int count = 100, bool hasMore = true}) =>
      pending[request]!.complete(Paginated(count: count, results: items, hasMore: hasMore));
}

void main() {
  test('refresh then loadMore appends the next page', () async {
    final list = _TestList();

    final first = list.refresh();
    list.answer(1, ['a', 'b']);
    await first;
    final more = list.loadMore();
    list.answer(2, ['c'], hasMore: false);
    await more;

    expect(list.items, ['a', 'b', 'c']);
    expect(list.requested, [1, 2]);
    expect(list.hasMore, isFalse);
  });

  test('a newer refresh wins over a slower older one', () async {
    final list = _TestList();

    final slow = list.refresh(); // e.g. search "r"
    final fast = list.refresh(); // then search "ra"
    list.answer(2, ['ravi']);
    await fast;
    list.answer(1, ['rahul', 'ravi', 'reena']);
    await slow;

    expect(list.items, ['ravi']);
    expect(list.isLoading, isFalse);
  });

  test('a failed first page sets the error; a failed next page offers retry', () async {
    final list = _TestList();

    final first = list.refresh();
    list.pending[1]!.completeError(ApiException(code: ApiErrorCode.network, message: 'offline'));
    await first;
    expect(list.error?.code, ApiErrorCode.network);

    final retry = list.refresh();
    list.answer(2, ['a']);
    await retry;
    final more = list.loadMore();
    list.pending[3]!.completeError(ApiException(code: ApiErrorCode.timeout, message: 'slow'));
    await more;

    expect(list.error, isNull);
    expect(list.items, ['a']);
    expect(list.loadMoreFailed, isTrue);
  });
}
