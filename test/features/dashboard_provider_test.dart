import 'package:app/core/api/api_exception.dart';
import 'package:app/core/utils/date_format.dart';
import 'package:app/features/dashboard/models/dashboard_stats.dart';
import 'package:app/features/dashboard/providers/dashboard_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../helpers/app_harness.dart';

void main() {
  late AppHarness h;
  late DashboardProvider provider;

  setUpAll(AppHarness.registerFallbacks);
  setUp(() {
    h = AppHarness();
    provider = DashboardProvider(h.stats, h.calls);
  });

  test('staff load skips the admin reports', () async {
    await provider.load(isAdmin: false);

    expect(provider.data!.callStats.total, 12);
    expect(provider.data!.staffStats, isNull);
    expect(provider.data!.pipelineStats, isNull);
    verifyNever(() => h.stats.staffStats(any(), any()));
  });

  test('admin load includes team and pipeline reports', () async {
    await provider.load(isAdmin: true);

    expect(provider.data!.staffStats, hasLength(1));
    expect(provider.data!.pipelineStats!.single.leadCount, 25);
  });

  test('the timeline has one bar per day, including empty days', () async {
    final today = AppDates.apiDate(AppDates.today());
    when(() => h.stats.timeline(any(), any())).thenAnswer(
      (_) async => [TimelinePoint(period: today, stats: const CallStats(total: 4, answered: 3))],
    );

    await provider.load(isAdmin: false); // default period: 7 days

    final days = provider.data!.timeline;
    expect(days, hasLength(7));
    expect(days.last.period, today);
    expect(days.last.stats.total, 4);
    expect(days.first.stats.total, 0);
  });

  test('a failed refresh keeps the earlier data and reports the error', () async {
    await provider.load(isAdmin: false);
    when(() => h.stats.totalLeads()).thenThrow(ApiException(code: ApiErrorCode.network, message: 'offline'));

    await provider.load(isAdmin: false);

    expect(provider.error?.code, ApiErrorCode.network);
    expect(provider.data!.totalLeads, 40);
    expect(provider.isLoading, isFalse);
  });
}
