import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/mx/display/display_options.dart';

const localSettingsKeys = {
  SettingBoxKey.webdavUri,
  SettingBoxKey.webdavUsername,
  SettingBoxKey.webdavPassword,
  SettingBoxKey.webdavDirectory,
  SettingBoxKey.watchStatsEnabled,
  SettingBoxKey.showWatchStats,
  SettingBoxKey.blockUserID,
  SettingBoxKey.buvid,
  SettingBoxKey.downloadPath,
  SettingBoxKey.imageSavePath,
  SettingBoxKey.badCertificateCallback,
};

Map<String, dynamic> readSettingsBox(Object? value, String name) {
  if (value is! Map || value.keys.any((key) => key is! String)) {
    throw FormatException('设置备份中的 $name 必须是 JSON 对象');
  }
  if (name == 'setting') {
    for (final entry in value.entries) {
      final valid = switch (entry.key) {
        SettingBoxKey.nextEpisodePrefetch ||
        SettingBoxKey.autoLiveCatchUp ||
        SettingBoxKey.adaptiveVideoRefresh => entry.value is bool,
        SettingBoxKey.danmakuVariantRules => switch (entry.value) {
          final List rules => rules.every((rule) => rule is String),
          _ => false,
        },
        SettingBoxKey.hdrPreset => switch (entry.value) {
          final int index => index >= 0 && index < HdrPreset.values.length,
          _ => false,
        },
        _ => true,
      };
      if (!valid) throw FormatException('设置备份中的 ${entry.key} 值无效');
    }
  }
  return Map<String, dynamic>.from(value);
}
