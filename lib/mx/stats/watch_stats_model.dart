import 'dart:math' as math;

enum WatchKind { video, series, course, live }

enum WatchPeriod {
  week('近 7 天', 7),
  month('近 30 天', 30),
  all('全部', 180);

  const WatchPeriod(this.label, this.days);
  final String label;
  final int days;
}

DateTime watchDay(DateTime time, [int offset = 0]) {
  final local = time.toLocal();
  return DateTime(local.year, local.month, local.day + offset);
}

String watchDuration(int milliseconds) {
  final seconds = milliseconds ~/ 1000;
  if (seconds < 1) return milliseconds == 0 ? '0 秒' : '不足 1 秒';
  if (seconds < 60) return '$seconds 秒';
  final minutes = seconds ~/ 60;
  if (minutes < 60) return '$minutes 分钟';
  return '${minutes ~/ 60} 小时 ${minutes % 60} 分钟';
}

class WatchMedia {
  const WatchMedia({
    required this.id,
    required this.title,
    required this.kind,
    this.bvid = '',
    this.cover = '',
    this.creator = '',
    this.creatorId = 0,
    this.zone = '',
    this.cid = 0,
    this.episode = 0,
    this.room = 0,
    this.offline = false,
  });

  final String id, title, bvid, cover, creator, zone;
  final WatchKind kind;
  final int creatorId, cid, episode, room;
  final bool offline;

  List<Object> toValue() => [
    id,
    title,
    kind.index,
    bvid,
    cover,
    creator,
    creatorId,
    zone,
    cid,
    episode,
    room,
    offline,
  ];

  static WatchMedia? read(Object? data) => switch (data) {
    [
      String id,
      String title,
      int kind,
      String bvid,
      String cover,
      String creator,
      int creatorId,
      String zone,
      int cid,
      int episode,
      int room,
      bool offline,
    ]
        when kind >= 0 && kind < WatchKind.values.length =>
      WatchMedia(
        id: id,
        title: title,
        kind: WatchKind.values[kind],
        bvid: bvid,
        cover: cover,
        creator: creator,
        creatorId: creatorId,
        zone: zone,
        cid: cid,
        episode: episode,
        room: room,
        offline: offline,
      ),
    _ => null,
  };
}

class WatchRecord {
  const WatchRecord(this.media, this.time, this.elapsedMs, this.positionMs);

  final WatchMedia media;
  final DateTime time;
  final int elapsedMs, positionMs;

  List<Object> toValue() => [
    media.toValue(),
    time.millisecondsSinceEpoch,
    elapsedMs,
    positionMs,
  ];

  static WatchRecord? read(Object? data) {
    if (data case [final raw, int time, int elapsed, int position]
        when elapsed > 0 && time >= 0 && time < 8640000000000000) {
      if (WatchMedia.read(raw) case final media?) {
        return WatchRecord(
          media,
          DateTime.fromMillisecondsSinceEpoch(time),
          elapsed,
          position,
        );
      }
    }
    return null;
  }
}

typedef WatchRank = ({String label, int milliseconds, int id});

class WatchDay {
  WatchDay(this.date);

  final DateTime date;
  final media = <String>{};
  final hours = List<int>.filled(24, 0);
  final zones = <String, int>{};
  final creators = <int, WatchRank>{};

  int get elapsedMs => hours.fold(0, (total, time) => total + time);

  void add(WatchMedia item, int hour, int elapsed) {
    hours[hour] += elapsed;
    if (media.length < 2000) media.add(item.id);
    if (item.zone.isNotEmpty) {
      zones.update(
        item.zone,
        (total) => total + elapsed,
        ifAbsent: () => elapsed,
      );
    }
    if (item.creatorId != 0 &&
        item.creator.isNotEmpty &&
        (creators.length < 2000 || creators.containsKey(item.creatorId))) {
      creators[item.creatorId] = (
        id: item.creatorId,
        label: item.creator,
        milliseconds: (creators[item.creatorId]?.milliseconds ?? 0) + elapsed,
      );
    }
  }

  List<Object> toValue() => [
    date.millisecondsSinceEpoch,
    media.toList(),
    hours,
    zones,
    {
      for (final rank in creators.values)
        rank.id: [rank.label, rank.milliseconds],
    },
  ];

  static WatchDay? read(Object? data) {
    if (data case [int time, List ids, List hours, Map zones, Map creators]
        when hours.length == 24 && time >= 0 && time < 8640000000000000) {
      final day = WatchDay(DateTime.fromMillisecondsSinceEpoch(time));
      day.media.addAll(ids.whereType<String>());
      for (var i = 0; i < hours.length; i++) {
        if (hours[i] case final int value when value >= 0) day.hours[i] = value;
      }
      for (final entry in zones.entries) {
        if ((entry.key, entry.value) case (String name, int value)
            when value > 0) {
          day.zones[name] = value;
        }
      }
      for (final entry in creators.entries) {
        if ((entry.key, entry.value) case (int id, [String label, int value])
            when value > 0) {
          day.creators[id] = (id: id, label: label, milliseconds: value);
        }
      }
      return day;
    }
    return null;
  }
}

class WatchSummary {
  WatchSummary({
    required this.today,
    required this.days,
    required this.records,
    DateTime? start,
  }) : firstDay = start ?? (days.isEmpty ? today : days.first.date) {
    final media = <String>{};
    final zoneTotals = <String, WatchRank>{};
    final creatorTotals = <int, WatchRank>{};
    final hours = List<int>.filled(24, 0);
    for (final day in days) {
      media.addAll(day.media);
      totalMs += day.elapsedMs;
      for (var i = 0; i < hours.length; i++) {
        hours[i] += day.hours[i];
      }
      for (final entry in day.zones.entries) {
        zoneTotals.update(
          entry.key,
          (rank) => (
            id: 0,
            label: entry.key,
            milliseconds: rank.milliseconds + entry.value,
          ),
          ifAbsent: () => (id: 0, label: entry.key, milliseconds: entry.value),
        );
      }
      for (final item in day.creators.values) {
        creatorTotals.update(
          item.id,
          (rank) => (
            id: item.id,
            label: item.label,
            milliseconds: rank.milliseconds + item.milliseconds,
          ),
          ifAbsent: () => item,
        );
      }
    }
    mediaCount = media.length;
    final peak = hours.reduce((a, b) => a >= b ? a : b);
    peakHour = peak == 0 ? null : hours.indexOf(peak);
    zones = _ranked(zoneTotals.values);
    creators = _ranked(creatorTotals.values);
  }

  final DateTime today, firstDay;
  final List<WatchDay> days;
  final List<WatchRecord> records;
  late final int mediaCount;
  late final int? peakHour;
  late final List<WatchRank> zones, creators;
  int totalMs = 0;

  int get dayCount => math.max(
    1,
    DateTime.utc(today.year, today.month, today.day)
            .difference(
              DateTime.utc(firstDay.year, firstDay.month, firstDay.day),
            )
            .inDays +
        1,
  );

  int get dailyMs => totalMs ~/ dayCount;

  static List<WatchRank> _ranked(Iterable<WatchRank> items) =>
      items.toList()..sort((a, b) {
        final byTime = b.milliseconds.compareTo(a.milliseconds);
        return byTime != 0 ? byTime : a.label.compareTo(b.label);
      });
}
