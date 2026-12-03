import 'dart:async';

typedef PlaybackLine = ({String video, String? audio});

List<PlaybackLine> distinctPlaybackLines(
  Iterable<PlaybackLine> lines, {
  required bool audioOnly,
}) {
  final seen = <Object>{};
  return lines
      .where((line) {
        final audio = line.audio;
        return seen.add(
          audioOnly
              ? (audio == null || audio.isEmpty ? line.video : audio)
              : line,
        );
      })
      .take(5)
      .toList();
}

enum PlaybackRecovery { software, nextLine, exhausted }

class PlaybackFailoverController {
  PlaybackFailoverController({
    required this.onRecovery,
    required this.allowSoftware,
    required this.allowLines,
    this.checkExhausted,
    this.stallTimeout = const Duration(seconds: 10),
    this.cooldown = const Duration(seconds: 8),
    Duration Function()? elapsed,
  }) : _elapsed =
           elapsed ??
           (() {
             final timer = Stopwatch()..start();
             return () => timer.elapsed;
           })();

  final Future<void> Function(PlaybackRecovery) onRecovery;
  final bool Function() allowSoftware;
  final bool Function() allowLines;
  final bool Function()? checkExhausted;
  final Duration stallTimeout;
  final Duration cooldown;
  final Duration Function() _elapsed;
  final _stalls = <Duration>[];
  Timer? _stallTimer, _retryTimer;
  Duration? _lastSwitch;
  Object? _session;
  bool _active = false;
  bool _seeking = false;
  bool _buffering = false;
  bool _busy = false;
  bool _opening = false;
  bool _exhausted = false;
  bool _retryAfterOpen = false;
  bool _softwareAfterOpen = false;
  int _generation = 0;

  bool software = false;
  int line = 0;
  int _lineCount = 0;
  bool get active => _active;

  void reset(Object? session, int lineCount) {
    if (session != _session) software = false;
    _session = session;
    ++_generation;
    line = 0;
    _lineCount = lineCount;
    _lastSwitch = null;
    _busy = _opening = _exhausted = _seeking = _buffering = _retryAfterOpen =
        false;
    _softwareAfterOpen = false;
    setActive(false);
  }

  void restart() => reset(_session, _lineCount);

  void beginOpening() => _opening = true;

  void finishOpening({required bool buffering}) {
    _opening = false;
    _buffering = buffering;
    _continueRecovery();
  }

  void setActive(bool value) {
    if (_active == value && value) return;
    _active = value;
    _cancelPending();
    if (!value) _retryAfterOpen = _softwareAfterOpen = false;
    if (value && _buffering) _startStallTimer();
  }

  void setSeeking(bool value, {bool? buffering}) {
    _seeking = value;
    _cancelPending();
    _buffering = buffering ?? _buffering;
    if (!value && _active && _buffering) _startStallTimer();
  }

  void advancing() {
    if (_buffering) return;
    _retryTimer?.cancel();
    _retryTimer = null;
  }

  void preferencesChanged() {
    _stallTimer?.cancel();
    if (_active && _buffering) _startStallTimer();
  }

  void bufferingChanged(bool value) {
    if (_buffering == value) return;
    _buffering = value;
    _stallTimer?.cancel();
    if (!value || !_active || _seeking || _busy || _opening || !allowLines()) {
      return;
    }
    final now = _elapsed();
    _stalls.removeWhere((time) => now - time >= const Duration(seconds: 30));
    _stalls.add(now);
    if (_stalls.length >= 3) {
      _requestLine();
    } else {
      _startStallTimer();
    }
  }

  void _startStallTimer() {
    _stallTimer?.cancel();
    if (_seeking || _busy || _opening || !allowLines()) return;
    _stallTimer = Timer(stallTimeout, _requestLine);
  }

  void error(String event, {bool allowCodecError = true}) {
    if (!_active || _seeking) return;
    final message = event.toLowerCase();
    final codecError =
        allowCodecError &&
        !software &&
        _codecError.hasMatch(message) &&
        allowSoftware();
    final networkError = _networkError.hasMatch(message);
    if (_busy || _opening) {
      if (codecError) {
        _softwareAfterOpen = true;
      }
      if (networkError) {
        _retryAfterOpen = true;
      }
      return;
    }
    if (codecError) {
      _retryAfterOpen |= networkError;
      software = true;
      unawaited(_recover(.software));
    } else if (networkError) {
      _requestLine();
    }
  }

  static final _codecError = RegExp(
    r'could not open codec|(?:hwdec|hardware decod|mediacodec).*(?:failed|error|initialization fail)|failed to (?:initialize|open).*hardware decod',
  );
  static final _networkError = RegExp(
    r'(?:failed to open|can not open external file) https?://|tcp: ffurl_read returned|http (?:error )?403|403 forbidden|connection timed out',
  );

  static bool handles(String event, {required bool allowCodecError}) {
    final message = event.toLowerCase();
    return _networkError.hasMatch(message) ||
        allowCodecError && _codecError.hasMatch(message);
  }

  void _requestLine() {
    if (!_active || _seeking || _busy || _opening || _exhausted) return;
    final allowSwitch = allowLines();
    if (!allowSwitch && checkExhausted?.call() != true) return;
    if (_lastSwitch case final previous?) {
      final remaining = cooldown - (_elapsed() - previous);
      if (remaining > Duration.zero) {
        _retryTimer ??= Timer(remaining, () {
          _retryTimer = null;
          _requestLine();
        });
        return;
      }
    }
    if (!allowSwitch || line + 1 >= _lineCount || line >= 4) {
      _exhausted = true;
      unawaited(_recover(.exhausted));
      return;
    }
    line++;
    _lastSwitch = _elapsed();
    unawaited(_recover(.nextLine));
  }

  Future<void> _recover(PlaybackRecovery recovery) async {
    final generation = _generation;
    _busy = true;
    _cancelPending();
    try {
      await onRecovery(recovery);
    } finally {
      if (generation == _generation) {
        _busy = false;
        _continueRecovery();
      }
    }
  }

  void _continueRecovery() {
    final softwarePending = _softwareAfterOpen;
    _softwareAfterOpen = false;
    if (softwarePending &&
        _active &&
        !_seeking &&
        !software &&
        allowSoftware()) {
      software = true;
      unawaited(_recover(.software));
    } else if (_retryAfterOpen) {
      _retryAfterOpen = false;
      _requestLine();
    } else if (_active && _buffering && !_exhausted) {
      _startStallTimer();
    }
  }

  void _cancelPending() {
    _stallTimer?.cancel();
    _retryTimer?.cancel();
    _retryTimer = null;
    _stalls.clear();
  }
}
