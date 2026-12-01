import 'package:dio/dio.dart';
import 'package:synchronized/synchronized.dart';

/// The same limiter is used by every running download and media track.
class DownloadRateLimiter {
  final _lock = Lock();
  int bytesPerSecond = 0;

  Future<void> acquire(int bytes, CancelToken token) {
    if (bytesPerSecond == 0) return Future.value();
    return _lock.synchronized(() async {
      if (token.isCancelled) throw token.cancelError!;
      final limit = bytesPerSecond;
      if (limit == 0) return;
      final duration = Duration(microseconds: (bytes * 1000000 / limit).ceil());
      await Future.any([
        Future<void>.delayed(duration),
        token.whenCancel.then<void>((error) => throw error),
      ]);
    });
  }
}
