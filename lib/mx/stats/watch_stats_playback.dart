import 'dart:async';

import 'package:PiliPlus/mx/stats/watch_stats_model.dart';
import 'package:PiliPlus/mx/stats/watch_stats_store.dart';

class WatchStatsPlayback {
  WatchStatsPlayback({
    required this.store,
    required this.allowed,
    required this.onError,
    DateTime Function()? now,
    Duration Function()? monotonic,
  }) : _now = now ?? DateTime.now,
       _monotonic = monotonic ?? _clock;

  static final _stopwatch = Stopwatch()..start();
  static Duration _clock() => _stopwatch.elapsed;
  static const _writeInterval = Duration(seconds: 15);

  final WatchStatsStore store;
  final bool Function() allowed;
  final void Function(Object, StackTrace) onError;
  final DateTime Function() _now;
  final Duration Function() _monotonic;
  WatchMedia Function()? _media;
  DateTime? _sessionStart;
  Duration? _started;
  bool _playing = false;
  Duration _position = Duration.zero;
  int _privacyGeneration = 0;
  int _clearGeneration = 0;

  void setSource(WatchMedia Function()? media) {
    setPlaying(false);
    _media = media;
    _sessionStart = null;
    _position = Duration.zero;
  }

  void privacyChanged({bool revoked = false}) {
    if (revoked || !allowed()) {
      _privacyGeneration++;
      _started = null;
      _sessionStart = null;
    } else if (_playing) {
      _startIfAllowed();
    }
  }

  void setPlaying(bool playing) {
    _playing = playing;
    if (playing) {
      _startIfAllowed();
    } else {
      _checkpoint(ending: true);
    }
  }

  void sample(Duration position) {
    _position = position;
    if (_playing) {
      _startIfAllowed();
      _checkpoint(ending: false);
    }
  }

  void _startIfAllowed() {
    if (_clearGeneration != store.clearGeneration) {
      _started = null;
      _sessionStart = null;
      _clearGeneration = store.clearGeneration;
    }
    if (_media != null && allowed()) {
      _sessionStart ??= _now();
      _started ??= _monotonic();
    }
  }

  void _checkpoint({required bool ending}) {
    final started = _started;
    if (started == null) return;
    if (!allowed() || _clearGeneration != store.clearGeneration) {
      _started = null;
      return;
    }
    final tick = _monotonic();
    final elapsed = tick - started;
    if (ending) _started = null;
    if (elapsed == Duration.zero || (!ending && elapsed < _writeInterval)) {
      return;
    }
    if (!ending) _started = tick;
    final privacy = _privacyGeneration;
    final clear = _clearGeneration;
    unawaited(
      store
          .record(
            media: _media!(),
            sessionStart: _sessionStart!,
            until: _now(),
            elapsed: elapsed,
            position: _position,
            permitted: () =>
                allowed() &&
                privacy == _privacyGeneration &&
                clear == store.clearGeneration,
          )
          .catchError(onError),
    );
  }
}
