import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:PiliPlus/http/download.dart';
import 'package:PiliPlus/mx/download/download_rate_limiter.dart';
import 'package:PiliPlus/utils/accounts/account.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show debugPrint;

/// One media track. Every CDN must serve the same representation.
Future<void> transferMedia({
  required Dio dio,
  required Iterable<String> urls,
  required File file,
  required String trackId,
  required CancelToken cancelToken,
  required void Function(int, int)? onProgress,
  DownloadRateLimiter? limiter,
  Duration retryDelay = const Duration(milliseconds: 500),
}) async {
  final sources = urls.where((url) => url.isNotEmpty).toSet().toList();
  if (sources.isEmpty) {
    throw ArgumentError.value(urls, 'urls', 'No media sources');
  }
  await file.parent.create(recursive: true);
  final metadata = File('${file.path}.resume');
  for (var round = 0; ; round++) {
    for (var index = 0; index < sources.length; index++) {
      if (cancelToken.isCancelled) throw cancelToken.cancelError!;
      try {
        await _transfer(
          dio,
          sources[index],
          file,
          metadata,
          trackId,
          cancelToken,
          onProgress,
          limiter,
        );
        return;
      } on DioException catch (error) {
        final status = error.response?.statusCode;
        final retryable = switch (error.type) {
          .connectionTimeout ||
          .sendTimeout ||
          .receiveTimeout ||
          .connectionError => true,
          .badResponse =>
            status == 403 ||
                status == 404 ||
                status == 408 ||
                status == 416 ||
                status == 429 ||
                (status != null && status >= 500),
          .unknown =>
            error.error is SocketException || error.error is HttpException,
          _ => false,
        };
        if (!retryable || (round == 2 && index == sources.length - 1)) rethrow;
      } on HttpException {
        if (round == 2 && index == sources.length - 1) rethrow;
      } on SocketException {
        if (round == 2 && index == sources.length - 1) rethrow;
      }
    }
    await Future.any([
      Future<void>.delayed(retryDelay * (1 << round)),
      cancelToken.whenCancel.then<void>((error) => throw error),
    ]);
  }
}

final _partialRange = RegExp(r'^bytes (\d+)-(\d+)/(\d+)$');
final _unsatisfiedRange = RegExp(r'^bytes \*/(\d+)$');

