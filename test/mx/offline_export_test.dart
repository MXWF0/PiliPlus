import 'dart:async';
import 'dart:io';

import 'package:PiliPlus/mx/media/offline_export.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.example.piliplus/offline_export');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('export names strip control characters and leading dots', () {
    const format = OfflineExportFormat.audio;
    expect(
      format.fileName(' .. 题目\x7f/续集 ', '/entry'),
      matches(RegExp(r'^题目_续集-\d+\.m4a$')),
    );
    expect(
      format.fileName('.. \x7f', '/entry'),
      matches(RegExp(r'^离线媒体-\d+\.m4a$')),
    );
  });

  test(
    'export error messages give next steps without exposing native details',
    () {
      for (final (error, saving, message) in [
        (
          PlatformException(
            code: 'offline_export_cache',
            message: '/private/cache/file',
          ),
          false,
          '请重新下载',
        ),
        (
          PlatformException(
            code: 'offline_export_format',
            message: 'error -22',
          ),
          false,
          '暂不支持',
        ),
        (
          PlatformException(
            code: 'offline_export_write',
            message: '/private/export/file',
          ),
          false,
          '检查可用空间',
        ),
        (StateError('/private/gallery'), true, '系统媒体库'),
      ]) {
        final actual = offlineExportErrorMessage(error, saving: saving);
        expect(actual, contains(message));
        expect(actual, isNot(contains('/private')));
        expect(actual, isNot(contains('-22')));
      }
    },
  );

  test(
    'cancelled export preserves existing files and leaves no staging output',
    () async {
      final directory = await Directory.systemTemp.createTemp('mx-export-');
      addTearDown(() => directory.delete(recursive: true));
      final audio = await File('${directory.path}/audio.m4s')
          .writeAsString('cached');
      final destination = await File('${directory.path}/export.m4a')
          .writeAsString('previous export');
      final export = OfflineExport();
      await export.cancel();
      expect(
        await export.run(
          audio: audio,
          destination: destination,
          onProgress: (_) => fail('cancelled export reported progress'),
        ),
        isFalse,
      );
      expect(await audio.readAsString(), 'cached');
      expect(await destination.readAsString(), 'previous export');
      expect(await directory.list().length, 2);
    },
  );

  test(
    'successful native export publishes the staged file and emits completion',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'mx-export-publish-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final audio = File('${directory.path}/audio.m4s');
      final output = File('${directory.path}/audio.m4a');
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'export');
        final args = call.arguments as Map;
        expect(args['audio'], audio.absolute.path);
        expect(args['video'], isNull);
        await File(args['output'] as String)
            .writeAsString('completed container');
        return true;
      });
      final progress = <double>[];
      expect(
        await OfflineExport().run(
          audio: audio,
          destination: output,
          onProgress: progress.add,
        ),
        isTrue,
      );
      expect(await output.readAsString(), 'completed container');
      expect(progress, [1.0]);
      expect(await directory.list().length, 1);
    },
  );

  test('cancel or native failure discards staged output and preserves the previous export', () async {
    final directory = await Directory.systemTemp.createTemp(
      'mx-export-discard-',
    );
    addTearDown(() => directory.delete(recursive: true));
    final audio = File('${directory.path}/audio.m4s');
    final output = await File('${directory.path}/audio.m4a')
        .writeAsString('previous');
    final staged = Completer<void>();
    final stop = Completer<bool>();
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'cancel') {
        stop.complete(false);
        return null;
      }
      await File((call.arguments as Map)['output'] as String)
          .writeAsString('incomplete');
      staged.complete();
      return stop.future;
    });
    final export = OfflineExport();
    final running = export.run(
      audio: audio,
      destination: output,
      onProgress: (_) {},
    );
    await staged.future;
    await export.cancel();
    expect(await running, isFalse);
    expect(await output.readAsString(), 'previous');
    expect(await directory.list().length, 1);

    messenger.setMockMethodCallHandler(channel, (call) async {
      await File((call.arguments as Map)['output'] as String)
          .writeAsString('incomplete');
      throw PlatformException(code: 'offline_export_cache');
    });
    await expectLater(
      OfflineExport().run(
        audio: audio,
        destination: output,
        onProgress: (_) {},
      ),
      throwsA(
        isA<PlatformException>().having(
          (error) => error.code,
          'unwrapped native error code',
          'offline_export_cache',
        ),
      ),
    );
    expect(await output.readAsString(), 'previous');
    expect(await directory.list().length, 1);
  });
}
