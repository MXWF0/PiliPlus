import 'dart:math' as math;

import 'package:PiliPlus/models/common/video/source_type.dart';
import 'package:PiliPlus/mx/config/config_bus.dart';
import 'package:PiliPlus/mx/design/mx_floating_island.dart';
import 'package:PiliPlus/mx/design/mx_progressive_app_bar.dart';
import 'package:PiliPlus/mx/design/weeko_style.dart';
import 'package:PiliPlus/mx/stats/watch_stats_model.dart';
import 'package:PiliPlus/mx/stats/watch_stats_store.dart';
import 'package:PiliPlus/pages/mine/controller.dart';
import 'package:PiliPlus/services/download/download_service.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:collection/collection.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

class WatchStatsPage extends StatefulWidget {
  const WatchStatsPage({super.key, this.store});
  final WatchStatsStore? store;

  @override
  State<WatchStatsPage> createState() => _WatchStatsPageState();
}

class _WatchStatsPageState extends State<WatchStatsPage> {
  late final _store = widget.store ?? WatchStatsStore.instance;
  late Future<WatchSummary> _summary;
  WatchPeriod _period = .week;
  bool _current = true;
  bool _dirty = false;

  @override
  void initState() {
    super.initState();
    _summary = _store.summary(_period);
    _store.revision.addListener(_refresh);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _current = ModalRoute.isCurrentOf(context) ?? true;
    if (_current && _dirty) {
      _dirty = false;
      _summary = _store.summary(_period);
    }
  }

  @override
  void dispose() {
    _store.revision.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (!_current) {
      _dirty = true;
      return;
    }
    final summary = _store.summary(_period);
    setState(() {
      _summary = summary;
    });
  }

