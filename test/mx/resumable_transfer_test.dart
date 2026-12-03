import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:PiliPlus/mx/download/resumable_transfer.dart';
import 'package:PiliPlus/utils/accounts/account.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

class _Cdn implements HttpClientAdapter {
  _Cdn(this.response);
  final ResponseBody Function(RequestOptions) response;
  final ranges = <String>[];
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    ranges.add('${options.uri.host} ${options.headers['range']}');
    requests.add(options);
    return response(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody body(int status, String content, [String? range, String? etag]) =>
    ResponseBody.fromString(
      content,
      status,
      headers: {
        'content-length': ['${content.length}'],
        if (range != null) 'content-range': [range],
        if (etag != null) 'etag': [etag],
      },
    );

void main() {
  late Directory dir;
  late File file;
  late File metadata;
  const primary = 'https://first.example/media';
  const backup = 'https://fallback.example/media';

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('mx-transfer-');
    file = await File('${dir.path}/track.m4s').writeAsString('abc');
    metadata = await File('${file.path}.resume')
        .writeAsString(jsonEncode(['track-1', null, null]));
  });
  tearDown(() => dir.delete(recursive: true));

  Future<void> download(
    _Cdn cdn, {
    List<String> urls = const [primary],
    CancelToken? token,
    String trackId = 'track-1',
  }) => transferMedia(
    dio: Dio()..httpClientAdapter = cdn,
    urls: urls,
    file: file,
    trackId: trackId,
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
    for (final request in cdn.requests) {
      expect(request.headers['referer'], 'https://www.bilibili.com/');
      expect(request.headers['user-agent'], isNotEmpty);
      expect(request.extra['account'], isA<NoAccount>());
    }
  });

  test('416 only confirms a file of the exact advertised size', () async {
    final exact = _Cdn((_) => body(416, 'error', 'bytes */3'));
    await download(exact);
    expect(await file.readAsString(), 'abc');
    final invalid = _Cdn(
      (request) => request.headers['range'] == 'bytes=3-'
          ? body(416, 'error', 'bytes */7')
          : body(200, '1234567'),
    );
    await download(invalid);
    expect(invalid.ranges, [
      'first.example bytes=3-',
      'first.example bytes=0-',
    ]);
    expect(await file.readAsString(), '1234567');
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
    expect(await dir.list().length, 2);
    await download(_Cdn((_) => body(200, 'abcdef')));
    expect(await file.readAsString(), 'abcdef');
  });

  test(
    'an ignored range can replace a partial after its metadata disappeared',
    () async {
      final cdn = _Cdn((_) {
        metadata.deleteSync();
        return body(200, 'replacement');
      });
      await download(cdn);
      expect(cdn.requests, hasLength(1));
      expect(await file.readAsString(), 'replacement');
      expect(jsonDecode(await metadata.readAsString()), ['track-1', null, 11]);
    },
  );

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
      trackId: 'track-1',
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

  test('a changed track or a legacy partial starts from byte zero', () async {
    final newRepresentation = _Cdn((_) => body(200, 'new'));
    await download(newRepresentation, trackId: 'track-2');
    expect(newRepresentation.ranges, ['first.example bytes=0-']);
    expect(await file.readAsString(), 'new');
    await metadata.delete();
    final legacy = _Cdn((_) => body(200, 'verified'));
    await download(legacy, trackId: 'track-2');
    expect(legacy.ranges, ['first.example bytes=0-']);
    expect(await file.readAsString(), 'verified');
  });

  test('If-Range rejects a conflicting CDN representation', () async {
    await metadata.writeAsString(jsonEncode(['track-1', '"old"', 6]));
    final cdn = _Cdn((request) {
      if (request.headers['range'] == 'bytes=3-') {
        expect(request.headers['if-range'], '"old"');
        return body(206, 'xyz', 'bytes 3-5/6', '"new"');
      }
      expect(request.headers, isNot(contains('if-range')));
      return body(206, 'xyzxyz', 'bytes 0-5/6', '"new"');
    });
    await download(cdn);
    expect(cdn.ranges, ['first.example bytes=3-', 'first.example bytes=0-']);
    expect(await file.readAsString(), 'xyzxyz');
  });

  test('missing sources fail without issuing requests', () async {
    final cdn = _Cdn((_) => throw StateError('unexpected request'));
    await expectLater(download(cdn, urls: []), throwsArgumentError);
    expect(cdn.requests, isEmpty);
  });

  test('rejecting a response closes its underlying stream', () async {
    final cancelled = Completer<void>();
    final response = StreamController<Uint8List>(
      onCancel: cancelled.complete,
    );
    addTearDown(response.close);
    final cdn = _Cdn(
      (request) => request.uri.host == 'first.example'
          ? ResponseBody(response.stream, 206)
          : body(206, 'def', 'bytes 3-5/6'),
    );
    await download(cdn, urls: [primary, backup]);
    expect(cancelled.isCompleted, isTrue);
  });
}
