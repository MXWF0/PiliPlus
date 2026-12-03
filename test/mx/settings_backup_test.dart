import 'dart:convert';
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:PiliPlus/mx/storage/webdav_backup.dart';
import 'package:PiliPlus/pages/webdav/webdav.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webdav_client/webdav_client.dart';

class _RealHttp extends HttpOverrides {}

class _Dav implements Client {
  final files = <String, String>{'/settings.json': 'old'};
  final operations = <String>[];
  bool interrupt = false;
  Object? putFailure;
  Object? cleanupFailure;
  final timeout = DioException.receiveTimeout(
    timeout: const Duration(seconds: 1),
    requestOptions: RequestOptions(method: 'PUT'),
  );

  @override
  Future<void> write(
    String path,
    Uint8List data, {
    void Function(int, int)? onProgress,
    CancelToken? cancelToken,
  }) async {
    operations.add('PUT');
    if (putFailure case final failure?) throw failure;
    files[path] = utf8.decode(data);
    if (interrupt) throw timeout;
  }

  @override
  Future<void> rename(
    String oldPath,
    String newPath,
    bool overwrite, [
    CancelToken? cancelToken,
  ]) async {
    operations.add('MOVE');
    expect(overwrite, isTrue);
    expect(files[newPath], 'old');
    files[newPath] = files.remove(oldPath)!;
  }

