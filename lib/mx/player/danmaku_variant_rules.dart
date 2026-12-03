import 'package:PiliPlus/mx/player/danmaku_smart_filter.dart';
import 'package:PiliPlus/mx/config/config_bus.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:material_ui/material_ui.dart';

abstract final class DanmakuVariantRules {
  static int _revision = -1;
  static Set<String> _rules = const {};
  static Set<String> get current {
    final revision = MxConfigBus.instance.revision(.player).value;
    if (revision != _revision) {
      _revision = revision;
      _rules = Pref.danmakuVariantRules.toSet();
    }
    return _rules;
  }

  static bool matches(String text, Set<String> rules) =>
      rules.isNotEmpty && rules.contains(DanmakuSmartFilter.normalize(text));

  static Future<void> block(String text) {
    final key = DanmakuSmartFilter.normalize(text);
    final rules = Pref.danmakuVariantRules.toSet();
    if (key.isEmpty || !rules.add(key)) return Future.value();
    return GStorage.setting.put(
      SettingBoxKey.danmakuVariantRules,
      rules.toList(),
    );
  }

  static void edit(BuildContext context) {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (context) => Scaffold(
          appBar: AppBar(title: const Text('同类弹幕屏蔽')),
          body: StatefulBuilder(
            builder: (context, refresh) {
              final rules = Pref.danmakuVariantRules;
              if (rules.isEmpty) {
                return const Center(child: Text('可在视频中点按弹幕添加规则'));
              }
              return ListView(
                children: [
                  for (final rule in rules)
                    ListTile(
                      title: Text(rule),
                      trailing: IconButton(
                        tooltip: '移除规则',
                        icon: const Icon(Icons.close),
                        onPressed: () async {
                          await GStorage.setting.put(
                            SettingBoxKey.danmakuVariantRules,
                            Pref.danmakuVariantRules
                                .where((item) => item != rule)
                                .toList(),
                          );
                          if (context.mounted) refresh(() {});
                        },
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
