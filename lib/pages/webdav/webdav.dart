import 'dart:convert';

import 'package:PiliPlus/common/constants.dart';
import 'package:PiliPlus/common/widgets/pair.dart';
import 'package:PiliPlus/mx/storage/webdav_backup.dart';
import 'package:PiliPlus/utils/device_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:webdav_client/webdav_client.dart' as webdav;

typedef _WebDavConfig = ({
  String uri,
  String username,
  String password,
  String directory,
});

class WebDav {
  _WebDavConfig? _clientConfig;
  webdav.Client? _client;
  bool _transferring = false;

  WebDav._internal();
  static final WebDav _instance = WebDav._internal();
  factory WebDav() => _instance;

  _WebDavConfig _getConfig() {
    String directory = Pref.webdavDirectory;
    if (!directory.endsWith('/')) {
      directory += '/';
    }
    return (
      uri: Pref.webdavUri,
      username: Pref.webdavUsername,
      password: Pref.webdavPassword,
      directory: '$directory${Constants.appName}',
    );
  }

  Future<webdav.Client> _connect(
    _WebDavConfig config, {
    bool force = false,
  }) async {
    final cachedClient = _client;
    if (!force && cachedClient != null && _clientConfig == config) {
      return cachedClient;
    }

    final client =
        webdav.newClient(
            config.uri,
            user: config.username,
            password: config.password,
          )
          ..setHeaders({'accept-charset': 'utf-8'})
          ..setConnectTimeout(12000)
          ..setReceiveTimeout(12000)
          ..setSendTimeout(12000);

    await client.mkdirAll(config.directory);
    _clientConfig = config;
    _client = client;
    return client;
  }

  Future<Pair<bool, String?>> init() async {
    try {
      await _connect(_getConfig(), force: true);

      return Pair(first: true, second: null);
    } catch (e) {
      return Pair(first: false, second: e.toString());
    }
  }

  String _getFileName() {
    return 'piliplus_settings_${DeviceUtils.platformName}.json';
  }

  Future<void> backup() => _transfer(backup: true);

  Future<void> restore() => _transfer(backup: false);

  Future<void> _transfer({required bool backup}) async {
    if (_transferring) {
      SmartDialog.showToast('备份或恢复正在进行');
      return;
    }
    _transferring = true;
    final operation = backup ? '备份' : '恢复';
    try {
      final config = _getConfig();
      final data = backup ? GStorage.exportAllSettings() : null;
      final webdav.Client client;
      try {
        client = await _connect(config);
      } catch (e) {
        SmartDialog.showToast('$operation失败，请检查配置: $e');
        return;
      }
      final path = '${config.directory}/${_getFileName()}';
      if (data != null) {
        await replaceWebDavBackup(client, path, data);
      } else {
        await GStorage.importAllSettings(utf8.decode(await client.read(path)));
      }
      SmartDialog.showToast('$operation成功');
    } catch (e) {
      SmartDialog.showToast('$operation失败: $e');
    } finally {
      _transferring = false;
    }
  }
}