  @override
  Future<void> remove(String path, [CancelToken? cancelToken]) async {
    operations.add('DELETE');
    if (cleanupFailure case final failure?) throw failure;
    files.remove(path);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late Directory directory;
  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp('mx-settings-');
    Hive.init(directory.path);
    GStorage.setting = await Hive.openBox('setting');
    GStorage.video = await Hive.openBox('video');
  });
  tearDownAll(() async {
    await Hive.close();
    await directory.delete(recursive: true);
  });

  test('snapshot excludes credentials and legacy import preserves local credentials', () async {
    await GStorage.setting.putAll({
      SettingBoxKey.webdavPassword: 'local-only',
      SettingBoxKey.webdavUsername: 'local-user',
      SettingBoxKey.blockUserID: 'local-block-id',
      SettingBoxKey.buvid: 'local-buvid',
      SettingBoxKey.downloadPath: '/local/download',
      SettingBoxKey.imageSavePath: '/local/images',
      SettingBoxKey.badCertificateCallback: false,
      'keep': true,
    });
    await GStorage.video.put('quality', 80);
    expect(jsonDecode(GStorage.exportAllSettings()), {
      'setting': {'keep': true},
      'video': {'quality': 80},
    });
    await expectLater(
      GStorage.importAllSettings('{"setting":{"keep":false},"video":[]}'),
      throwsFormatException,
    );
    expect(GStorage.setting.get('keep'), true);
    expect(GStorage.video.get('quality'), 80);
    await GStorage.importAllSettings(
      jsonEncode({
        'setting': {
          SettingBoxKey.webdavPassword: 'remote',
          SettingBoxKey.blockUserID: 'remote',
          SettingBoxKey.buvid: 'remote',
          SettingBoxKey.downloadPath: '/remote',
          SettingBoxKey.imageSavePath: '/remote',
          SettingBoxKey.badCertificateCallback: true,
          'keep': false,
        },
        'video': {'quality': 64},
      }),
    );
    expect(GStorage.setting.get(SettingBoxKey.webdavPassword), 'local-only');
    expect(GStorage.setting.get(SettingBoxKey.blockUserID), 'local-block-id');
    expect(GStorage.setting.get(SettingBoxKey.buvid), 'local-buvid');
    expect(GStorage.setting.get(SettingBoxKey.downloadPath), '/local/download');
    expect(GStorage.setting.get(SettingBoxKey.imageSavePath), '/local/images');
    expect(GStorage.setting.get(SettingBoxKey.badCertificateCallback), isFalse);
    expect(GStorage.setting.get('keep'), false);
    expect(GStorage.video.get('quality'), 64);
  });

  test(
    'an invalid root or a second-box write failure preserves both boxes',
    () async {
      final setting = GStorage.setting.toMap();
      final video = GStorage.video.toMap();
      await expectLater(
        GStorage.importAllJsonSettings([]),
        throwsFormatException,
      );
      await expectLater(
        GStorage.importAllJsonSettings({
          'setting': {'changed': true},
          'video': {'invalid': Object()},
        }),
        throwsA(isA<HiveError>()),
      );
      expect(GStorage.setting.toMap(), setting);
      expect(GStorage.video.toMap(), video);
    },
  );

  test('backup moves a completed upload and preserves the old snapshot if interrupted', () async {
    final dav = _Dav()..interrupt = true;
    await expectLater(
      replaceWebDavBackup(dav, '/settings.json', 'new'),
      throwsA(same(dav.timeout)),
    );
    expect(dav.files, {'/settings.json': 'old'});
    expect(dav.operations, ['PUT', 'DELETE']);
    dav
      ..interrupt = false
      ..operations.clear();
    await replaceWebDavBackup(dav, '/settings.json', 'new');
    expect(dav.files, {'/settings.json': 'new'});
    expect(dav.operations, ['PUT', 'MOVE']);
  });

  test(
    'WebDAV cleanup skips a rejected PUT and keeps the original error',
    () async {
      final rejected = StateError('request rejected before upload');
      final dav = _Dav()..putFailure = rejected;
      await expectLater(
        replaceWebDavBackup(dav, '/settings.json', 'new'),
        throwsA(same(rejected)),
      );
      expect(dav.operations, ['PUT']);
      final preflight = DioException.receiveTimeout(
        timeout: const Duration(seconds: 1),
        requestOptions: RequestOptions(method: 'OPTIONS'),
      );
      dav
        ..putFailure = preflight
        ..operations.clear();
      await expectLater(
        replaceWebDavBackup(dav, '/settings.json', 'new'),
        throwsA(same(preflight)),
      );
      expect(dav.operations, ['PUT']);
      dav
        ..putFailure = null
        ..interrupt = true
        ..cleanupFailure = StateError('cannot delete')
        ..operations.clear();
      await expectLater(
        replaceWebDavBackup(dav, '/settings.json', 'new'),
        throwsA(same(dav.timeout)),
      );
      expect(dav.operations, ['PUT', 'DELETE']);
      expect(dav.files['/settings.json'], 'old');
    },
  );

  testWidgets('WebDAV backup and restore share a re-entry guard', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(builder: FlutterSmartDialog.init(), home: const Scaffold()),
    );
    await tester.runAsync(() async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      await GStorage.setting.put(
        SettingBoxKey.webdavUri,
        'http://127.0.0.1:${server.port}',
      );
      final putArrived = Completer<void>();
      final releasePut = Completer<void>();
      final methods = <String>[];
      server.listen((request) async {
        methods.add(request.method);
        await request.drain<void>();
        switch (request.method) {
          case 'PUT':
            putArrived.complete();
            await releasePut.future;
            request.response.statusCode = HttpStatus.created;
          case 'MKCOL' || 'MOVE':
            request.response.statusCode = HttpStatus.created;
          case 'GET':
            request.response.write('{"setting":{},"video":{}}');
        }
        await request.response.close();
      });
      final dav = WebDav();
      await HttpOverrides.runZoned(() async {
        final backup = dav.backup();
        await putArrived.future.timeout(const Duration(seconds: 5));
        try {
          await dav.restore().timeout(const Duration(seconds: 2));
          expect(methods, isNot(contains('GET')));
        } finally {
          releasePut.complete();
        }
        await backup;
        await dav.restore();
        expect(methods.where((method) => method == 'PUT'), hasLength(1));
        expect(methods.where((method) => method == 'GET'), hasLength(1));
      }, createHttpClient: _RealHttp().createHttpClient);
    });
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
  });
}
