import 'dart:math' as math;

import 'package:PiliPlus/mx/stats/watch_stats_model.dart';
import 'package:flutter/foundation.dart';
import 'package:hive_ce/hive.dart';
import 'package:synchronized/synchronized.dart';

class WatchStatsStore {
  WatchStatsStore({
    Future<Box<dynamic>> Function()? open,
    DateTime Function()? now,
    this.detailLimit = 2000,
  }) : _open = open ?? _openLocal,
       _now = now ?? DateTime.now;

  static final instance = WatchStatsStore();
  static const boxName = 'watchStats';
  static Future<Box<dynamic>> _openLocal() => Hive.openBox(
    boxName,
    compactionStrategy: (entries, deleted) =>
        deleted >= 128 && deleted >= entries,
  );

  final Future<Box<dynamic>> Function() _open;
  final DateTime Function() _now;
  final int detailLimit;
  final revision = ValueNotifier(0);
  final _lock = Lock();
  var _clearGeneration = 0;
  int get clearGeneration => _clearGeneration;
  DateTime? _lastTrimDay;
  int _keptDetails = 0;

  Future<void> record({
    required WatchMedia media,
    required DateTime sessionStart,
    required DateTime until,
    required Duration elapsed,
    required Duration position,
    required bool Function() permitted,
  }) => _lock.synchronized(() async {
    if (!permitted() || elapsed.inMilliseconds <= 0) return;
    final box = await _open();
    if (!permitted()) return;

    final changes = <String, List<Object>>{};
    var cursor = until.subtract(elapsed);
    final cutoff = watchDay(_now(), 1 - WatchPeriod.all.days);
    if (cursor.isBefore(cutoff)) cursor = cutoff;
    while (cursor.isBefore(until)) {
      final local = cursor.toLocal();
      final date = watchDay(local);
      final dayKey = 'day:${date.millisecondsSinceEpoch}';
      final detailKey =
          'view:${sessionStart.millisecondsSinceEpoch}:${date.millisecondsSinceEpoch}:${media.id}';
      final hourRemaining =
          const Duration(hours: 1) -
          Duration(
            minutes: local.minute,
            seconds: local.second,
            milliseconds: local.millisecond,
          );
      final segmentMs = math.min(
        hourRemaining.inMilliseconds,
        until.difference(cursor).inMilliseconds,
      );
      if (segmentMs == 0) break;
      cursor = cursor.add(Duration(milliseconds: segmentMs));
      final day =
          (WatchDay.read(changes[dayKey] ?? box.get(dayKey)) ?? WatchDay(date))
            ..add(media, local.hour, segmentMs);
      changes[dayKey] = day.toValue();
      final record = WatchRecord.read(changes[detailKey] ?? box.get(detailKey));
      changes[detailKey] = WatchRecord(
        media,
        watchDay(cursor) == date
            ? cursor
            : cursor.subtract(const Duration(milliseconds: 1)),
        (record?.elapsedMs ?? 0) + segmentMs,
        position.inMilliseconds,
      ).toValue();
    }
    if (changes.isEmpty) return;
    final newDetails = changes.keys
        .where(
          (key) => key.startsWith('view:') && !box.containsKey(key),
        )
        .length;
    await box.putAll(changes);
    _keptDetails += newDetails;
    if (permitted() &&
        (_lastTrimDay != watchDay(_now()) || _keptDetails > detailLimit)) {
      await _trim(box, cutoff);
    }
    revision.value++;
  });

  Future<void> _trim(Box<dynamic> box, DateTime cutoff) async {
    final details = <(String key, int started, int day)>[];
    final expired = <String>[];
    final oldest = cutoff.millisecondsSinceEpoch;
    for (final key in box.keys.whereType<String>()) {
      final parts = key.split(':');
      if (parts.length == 2 && parts[0] == 'day') {
        if ((int.tryParse(parts[1]) ?? 0) < oldest) expired.add(key);
      } else if (parts.length >= 4 && parts[0] == 'view') {
        final started = int.tryParse(parts[1]);
        final day = int.tryParse(parts[2]);
        if (started == null || day == null || day < oldest) {
          expired.add(key);
        } else {
          details.add((key, started, day));
        }
      }
    }
    if (details.length > detailLimit) {
      details.sort((a, b) {
        final byStart = a.$2.compareTo(b.$2);
        return byStart != 0 ? byStart : a.$3.compareTo(b.$3);
      });
      expired.addAll(
        details.take(details.length - detailLimit).map((item) => item.$1),
      );
    }
    if (expired.isNotEmpty) await box.deleteAll(expired);
    _keptDetails = math.min(details.length, detailLimit);
    _lastTrimDay = watchDay(_now());
  }

  Future<WatchSummary> summary(WatchPeriod period) =>
      _lock.synchronized(() async {
        final box = await _open();
        final today = watchDay(_now());
        final cutoff = watchDay(today, 1 - period.days);
        final days = <WatchDay>[];
        final records = <WatchRecord>[];
        for (final entry in box.toMap().entries) {
          final key = entry.key;
          if (key is! String) continue;
          if (key.startsWith('day:')) {
            if (WatchDay.read(entry.value) case final day?
                when !day.date.isBefore(cutoff) && !day.date.isAfter(today)) {
              days.add(day);
            }
          } else if (key.startsWith('view:')) {
            if (WatchRecord.read(entry.value) case final record?
                when !record.time.isBefore(cutoff) &&
                    !watchDay(record.time).isAfter(today)) {
              records.add(record);
            }
          }
        }
        days.sort((a, b) => a.date.compareTo(b.date));
        records.sort((a, b) => b.time.compareTo(a.time));
        return WatchSummary(
          today: today,
          start: period == .all ? null : cutoff,
          days: days,
          records: records,
        );
      });

  Future<void> clear() {
    _clearGeneration++;
    return _lock.synchronized(() async {
      final box = await _open();
      await box.clear();
      _keptDetails = 0;
      revision.value++;
    });
  }

  Future<void> compact() => _lock.synchronized(() async {
    if (Hive.isBoxOpen(boxName) || await Hive.boxExists(boxName)) {
      await (await _open()).compact();
    }
  });

  Future<void> close() => _lock.synchronized(() async {
    if (Hive.isBoxOpen(boxName)) await Hive.box(boxName).close();
  });
}
