import 'dart:async';
import 'dart:io';

import 'package:PiliPlus/mx/stats/watch_stats_model.dart';
import 'package:PiliPlus/mx/stats/watch_stats_page.dart';
import 'package:PiliPlus/mx/stats/watch_stats_playback.dart';
import 'package:PiliPlus/mx/stats/watch_stats_store.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

const _featured = WatchMedia(
  id: 'BV001',
  title: '一段测试视频',
  kind: .video,
  bvid: 'BV001',
  creator: '测试 UP 主',
  creatorId: 42,
  zone: '科技',
  cid: 1234,
);

const _live = WatchMedia(
  id: 'live:2',
  title: '测试直播',
  kind: .live,
  creator: '直播 UP 主',
  creatorId: 2,
  room: 2,
  zone: '直播',
);

class _CountingStore extends WatchStatsStore {
  int summaries = 0;

  @override
  Future<WatchSummary> summary(WatchPeriod period) async {
    summaries++;
    return WatchSummary(today: DateTime(2026, 12, 2), days: [], records: []);
  }
}

void main() {
  final today = DateTime(2026, 11, 29, 21);
  late Directory temporary;
  late Box<dynamic> box;
  late WatchStatsStore store;

  setUpAll(() async {
    temporary = await Directory.systemTemp.createTemp('mx-watch-stats-');
    Hive.init(temporary.path);
    GStorage.setting = await Hive.openBox('setting');
    await Accounts.init();
    box = await Hive.openBox('watch-test');
  });

  setUp(() async {
    await box.clear();
    store = WatchStatsStore(open: () async => box, now: () => today);
  });

  tearDownAll(() async {
    await Hive.close();
    await temporary.delete(recursive: true);
  });

  Future<void> record(WatchMedia media, DateTime until, int seconds) =>
      store.record(
        media: media,
        sessionStart: until.subtract(Duration(seconds: seconds)),
        until: until,
        elapsed: Duration(seconds: seconds),
        position: const Duration(minutes: 3),
        permitted: () => true,
      );

  test(
    'clock rollback excludes future dates and always supplies one chart day',
    () async {
      final later = today.add(const Duration(days: 2));
      await record(_featured, later.toUtc(), 60);
      final summary = await store.summary(.all);
      expect(summary.days, isEmpty);
      expect(summary.records, isEmpty);
      expect(summary.dayCount, 1);
      expect(summary.dailyMs, 0);
      expect(watchDay(later.toUtc()), watchDay(later));
      expect(
        WatchSummary(
          today: today,
          start: later,
          days: [],
          records: [],
        ).dayCount,
        1,
      );
    },
  );

  testWidgets('covered stats coalesce revisions until the page is current', (
    tester,
  ) async {
    final store = _CountingStore();
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigator,
        home: WatchStatsPage(store: store),
      ),
    );
    await tester.pumpAndSettle();
    expect(store.summaries, 1);
    unawaited(
      navigator.currentState!.push<void>(
        MaterialPageRoute(builder: (_) => const Scaffold(body: Text('cover'))),
      ),
    );
    await tester.pumpAndSettle();
    for (var i = 0; i < 4; i++) {
      store.revision.value++;
      await tester.pump();
    }
    expect(store.summaries, 1);
    navigator.currentState!.pop();
    await tester.pumpAndSettle();
    expect(store.summaries, 2);
  });

  test(
    'cumulates playback over 15 second checkpoints and flushes on pause',
    () async {
      var ticks = Duration.zero;
      final tracker =
          WatchStatsPlayback(
              store: store,
              allowed: () => true,
              onError: Error.throwWithStackTrace,
              now: () => today.add(ticks),
              monotonic: () => ticks,
            )
            ..setSource(() => _featured)
            ..setPlaying(true);
      ticks = const Duration(seconds: 14);
      tracker.sample(const Duration(seconds: 10));
      expect((await store.summary(.week)).totalMs, 0);
      ticks = const Duration(seconds: 15);
      tracker.sample(const Duration(seconds: 11));
      expect((await store.summary(.week)).totalMs, 15000);
      ticks = const Duration(seconds: 21);
      tracker.setPlaying(false);
      ticks = const Duration(seconds: 50);
      tracker.sample(const Duration(seconds: 13));
      final summary = await store.summary(.week);
      expect(summary.totalMs, 21000);
      expect(summary.records.single.positionMs, 11000);
      expect(summary.mediaCount, 1);
    },
  );

  test(
    'privacy discards pending writes and prevents accumulation while blocked',
    () async {
      final opening = Completer<Box<dynamic>>();
      store = WatchStatsStore(open: () => opening.future, now: () => today);
      var enabled = true;
      var anonymous = false;
      var ticks = Duration.zero;
      final tracker =
          WatchStatsPlayback(
              store: store,
              allowed: () => enabled && !anonymous,
              onError: Error.throwWithStackTrace,
              now: () => today.add(ticks),
              monotonic: () => ticks,
            )
            ..setSource(() => _featured)
            ..setPlaying(true);
      ticks = const Duration(seconds: 20);
      tracker.sample(ticks);
      await Future<void>.delayed(Duration.zero);
      anonymous = true;
      tracker.privacyChanged(revoked: true);
      ticks = const Duration(seconds: 70);
      tracker.sample(ticks);
      anonymous = false;
      tracker.privacyChanged();
      opening.complete(box);
      expect((await store.summary(.week)).totalMs, 0);

      ticks = const Duration(seconds: 90);
      enabled = false;
      tracker
        ..privacyChanged()
        ..setPlaying(false);
      expect((await store.summary(.week)).totalMs, 0);
      expect(box.isEmpty, isTrue);

      enabled = true;
      tracker
        ..privacyChanged()
        ..setPlaying(true);
      ticks = const Duration(seconds: 96);
      tracker.setSource(null);
      expect((await store.summary(.week)).totalMs, 6000);
    },
  );

  test('date windows, ranking and compaction preserve daily totals', () async {
    store = WatchStatsStore(
      open: () async => box,
      now: () => today,
      detailLimit: 2,
    );
    await record(_live, today.subtract(const Duration(days: 187)), 90);
    await record(_live, today.subtract(const Duration(days: 35)), 40);
    await record(_featured, today.subtract(const Duration(days: 9)), 60);
    await record(_featured, today, 120);
    await box.put('view:invalid', const ['bad data']);

    final week = await store.summary(.week);
    expect(week.totalMs, 120000);
    expect(week.mediaCount, 1);
    expect(week.peakHour, 20);
    expect(week.dayCount, 7);
    final month = await store.summary(.month);
    expect(month.totalMs, 180000);
    expect(month.mediaCount, 1);
    final all = await store.summary(.all);
    expect(all.totalMs, 220000);
    expect(all.records, hasLength(2));
    expect(all.creators.map((entry) => entry.id), [42, 2]);
    expect(all.zones.map((entry) => entry.label), ['科技', '直播']);
    expect(all.dayCount, 36);
    await store.clear();
    expect(box.isEmpty, isTrue);
  });

  test(
    'a session crossing midnight is grouped on both calendar days',
    () async {
      await record(_featured, DateTime(2026, 11, 29, 0, 0, 5), 10);
      final summary = await store.summary(.week);
      expect(summary.days.map((day) => day.elapsedMs), [5000, 5000]);
      expect(summary.records.map((entry) => entry.time.day), [29, 28]);
    },
  );

  test('history cap compares session timestamps numerically', () async {
    store = WatchStatsStore(
      open: () async => box,
      now: () => today,
      detailLimit: 2,
    );
    final day = watchDay(today).millisecondsSinceEpoch;
    final earlier = 'view:9:$day:a';
    final later = 'view:10:$day:b';
    final value = WatchRecord(_featured, today, 1000, 0).toValue();
    await box.putAll({earlier: value, later: value});
    await record(_live, today, 60);
    expect(box.containsKey(earlier), isFalse);
    expect(box.containsKey(later), isTrue);
  });

  testWidgets(
    'offline history can resume online before downloads are registered',
    (
      tester,
    ) async {
      const offline = WatchMedia(
        id: 'BV1P3T765ES3',
        bvid: 'BV1P3T765ES3',
        cid: 123,
        title: '离线播放记录',
        kind: .video,
        offline: true,
      );
      addTearDown(Get.reset);
      await tester.runAsync(() => record(offline, today, 120));
      await tester.pumpWidget(
        GetMaterialApp(
          home: WatchStatsPage(store: store),
          getPages: [
            GetPage(
              name: '/videoV',
              page: () =>
                  Scaffold(body: Text('播放位置 ${Get.arguments['progress']}')),
            ),
          ],
        ),
      );
      await tester.runAsync(() => store.summary(.week));
      await tester.pumpAndSettle();
      final item = find.text(offline.title);
      await tester.scrollUntilVisible(
        item,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(item);
      await tester.pumpAndSettle();
      expect(find.text('播放位置 180000'), findsOneWidget);
    },
  );

  testWidgets('stats page renders periods, charts and clear confirmation', (
    tester,
  ) async {
    await tester.runAsync(() => record(_featured, today, 120));
    await tester.runAsync(
      () => record(_live, today.subtract(const Duration(days: 18)), 60),
    );
    await tester.pumpWidget(MaterialApp(home: WatchStatsPage(store: store)));
    await tester.runAsync(() => store.summary(.week));
    await tester.pumpAndSettle();
    expect(find.text('观影统计'), findsOneWidget);
    expect(find.text('观看概览'), findsOneWidget);
    expect(find.byType(BarChart), findsOneWidget);
    expect(
      tester.widget<BarChart>(find.byType(BarChart)).data.barGroups,
      hasLength(7),
    );
    await tester.tap(find.text(WatchPeriod.all.label));
    await tester.runAsync(() => store.summary(.all));
    await tester.pumpAndSettle();
    expect(
      tester.widget<BarChart>(find.byType(BarChart)).data.barGroups,
      hasLength(19),
    );
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -480));
    await tester.pumpAndSettle();
    expect(find.byType(PieChart), findsOneWidget);
    await tester.tap(find.byTooltip('清空本地统计'));
    await tester.pumpAndSettle();
    expect(find.text('清空本地观影统计？'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.text('清空本地观影统计？'), findsNothing);
  });
}
