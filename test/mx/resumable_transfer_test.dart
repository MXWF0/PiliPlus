import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:PiliPlus/mx/download/resumable_transfer.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

class _Cdn implements HttpClientAdapter {
  _Cdn(this.response);
  final ResponseBody Function(RequestOptions) response;
  final ranges = <String>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    ranges.add('${options.uri.host} ${options.headers['range']}');
    return response(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody body(int status, String content, [String? range]) =>
    ResponseBody.fromString(
      content,
      status,
      headers: {
        'content-length': ['${content.length}'],
        if (range != null) 'content-range': [range],
      },
    );

void main() {
  late Directory dir;
  late File file;
  const primary = 'https://first.example/media';
  const backup = 'https://fallback.example/media';

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('mx-transfer-');
    file = await File('${dir.path}/track.m4s').writeAsString('abc');
  });
  tearDown(() => dir.delete(recursive: true));

  Future<void> download(
    _Cdn cdn, {
    List<String> urls = const [primary],
    CancelToken? token,
  }) => transferMedia(
    dio: Dio()..httpClientAdapter = cdn,
    urls: urls,
    file: file,
    cancelToken: token ?? CancelToken(),
    onProgress: null,
    retryDelay: Duration.zero,
  );

  test('403 uses the backup URL and keeps the correct resume offset', () async {
    final cdn = _Cdn(
      (request) => request.uri.host == 'first.example'
          ? body(403, '')
          : body(206, 'def', 'bytes 3-5/6'),
    );
    await download(cdn, urls: [primary, backup]);
    expect(cdn.ranges, ['first.example bytes=3-', 'fallback.example bytes=3-']);
    expect(await file.readAsString(), 'abcdef');
  });

  test('416 only confirms a file of the exact advertised size', () async {
    final invalid = _Cdn((_) => body(416, 'error', 'bytes */7'));
    await expectLater(download(invalid), throwsA(isA<DioException>()));
    expect(await file.readAsString(), 'abc');
    final exact = _Cdn((_) => body(416, 'error', 'bytes */3'));
    await download(exact);
    expect(await file.readAsString(), 'abc');
  });

  test('a truncated replacement cannot delete the old partial file', () async {
    final cdn = _Cdn(
      (_) => ResponseBody(
        Stream.value(Uint8List.fromList([120])),
        200,
        headers: {
          'content-length': ['6'],
        },
      ),
    );
    await expectLater(download(cdn), throwsA(isA<HttpException>()));
    expect(await file.readAsString(), 'abc');
    expect(await dir.list().length, 1);
    await download(_Cdn((_) => body(200, 'abcdef')));
    expect(await file.readAsString(), 'abcdef');
  });

  test('retries after short stream from last persisted byte', () async {
    var attempts = 0;
    final cdn = _Cdn(
      (_) => attempts++ == 0
          ? body(206, 'de', 'bytes 3-5/6')
          : body(206, 'f', 'bytes 5-5/6'),
    );
    await download(cdn);
    expect(cdn.ranges, ['first.example bytes=3-', 'first.example bytes=5-']);
    expect(await file.readAsString(), 'abcdef');
  });

  test('cancel interrupts backoff and preserves a partial file', () async {
    final attempted = Completer<void>();
    final token = CancelToken();
    final cdn = _Cdn((_) {
      attempted.complete();
      return body(503, '');
    });
    final task = transferMedia(
      dio: Dio()..httpClientAdapter = cdn,
      urls: [primary],
      file: file,
      cancelToken: token,
      onProgress: null,
    );
    final expectation = expectLater(task, throwsA(isA<DioException>()));
    await attempted.future;
    token.cancel();
    await expectation;
    expect(cdn.ranges, hasLength(1));
    expect(await file.readAsString(), 'abc');
  });
}
