import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:typed_data';

import 'package:PiliPlus/models/model_owner.dart';
import 'package:PiliPlus/models/user/danmaku_rule_adapter.dart';
import 'package:PiliPlus/models/user/info.dart';
import 'package:PiliPlus/mx/config/config_bus.dart';
import 'package:PiliPlus/mx/stats/watch_stats_store.dart';
import 'package:PiliPlus/mx/storage/settings_snapshot.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/accounts/account_adapter.dart';
import 'package:PiliPlus/utils/accounts/account_type_adapter.dart';
import 'package:PiliPlus/utils/accounts/cookie_jar_adapter.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/set_int_adapter.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/mx/config/default_settings.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:hive_ce/hive.dart';
import 'package:path/path.dart' as path;
import 'package:synchronized/synchronized.dart';

abstract final class GStorage {
  static late final Box<UserInfoData> userInfo;
  static late final Box<dynamic> historyWord;
  static late final Box<dynamic> localCache;
  static late final Box<dynamic> setting;
  static late final Box<dynamic> video;
  static late final Box<int> watchProgress;
  static Box<Uint8List>? reply;
  static bool _opened = false;

  static Future<void> init() async {
    Hive.init(path.join(appSupportDirPath, 'hive'));
    regAdapter();

    await Future.wait([
      // 登录用户信息
      Hive.openBox<UserInfoData>(
        'userInfo',
        compactionStrategy: (int entries, int deletedEntries) {
          return deletedEntries > 2;
        },
      ).then((res) => userInfo = res),
      // 本地缓存
      Hive.openBox(
        'localCache',
        compactionStrategy: (int entries, int deletedEntries) {
          return deletedEntries > 4;
        },
      ).then((res) => localCache = res),
      // 设置
      Hive.openBox('setting').then((res) => setting = res),
      // 搜索历史
      Hive.openBox(
        'historyWord',
        compactionStrategy: (int entries, int deletedEntries) {
          return deletedEntries > 10;
        },
      ).then((res) => historyWord = res),
      // 视频设置
      Hive.openBox('video').then((res) => video = res),
      Accounts.init(),
      Hive.openBox<int>(
        'watchProgress',
        keyComparator: _intStrDescKeyComparator,
        compactionStrategy: (entries, deletedEntries) {
          return deletedEntries > 4;
        },
      ).then((res) => watchProgress = res),
    ]);

    if (setting.isEmpty) {
      await setting.putAll(
        Map<String, dynamic>.from(defaultSettings['setting'] as Map),
      );
      if (video.isEmpty) {
        await video.putAll(
          Map<String, dynamic>.from(defaultSettings['video'] as Map),
        );
      }
    }
    _opened = true;
    await _ensureReplyBox();
  }

  static Future<void> _ensureReplyBox() async {
    if (_opened && Pref.saveReply && reply == null) {
      reply = await Hive.openBox<Uint8List>(
        'reply',
        keyComparator: _intStrDescKeyComparator,
        compactionStrategy: (entries, deletedEntries) {
          return deletedEntries > 10;
        },
      );
    }
  }

  static Future<void> putSetting(String key, Object? value) async {
    await setting.put(key, value);
    if (key == SettingBoxKey.saveReply) await _ensureReplyBox();
    MxConfigBus.instance.notifyKey(key);
  }

  static String exportAllSettings() {
    return Utils.jsonEncoder.convert({
      setting.name: setting.toMap()
        ..removeWhere((key, _) => localSettingsKeys.contains(key)),
      video.name: video.toMap(),
    });
  }

  static Future<void> importAllSettings(String data) =>
      importAllJsonSettings(jsonDecode(data));

  static final _settingsImport = Lock();

  static Future<void> importAllJsonSettings(Object? data) =>
      _settingsImport.synchronized(() async {
        final map = readSettingsBox(data, '根对象');
        final settings = readSettingsBox(map[setting.name], setting.name);
        final videoSettings = readSettingsBox(map[video.name], video.name);
        final oldSettings = setting.toMap();
        final oldVideo = video.toMap();
        for (final key in localSettingsKeys) {
          settings.remove(key);
          if (oldSettings.containsKey(key)) settings[key] = oldSettings[key];
        }
        try {
          await setting.clear();
          await setting.putAll(settings);
          await video.clear();
          await video.putAll(videoSettings);
          await _ensureReplyBox();
        } catch (_) {
          for (final (box, snapshot) in [
            (setting, oldSettings),
            (video, oldVideo),
          ]) {
            try {
              await box.clear();
              await box.putAll(snapshot);
            } catch (error, stack) {
              developer.log(
                '无法恢复设置盒 ${box.name}',
                name: 'PiliPlus.Storage',
                error: error,
                stackTrace: stack,
              );
            }
          }
          rethrow;
        }
        MxConfigBus.instance.notifyAll();
      });

  static void regAdapter() {
    Hive
      ..registerAdapter(OwnerAdapter())
      ..registerAdapter(UserInfoDataAdapter())
      ..registerAdapter(LevelInfoAdapter())
      ..registerAdapter(BiliCookieJarAdapter())
      ..registerAdapter(LoginAccountAdapter())
      ..registerAdapter(AccountTypeAdapter())
      ..registerAdapter(SetIntAdapter())
      ..registerAdapter(RuleFilterAdapter());
  }

  static Future<List<void>> compact() {
    return Future.wait([
      WatchStatsStore.instance.compact(),
      userInfo.compact(),
      historyWord.compact(),
      localCache.compact(),
      setting.compact(),
      video.compact(),
      Accounts.account.compact(),
      watchProgress.compact(),
      ?reply?.compact(),
    ]);
  }

  static Future<List<void>> close() {
    return Future.wait([
      WatchStatsStore.instance.close(),
      userInfo.close(),
      historyWord.close(),
      localCache.close(),
      setting.close(),
      video.close(),
      Accounts.account.close(),
      watchProgress.close(),
      ?reply?.close(),
    ]);
  }

  static Future<List<void>> clear() async {
    final result = await Future.wait([
      WatchStatsStore.instance.clear(),
      userInfo.clear(),
      historyWord.clear(),
      localCache.clear(),
      setting.clear(),
      video.clear(),
      Accounts.clear(),
      watchProgress.clear(),
      ?reply?.clear(),
    ]);
    MxConfigBus.instance.notifyAll();
    return result;
  }

  static int _intStrDescKeyComparator(dynamic k1, dynamic k2) {
    if (k1 is int) {
      if (k2 is int) {
        return k2.compareTo(k1);
      } else {
        return -1;
      }
    } else if (k2 is String) {
      final lenCompare = k2.length.compareTo((k1 as String).length);
      if (lenCompare == 0) {
        return k2.compareTo(k1);
      } else {
        return lenCompare;
      }
    } else {
      return 1;
    }
  }
}
