import 'dart:io';

import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/mx/download/download_rate_limiter.dart';
import 'package:PiliPlus/mx/download/resumable_transfer.dart';
import 'package:PiliPlus/utils/extension/string_ext.dart';
import 'package:dio/dio.dart';

abstract final class DownloadManager {
  static Future<void> transfer({
    required String url,
    required Iterable<String> backupUrls,
    required String path,
    required String trackId,
    required CancelToken token,
    required DownloadRateLimiter limiter,
    required void Function(int, int) onReceiveProgress,
  }) => transferMedia(
    dio: Request.http11Dio,
    urls: [url.http2https, ...backupUrls.map((url) => url.http2https)],
    file: File(path),
    trackId: trackId,
    cancelToken: token,
    limiter: limiter,
    onProgress: onReceiveProgress,
  );
}
