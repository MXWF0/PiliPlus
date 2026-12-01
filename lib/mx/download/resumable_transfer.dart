import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:PiliPlus/mx/download/download_rate_limiter.dart';
import 'package:dio/dio.dart';

/// One media track. Every CDN must serve the same representation.
Future<void> transferMedia({
  required Dio dio,
  required Iterable<String> urls,
  required File file,
  required CancelToken cancelToken,
  required void Function(int, int)? onProgress,
  DownloadRateLimiter? limiter,
  Duration retryDelay = const Duration(milliseconds: 500),
}) async {
  await file.parent.create(recursive: true);
  final sources = urls.toSet().toList();
  for (var round = 0; ; round++) {
    for (var index = 0; index < sources.length; index++) {
      if (cancelToken.isCancelled) throw cancelToken.cancelError!;
      try {
        await _transfer(
          dio,
          sources[index],
          file,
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
  CancelToken token,
  void Function(int, int)? onProgress,
  DownloadRateLimiter? limiter,
) async {
  final uri = Uri.parse(url);
  final offset = file.existsSync() ? await file.length() : 0;
  final response = await dio.get<ResponseBody>(
    url,
    options: Options(
      headers: {'range': 'bytes=$offset-', 'accept-encoding': 'identity'},
      responseType: ResponseType.stream,
      validateStatus: (status) =>
          status == 200 || status == 206 || status == 416,
    ),
    cancelToken: token,
  );
  final body = response.data!;
  final range = response.headers.value('content-range') ?? '';
  if (response.statusCode == 416) {
    await body.stream.listen(null).cancel();
    final size = _unsatisfiedRange.firstMatch(range)?.group(1);
    if (offset > 0 && size != null && int.parse(size) == offset) {
      onProgress?.call(offset, offset);
      return;
    }
    throw DioException.badResponse(
      statusCode: 416,
      requestOptions: response.requestOptions,
      response: response,
    );
  }

  final append = response.statusCode == 206;
  final match = _partialRange.firstMatch(range);
  var received = append ? offset : 0;
  var total = body.contentLength;
  if (append) {
    if (match == null ||
        int.parse(match[1]!) != offset ||
        int.parse(match[2]!) + 1 != int.parse(match[3]!)) {
      await body.stream.listen(null).cancel();
      throw HttpException('Invalid download Content-Range: $range', uri: uri);
    }
    total = int.parse(match[3]!);
  }

  // Some CDNs ignore Range. Replace the old partial only after the new full
  // response has been written and verified.
  final restart = !append && offset > 0;
  final destination = restart ? File('${file.path}.restart') : file;
  try {
    final output = await destination.open(
      mode: append ? FileMode.append : FileMode.write,
    );
    try {
      onProgress?.call(received, max(total, 0));
      var last = 0;
      await for (final chunk in body.stream) {
        if (token.isCancelled) throw token.cancelError!;
        if (total >= 0 && received + chunk.length > total) {
          throw HttpException('Download exceeds declared size', uri: uri);
        }
        if (limiter != null) await limiter.acquire(chunk.length, token);
        await output.writeFrom(chunk);
        received += chunk.length;
        final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
        if (last != now) {
          last = now;
          onProgress?.call(received, max(total, 0));
        }
      }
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
    if (restart) await destination.rename(file.path);
    onProgress?.call(received, received);
  } finally {
    if (restart && destination.existsSync()) await destination.delete();
  }
}