  Future<void> _clear() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => WeekoDialog(
        title: const Text('清空本地观影统计？'),
        content: const Text('观看时长和时间轴记录将从这台设备移除。'),
        actions: WeekoActionRow(
          onCancel: () => Navigator.pop(context),
          onConfirm: () => Navigator.pop(context, true),
          confirmLabel: '清空',
          destructive: true,
        ),
      ),
    );
    if (confirmed != true) return;
    await _store.clear();
  }

  Future<void> _resume(WatchRecord record) async {
    final media = record.media;
    if (media.kind == .live) {
      await PageUtils.toLiveRoom(media.room);
      return;
    }
    if (media.offline && Get.isRegistered<DownloadService>()) {
      final service = Get.find<DownloadService>();
      await service.waitForInitialization;
      if (!mounted) return;
      final entry = service.downloadList.firstWhereOrNull(
        (entry) => entry.cid == media.cid,
      );
      if (entry != null) {
        await PageUtils.toVideoPage(
          aid: entry.avid,
          cid: media.cid,
          cover: entry.cover,
          title: entry.showTitle,
          progress: record.positionMs,
          isVertical: entry.pageData?.isVertical ?? false,
          extraArguments: {
            'sourceType': SourceType.file,
            'entry': entry,
            'dirPath': entry.entryDirPath,
          },
        );
        return;
      }
    }
    if (media.kind == .series && media.episode != 0) {
      await PageUtils.viewPgc(epId: media.episode, progress: record.positionMs);
    } else if (media.kind == .course && media.episode != 0) {
      await PageUtils.viewPugv(
        epId: media.episode,
        progress: record.positionMs,
      );
    } else {
      await PageUtils.toVideoPage(
        bvid: media.bvid,
        cid: media.cid,
        title: media.title,
        cover: media.cover,
        progress: record.positionMs,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    MxConfigScope.watch(context, .stats);
    final enabled = Pref.watchStatsEnabled;
    final topInset = MxProgressiveScaffold.topInsetOf(context);
    return MxProgressiveScaffold(
      title: const Text('观影统计'),
      actions: [
        Padding(
          padding: const EdgeInsetsDirectional.only(end: 12),
          child: Center(
            child: MxCapsuleIsland(
              children: [
                MxIslandAction(
                  tooltip: enabled ? '暂停记录' : '开启记录',
                  onPressed: () async {
                    await GStorage.putSetting(
                      SettingBoxKey.watchStatsEnabled,
                      !enabled,
                    );
                    if (mounted) setState(() {});
                  },
                  icon: Icon(
                    enabled
                        ? Icons.pause_circle_outline
                        : Icons.play_circle_outline,
                  ),
                ),
                MxIslandAction(
                  tooltip: '清空本地统计',
                  onPressed: _clear,
                  icon: const Icon(Icons.delete_outline),
                ),
              ],
            ),
          ),
        ),
      ],
      body: FutureBuilder<WatchSummary>(
        future: _summary,
        builder: (context, snapshot) {
          final summary = snapshot.data;
          final records = summary?.records ?? const <WatchRecord>[];
          return LayoutBuilder(
            builder: (context, constraints) {
              final inset = math.max(16.0, (constraints.maxWidth - 820) / 2);
              return CustomScrollView(
                slivers: [
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      inset,
                      topInset + 12,
                      inset,
                      8,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: Column(
                        crossAxisAlignment: .stretch,
                        spacing: 16,
                        children: [
                          Center(
                            child: SegmentedButton<WatchPeriod>(
                              showSelectedIcon: false,
                              segments: [
                                for (final period in WatchPeriod.values)
                                  ButtonSegment(
                                    value: period,
                                    label: Text(period.label),
                                  ),
                              ],
                              selected: {_period},
                              onSelectionChanged: (selection) {
                                _period = selection.single;
                                _refresh();
                              },
                            ),
                          ),
                          Obx(() {
                            final anonymous = MineController.anonymity.value;
                            return Text(
                              !enabled
                                  ? '记录已暂停 · 仅保存在这台设备'
                                  : anonymous
                                  ? '无痕模式下暂停记录'
                                  : '正在记录 · 仅保存在这台设备',
                              textAlign: .center,
                              style: TextStyle(
                                color: ColorScheme.of(context).onSurfaceVariant,
                              ),
                            );
                          }),
                          if (snapshot.hasError)
                            const WeekoCard(
                              child: ListTile(title: Text('无法读取本地统计')),
                            )
                          else if (snapshot.connectionState == .waiting &&
                              summary == null)
                            const Center(child: CircularProgressIndicator())
                          else if (summary == null || summary.totalMs == 0)
                            WeekoCard(
                              child: ListTile(
                                title: const Text('暂无观影记录'),
                                subtitle: Text(
                                  enabled
                                      ? '播放视频或直播后可查看观看时长'
                                      : '点击顶栏的开启记录按钮开始统计',
                                ),
                              ),
                            )
                          else ...[
                            _Overview(summary),
                            _DailyChart(summary),
                            if (summary.zones.isNotEmpty)
                              _ZoneChart(summary.zones),
                            if (summary.creators.isNotEmpty)
                              WeekoSection(
                                title: '最常看的 UP 主',
                                child: Column(
                                  children: [
                                    for (final item in summary.creators.take(8))
                                      ListTile(
                                        title: Text(item.label),
                                        subtitle: Text(
                                          watchDuration(item.milliseconds),
                                        ),
                                        trailing: const Icon(
                                          Icons.chevron_right,
                                        ),
                                        onTap: () => Get.toNamed(
                                          '/member?mid=${item.id}',
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            Text(
                              '时间轴回顾',
                              style: WeekoStyle.sectionTitle(context),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(inset, 0, inset, 24),
                    sliver: SliverList.builder(
                      itemCount: records.length,
                      itemBuilder: (context, index) {
                        final record = records[index];
                        final day = watchDay(record.time);
                        final showDay =
                            index == 0 ||
                            day != watchDay(records[index - 1].time);
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Column(
                            crossAxisAlignment: .stretch,
                            spacing: 8,
                            children: [
                              if (showDay)
                                Padding(
                                  padding: const EdgeInsetsDirectional.only(
                                    start: 12,
                                    top: 8,
                                  ),
                                  child: Text(
                                    DateFormat('yyyy 年 M 月 d 日').format(day),
                                  ),
                                ),
                              WeekoCard(
                                child: ListTile(
                                  title: Text(
                                    record.media.title,
                                    maxLines: 2,
                                    overflow: .ellipsis,
                                  ),
                                  subtitle: Text(
                                    [
                                      DateFormat('HH:mm').format(record.time),
                                      if (record.media.creator.isNotEmpty)
                                        record.media.creator,
                                      watchDuration(record.elapsedMs),
                                      if (record.media.offline) '离线',
                                    ].join(' · '),
                                  ),
                                  trailing: const Icon(Icons.play_arrow),
                                  onTap: () => _resume(record),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class _Overview extends StatelessWidget {
  const _Overview(this.summary);
  final WatchSummary summary;

  @override
  Widget build(BuildContext context) {
    final hour = summary.peakHour;
    return WeekoSection(
      title: '观看概览',
      child: LayoutBuilder(
        builder: (context, constraints) => Wrap(
          children: [
            for (final (label, value) in [
              ('总时长', watchDuration(summary.totalMs)),
              ('观看数', '${summary.mediaCount} 个'),
              ('日均时长', watchDuration(summary.dailyMs)),
              (
                '最常观看时段',
                hour == null
                    ? '—'
                    : '${hour.toString().padLeft(2, '0')}:00–${(hour + 1).toString().padLeft(2, '0')}:00',
              ),
            ])
              SizedBox(
                width: constraints.maxWidth / 2,
                child: ListTile(title: Text(value), subtitle: Text(label)),
              ),
          ],
        ),
      ),
    );
  }
}

class _DailyChart extends StatelessWidget {
  const _DailyChart(this.summary);
  final WatchSummary summary;

  @override
  Widget build(BuildContext context) {
    final first = summary.firstDay;
    final days = List.generate(summary.dayCount, (i) => watchDay(first, i));
    final times = {for (final day in summary.days) day.date: day.elapsedMs};
    final date = DateFormat.Md();
    final colors = ColorScheme.of(context);
    const hidden = AxisTitles(sideTitles: SideTitles(showTitles: false));
    return WeekoSection(
      title: '每日观看时长',
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          spacing: 8,
          children: [
            LayoutBuilder(
              builder: (context, limits) => SizedBox(
                height: 128,
                child: BarChart(
                  BarChartData(
                    alignment: .spaceAround,
                    gridData: const FlGridData(show: false),
                    borderData: FlBorderData(show: false),
                    titlesData: const FlTitlesData(
                      leftTitles: hidden,
                      topTitles: hidden,
                      bottomTitles: hidden,
                      rightTitles: hidden,
                    ),
                    barTouchData: BarTouchData(
                      touchTooltipData: BarTouchTooltipData(
                        fitInsideHorizontally: true,
                        fitInsideVertically: true,
                        getTooltipColor: (_) => colors.inverseSurface,
                        getTooltipItem: (group, groupIndex, rod, rodIndex) =>
                            BarTooltipItem(
                              '${date.format(days[group.x])} · ${watchDuration(times[days[group.x]] ?? 0)}',
                              TextStyle(color: colors.onInverseSurface),
                            ),
                      ),
                    ),
                    barGroups: [
                      for (final (index, day) in days.indexed)
                        BarChartGroupData(
                          x: index,
                          barRods: [
                            BarChartRodData(
                              toY: (times[day] ?? 0) / 60000,
                              width: (limits.maxWidth / days.length * .65)
                                  .clamp(1, 16),
                              color: colors.primary,
                            ),
                          ],
                        ),
                    ],
                  ),
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 180),
                ),
              ),
            ),
            Row(
              mainAxisAlignment: .spaceBetween,
              children: [
                Text(date.format(days.first)),
                Text(date.format(days.last)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ZoneChart extends StatelessWidget {
  const _ZoneChart(this.zones);
  final List<WatchRank> zones;

  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.of(context);
    final palette = [
      colors.primary,
      colors.tertiary,
      colors.secondary,
      colors.primaryContainer,
      colors.tertiaryContainer,
      colors.secondaryContainer,
    ];
    final groups = [
      ...zones.take(5),
      if (zones.length > 5)
        (
          id: 0,
          label: '其他分区',
          milliseconds: zones
              .skip(5)
              .fold<int>(
                0,
                (total, group) => total + group.milliseconds,
              ),
        ),
    ];
    return WeekoSection(
      title: '分区分布',
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            SizedBox(
              height: 132,
              child: PieChart(
                PieChartData(
                  centerSpaceRadius: 36,
                  sectionsSpace: 2,
                  sections: [
                    for (final (index, group) in groups.indexed)
                      PieChartSectionData(
                        value: group.milliseconds.toDouble(),
                        color: palette[index],
                        radius: 21,
                        showTitle: false,
                      ),
                  ],
                ),
                duration: Duration.zero,
              ),
            ),
            for (final (index, group) in groups.indexed)
              ListTile(
                dense: true,
                leading: Icon(Icons.circle, size: 12, color: palette[index]),
                title: Text(group.label),
                trailing: Text(watchDuration(group.milliseconds)),
              ),
          ],
        ),
      ),
    );
  }
}
