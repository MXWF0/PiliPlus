import 'dart:async';

typedef PlaybackLine = ({String video, String? audio});

enum PlaybackRecovery { software, nextLine, exhausted }

class PlaybackFailoverController {
  PlaybackFailoverController({
    required this.onRecovery,
    required this.allowSoftware,
    required this.allowLines,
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
  bool _exhausted = false;
  bool _retryAfterOpen = false;
  bool _softwareAfterOpen = false;
  int _generation = 0;

  bool software = false;
  int line = 0;
  int _lineCount = 0;
  bool get active => _active;

  void reset(Object session, int lineCount) {
    if (session != _session) software = false;
    _session = session;
    ++_generation;
    line = 0;
    _lineCount = lineCount;
    _lastSwitch = null;
    _busy = _exhausted = _seeking = _buffering = _retryAfterOpen = false;
    _softwareAfterOpen = false;
    setActive(false);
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
    if (!value || !_active || _seeking || _busy || !allowLines()) return;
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
    if (_seeking || _busy || !allowLines()) return;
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
    if (_busy) {
      if (codecError) {
        _softwareAfterOpen = true;
      } else if (_networkError.hasMatch(message)) {
        _retryAfterOpen = true;
      }
      return;
    }
    if (codecError) {
      software = true;
      unawaited(_recover(.software));
    } else if (_networkError.hasMatch(message)) {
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
    if (!_active || _seeking || _busy || _exhausted || !allowLines()) return;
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
    if (line + 1 >= _lineCount || line >= 4) {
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
        final softwarePending = _softwareAfterOpen;
        final retryPending = _retryAfterOpen;
        _softwareAfterOpen = _retryAfterOpen = false;
        if (softwarePending &&
            _active &&
            !_seeking &&
            !software &&
            allowSoftware()) {
          software = true;
          unawaited(_recover(.software));
        } else if (retryPending) {
          _requestLine();
        } else if (_active && _buffering && !_exhausted) {
          _startStallTimer();
        }
      }
    }
  }

  void _cancelPending() {
    _stallTimer?.cancel();
    _retryTimer?.cancel();
    _retryTimer = null;
    _stalls.clear();
  }
}
