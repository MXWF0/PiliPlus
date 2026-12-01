import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:PiliPlus/mx/storage/webdav_backup.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:webdav_client/webdav_client.dart';

class _Dav implements Client {
  final files = <String, String>{'/settings.json': 'old'};
  final operations = <String>[];
  bool interrupt = false;

  @override
  Future<void> write(
    String path,
    Uint8List data, {
    void Function(int, int)? onProgress,
    CancelToken? cancelToken,
  }) async {
    operations.add('PUT');
    files[path] = utf8.decode(data);
    if (interrupt) throw StateError('interrupted');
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
      '{"setting":{"webdavPassword":"remote","keep":false},"video":{"quality":64}}',
    );
    expect(GStorage.setting.get(SettingBoxKey.webdavPassword), 'local-only');
    expect(GStorage.setting.get('keep'), false);
    expect(GStorage.video.get('quality'), 64);
  });

  test('backup moves a completed upload and preserves the old snapshot if interrupted', () async {
    final dav = _Dav()..interrupt = true;
    await expectLater(
      replaceWebDavBackup(dav, '/settings.json', 'new'),
      throwsStateError,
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
}
