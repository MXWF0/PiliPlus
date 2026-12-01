import 'package:PiliPlus/utils/storage_key.dart';

const localSettingsKeys = {
  SettingBoxKey.webdavUri,
  SettingBoxKey.webdavUsername,
  SettingBoxKey.webdavPassword,
  SettingBoxKey.webdavDirectory,
  SettingBoxKey.watchStatsEnabled,
  SettingBoxKey.showWatchStats,
};

Map<String, dynamic> readSettingsBox(Object? value, String name) {
  if (value is! Map || value.keys.any((key) => key is! String)) {
    throw FormatException('设置备份中的 $name 必须是 JSON 对象');
  }
  return Map<String, dynamic>.from(value);
}