Future<void> _transfer(
  Dio dio,
  String url,
  File file,
  File metadata,
  String trackId,
  CancelToken token,
  void Function(int, int)? onProgress,
  DownloadRateLimiter? limiter,
) async {
  final uri = Uri.parse(url);
  var offset = file.existsSync() ? await file.length() : 0;
  String? validator;
  int? expectedSize;
  Future<void> discardPartial() async {
    if (file.existsSync()) await file.delete();
    if (metadata.existsSync()) await metadata.delete();
  }

  if (offset > 0) {
    Object? saved;
    if (metadata.existsSync()) {
      try {
        saved = jsonDecode(await metadata.readAsString());
      } on FormatException {
        // An interrupted metadata write leaves an unverified partial.
        saved = null;
      }
    }
    if (saved case [final String id, final String? tag, final int? total]
        when id == trackId) {
      validator = tag;
      expectedSize = total;
    } else {
      await discardPartial();
      offset = 0;
    }
  }

  final requestToken = CancelToken();
  final cancellation = token.whenCancel.asStream().listen(requestToken.cancel);
  StreamIterator<List<int>>? stream;
  File? staging;
  var drained = false;
  try {
    final timeout = dio.options.receiveTimeout ?? Duration.zero;
    final request = dio.get<ResponseBody>(
      url,
      options: Options(
        headers: {
          'range': 'bytes=$offset-',
          'accept-encoding': 'identity',
          'referer': DownloadHttp.referer,
          'user-agent': DownloadHttp.userAgent,
          'if-range': ?validator,
        },
        extra: {'account': const NoAccount()},
        responseType: ResponseType.stream,
        // Time only network waits, excluding paused reads while pacing/writing.
        receiveTimeout: Duration.zero,
        validateStatus: (status) =>
            status == 200 || status == 206 || status == 416,
      ),
      cancelToken: requestToken,
    );
    final response = await (timeout > Duration.zero
        ? request.timeout(timeout)
        : request);
    final body = response.data!;
    stream = StreamIterator(body.stream);
    final range = response.headers.value('content-range') ?? '';
    final etag = response.headers.value('etag');
    final responseValidator = etag != null && !etag.startsWith('W/')
        ? etag
        : response.headers.value('last-modified');
    final validatorChanged =
        validator != null &&
        responseValidator != null &&
        validator != responseValidator;

    if (response.statusCode == 416) {
      final size = int.tryParse(
        _unsatisfiedRange.firstMatch(range)?.group(1) ?? '',
      );
      if (offset > 0 &&
          size == offset &&
          (expectedSize == null || expectedSize == size) &&
          !validatorChanged) {
        onProgress?.call(offset, offset);
        return;
      }
      await discardPartial();
      throw HttpException('Unsatisfied download range: $range', uri: uri);
    }

    final append = response.statusCode == 206 && offset > 0;
    var received = append ? offset : 0;
    var total = body.contentLength;
    if (response.statusCode == 206) {
      final match = _partialRange.firstMatch(range);
      if (match == null ||
          int.parse(match[1]!) != offset ||
          int.parse(match[2]!) + 1 != int.parse(match[3]!)) {
        throw HttpException('Invalid download Content-Range: $range', uri: uri);
      }
      total = int.parse(match[3]!);
      if (append &&
          (validatorChanged ||
              (expectedSize != null && expectedSize != total))) {
        await discardPartial();
        throw HttpException(
          'Media representation changed while resuming',
          uri: uri,
        );
      }
    }

    final state = jsonEncode([
      trackId,
      responseValidator ?? (append ? validator : null),
      total >= 0 ? total : null,
    ]);
    if (!append && offset > 0) {
      // Publish an ignored-Range replacement only once it is complete.
      staging = File('${file.path}.restart');
    } else {
      await metadata.writeAsString(state, flush: true);
    }
    final destination = staging ?? file;
    final output = await destination.open(
      mode: append ? FileMode.append : FileMode.write,
    );
    try {
      onProgress?.call(received, max(total, 0));
      final progressClock = Stopwatch()..start();
      while (await (timeout > Duration.zero
          ? stream.moveNext().timeout(timeout)
          : stream.moveNext())) {
        final chunk = stream.current;
        if (token.isCancelled) throw token.cancelError!;
        if (total >= 0 && received + chunk.length > total) {
          throw HttpException('Download exceeds declared size', uri: uri);
        }
        if (limiter != null) await limiter.acquire(chunk.length, token);
        await output.writeFrom(chunk);
        received += chunk.length;
        if (progressClock.elapsedMilliseconds >= 1000) {
          progressClock.reset();
          onProgress?.call(received, max(total, 0));
        }
      }
      drained = true;
      if (token.isCancelled) throw token.cancelError!;
      if (received == 0 || (total >= 0 && received != total)) {
        throw HttpException(
          'Incomplete media download ($received/$total)',
          uri: uri,
        );
      }
    } finally {
      await output.close();
    }
    if (staging != null) {
      if (metadata.existsSync()) await metadata.delete();
      await staging.rename(file.path);
      await metadata.writeAsString(state, flush: true);
    }
    onProgress?.call(received, received);
  } on TimeoutException {
    throw DioException.receiveTimeout(
      timeout: dio.options.receiveTimeout!,
      requestOptions: requestToken.requestOptions ?? RequestOptions(path: url),
    );
  } finally {
    if (!drained) requestToken.cancel('Media response closed');
    await cancellation.cancel();
    try {
      await stream?.cancel();
    } catch (error, stack) {
      debugPrint('Media stream cancellation failed: $error\n$stack');
    }
    try {
      if (staging != null && staging.existsSync()) await staging.delete();
    } on PathNotFoundException {
      // The staging file has already been removed.
    } on FileSystemException catch (error, stack) {
      debugPrint('Media staging cleanup failed: $error\n$stack');
    }
  }
}
