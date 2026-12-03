import 'dart:math' as math;

import 'package:dio/dio.dart';

/// The same limiter is used by every running download and media track.
class DownloadRateLimiter {
  DownloadRateLimiter({Stopwatch? clock})
    : _clock = clock ?? (Stopwatch()..start());

  final Stopwatch _clock;
  int _next = 0;
  int _bytesPerSecond = 0;
  int get bytesPerSecond => _bytesPerSecond;
  set bytesPerSecond(int value) {
    if (_bytesPerSecond == value) return;
    _bytesPerSecond = value;
    _next = _clock.elapsedMicroseconds;
  }

  Future<void> acquire(int bytes, CancelToken token) async {
    if (token.isCancelled) throw token.cancelError!;
    final limit = bytesPerSecond;
    if (limit == 0) return;
    final now = _clock.elapsedMicroseconds;
    // Credit up to one second of work while the network/disk is busy.
    final start = math.max(_next, now - Duration.microsecondsPerSecond);
    final end = start + (bytes * Duration.microsecondsPerSecond / limit).ceil();
    _next = end;
    if (end <= now) return;
    try {
      await Future.any([
        Future<void>.delayed(Duration(microseconds: end - now)),
        token.whenCancel.then<void>((error) => throw error),
      ]);
    } on DioException {
      if (_next == end) _next = math.max(now, start);
      rethrow;
    }
  }
}
