import 'dart:async';
import 'dart:io';

import 'package:PiliPlus/grpc/bilibili/community/service/dm/v1.pb.dart'
    show DanmakuElem, DmSegMobileReply, DmSegMobileReq;
import 'package:PiliPlus/grpc/grpc_req.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/models_new/download/bili_download_entry_info.dart';
import 'package:PiliPlus/mx/download/download_progress.dart';
import 'package:PiliPlus/mx/download/download_rate_limiter.dart';
import 'package:PiliPlus/mx/download/download_settings.dart';
import 'package:PiliPlus/mx/download/task_pool.dart';
import 'package:PiliPlus/mx/media/offline_export.dart';
import 'package:PiliPlus/services/download/download_service.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _flushTasks() => Future<void>.delayed(Duration.zero);

class _Stopwatch extends Fake implements Stopwatch {
  @override
  int elapsedMicroseconds = 0;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    GStorage.setting = await Hive.openBox('download', bytes: Uint8List(0));
  });
  tearDownAll(Hive.close);
  test('CID pool starts two unique jobs and isolates errors', () async {
    final launches = <int>[];
    final failures = <int>[];
    final pool = DownloadTaskPool(
      2,
      onChanged: () {},
      onError: (cid, _, _) => failures.add(cid),
    );
    final first = Completer<void>();
    final second = Completer<void>();
    Future<void> run(int cid, Future<void> until) async {
      launches.add(cid);
      await until;
    }

    pool
      ..enqueue(10, (_) => run(10, first.future))
      ..enqueue(10, (_) => run(10, Future.value()))
      ..enqueue(20, (_) => run(20, second.future))
      ..enqueue(30, (_) => run(30, Future.value()));
    await _flushTasks();
    expect(launches, [10, 20]);
    first.completeError(StateError('first failed'));
    await _flushTasks();
    expect(failures, [10]);
    expect(launches, [10, 20, 30]);
    expect(pool.active, [20]);
    second.complete();
    await _flushTasks();
    expect(pool.scheduled, isEmpty);
  });

  test('Wi-Fi loss pauses every active job and reconnect only resumes scheduled jobs', () async {
    final starts = <int>[];
    final cancelled = <int>[];
    final pool = DownloadTaskPool(
      2,
      onChanged: () {},
      onError: (_, error, _) => fail('$error'),
    );
    Future<void> run(int cid, CancelToken token) async {
      starts.add(cid);
      await token.whenCancel;
      cancelled.add(cid);
    }

    pool
      ..enqueue(1, (token) => run(1, token))
      ..enqueue(2, (token) => run(2, token));
    await _flushTasks();
    pool.allowed = false;
    await _flushTasks();
    expect(cancelled, [1, 2]);
    expect(pool.scheduled, [1, 2]);
    await pool.remove(1);
    pool.allowed = true;
    await _flushTasks();
    expect(starts, [1, 2, 2]);
    await pool.remove(2);
    expect(pool.active, isEmpty);
  });

  testWidgets(
    'concurrent media reservations share a rate and credit elapsed I/O time',
    (tester) async {
      final clock = _Stopwatch();
      final limiter = DownloadRateLimiter(clock: clock)..bytesPerSecond = 100;
      final first = CancelToken();
      final second = CancelToken();
      var completed = false;
      final cancelled = expectLater(
        limiter.acquire(100, first),
        throwsA(isA<DioException>()),
      );
      final queued = limiter.acquire(50, second).then((_) => completed = true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(completed, isFalse);
      first.cancel();
      await tester.pump();
      await cancelled;
      await tester.pump(const Duration(milliseconds: 1249));
      expect(completed, isFalse);
      await tester.pump(const Duration(milliseconds: 1));
      await queued;
      expect(completed, isTrue);
      clock.elapsedMicroseconds = 2000000;
      await limiter.acquire(50, second);
    },
  );

  testWidgets('failed, invalidated and cooling notifications can retry', (
    tester,
  ) async {
    const channel = MethodChannel('com.example.piliplus/download_progress');
    final messenger = tester.binding.defaultBinaryMessenger;
    final progress = MxDownloadProgress(isAndroid: true);
    addTearDown(progress.dispose);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    var calls = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.arguments, [1, 20]);
      return switch (++calls) {
        1 => throw PlatformException(code: 'download_service_unavailable'),
        2 => false,
        _ => true,
      };
    });
    await progress.update(1, 20);
    await progress.update(1, 20);
    await progress.update(1, 20);
    await progress.update(1, 20);
    expect(calls, 3);

    await messenger.handlePlatformMessage(
      channel.name,
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall('invalidated'),
      ),
      (_) {},
    );
    await progress.update(1, 20);
    expect(calls, 4);
  });

  test(
    'unknown duration downloads the first danmaku segment with its token',
    () async {
      final dir = await Directory.systemTemp.createTemp('mx-danmaku-');
      addTearDown(() => dir.delete(recursive: true));
      final service = DownloadService();
      final token = CancelToken();
      final entry = BiliDownloadEntryInfo(
        isCompleted: false,
        totalBytes: 0,
        downloadedBytes: 0,
        title: 'test',
        cover: '',
        preferedVideoQuality: 64,
        guessedTotalBytes: 0,
        totalTimeMilli: 0,
        danmakuCount: 1,
        avid: 1,
        bvid: 'test',
        source: SourceInfo(avId: 1, cid: 2),
      )..entryDirPath = dir.path;
      Request();
      var requests = 0;
      final interceptor = InterceptorsWrapper(
        onRequest: (options, handler) {
          requests++;
          expect(options.cancelToken, same(token));
          final payload = options.data as Uint8List;
          final request = DmSegMobileReq.fromBuffer(
            GrpcReq.decompressProtobuf(payload),
          );
          expect(request.segmentIndex.toInt(), 1);
          final reply = DmSegMobileReply(elems: [DanmakuElem(content: 'test')]);
          handler.resolve(
            Response(
              requestOptions: options,
              data: GrpcReq.compressProtobuf(reply.writeToBuffer()),
              headers: Headers.fromMap({
                'Grpc-Status': ['0'],
              }),
            ),
          );
        },
      );
      Request.dio.interceptors.insert(0, interceptor);
      addTearDown(() => Request.dio.interceptors.remove(interceptor));
      expect(await service.downloadDanmaku(entry: entry, token: token), isTrue);
      final data = await File('${dir.path}/${PathUtils.danmakuName}')
          .readAsBytes();
      expect(DmSegMobileReply.fromBuffer(data).elems.single.content, 'test');
      token.cancel();
      expect(
        await service.downloadDanmaku(
          entry: entry,
          isUpdate: true,
          token: token,
        ),
        isFalse,
      );
      expect(requests, 1);
    },
  );

  test('export distinguishes AV1, FLAC and ordinary write errors', () {
    expect(
      offlineExportErrorMessage(
        PlatformException(code: 'offline_export_av1'),
        saving: false,
      ),
      allOf(contains('AV1'), contains('H.264')),
    );
    expect(
      offlineExportErrorMessage(
        PlatformException(code: 'offline_export_flac'),
        saving: false,
      ),
      allOf(contains('FLAC'), contains('AAC')),
    );
    expect(
      offlineExportErrorMessage(
        PlatformException(code: 'offline_export_flac'),
        saving: true,
      ),
      contains('系统媒体库'),
    );
  });

  testWidgets(
    'download settings preserve defaults and save speed and task count',
    (tester) async {
      await GStorage.setting.put(SettingBoxKey.downloadConcurrency, 3);
      expect(Pref.downloadRateLimit, 0);
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: DownloadSettingsPanel())),
      );
      await tester.tap(find.text('5 MB/s'));
      await tester.pumpAndSettle();
      expect(Pref.downloadRateLimit, 5);
      await tester.tap(find.byTooltip('恢复为 2 个任务'));
      await tester.pumpAndSettle();
      expect(Pref.downloadConcurrency, 2);
    },
  );
}
