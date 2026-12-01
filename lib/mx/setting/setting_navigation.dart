import 'package:PiliPlus/models/common/setting_type.dart';
import 'package:PiliPlus/mx/design/weeko_style.dart';
import 'package:PiliPlus/mx/setting/setting_search_index.dart';
import 'package:PiliPlus/pages/about/view.dart';
import 'package:PiliPlus/pages/setting/common_setting.dart';
import 'package:PiliPlus/pages/setting/pages/fullscreen_sc.dart';
import 'package:PiliPlus/pages/webdav/view.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

Widget buildSettingSection(
  SettingType type, {
  bool showAppBar = true,
  String? highlightKey,
}) => switch (type) {
  .webdavSetting => WebDavSettingPage(
    showAppBar: showAppBar,
    highlightKey: highlightKey,
  ),
  .about => AboutPage(showAppBar: showAppBar, highlightKey: highlightKey),
  _ => CommonSetting(
    settingType: type,
    showAppBar: showAppBar,
    highlightKey: highlightKey,
  ),
};

void openSettingSection(SettingType type, {String? highlightKey}) {
  Get.to<void>(
    () => buildSettingSection(type, highlightKey: highlightKey),
    routeName: '/setting/${type.name}',
  );
}

void openSettingResult(MxSettingSearchEntry entry) {
  if (entry.route case final route?) {
    if (route == '/FullScreenSc') {
      Get.to<void>(
        () => const FullScreenSc(),
        routeName: route,
        arguments: entry.key,
      );
    } else {
      Get.toNamed<void>(route, arguments: entry.key);
    }
  } else {
    openSettingSection(entry.type, highlightKey: entry.key);
  }
}

const _shortcuts = <(SettingType, String, String, IconData)>[
  (.styleSetting, 'styleSetting:主题模式', '主题配色', Icons.palette_outlined),
  (.styleSetting, 'styleSetting:自定义背景', '自定义背景', Icons.wallpaper_outlined),
  (.videoSetting, 'videoSetting:默认画质', '默认画质', Icons.high_quality_outlined),
  (.playSetting, 'playSetting:倍速设置', '倍速设置', Icons.speed_outlined),
  (
    .extraSetting,
    SettingBoxKey.enableSponsorBlock,
    '空降助手',
    Icons.shield_outlined,
  ),
  (.about, clearCacheKey, '清除缓存', Icons.cleaning_services_outlined),
];

class MxSettingShortcuts extends StatelessWidget {
  const MxSettingShortcuts({super.key, required this.onOpen});

  final void Function(SettingType type, String key) onOpen;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      const labelSize = 13.0;
      final columns =
          constraints.maxWidth >= 336 &&
              MediaQuery.textScalerOf(context).scale(labelSize) <= 16
          ? 3
          : 2;
      final side = (constraints.maxWidth - (columns - 1) * 8) / columns;
      final colors = ColorScheme.of(context);
      return Column(
        crossAxisAlignment: .start,
        spacing: 8,
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 12),
            child: Semantics(
              header: true,
              child: Text(
                '常用设置',
                style: WeekoStyle.sectionTitle(context),
              ),
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (type, key, label, icon) in _shortcuts)
                SizedBox(
                  width: side,
                  child: WeekoCard(
                    radius: WeekoStyle.smallCardRadius,
                    child: InkWell(
                      onTap: () => onOpen(type, key),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          minHeight: WeekoStyle.minActionHeight,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 8,
                          ),
                          child: Row(
                            spacing: 6,
                            children: [
                              ExcludeSemantics(
                                child: Container(
                                  width: 24,
                                  height: 24,
                                  decoration: BoxDecoration(
                                    shape: .circle,
                                    color: WeekoStyle.accentFill(colors),
                                  ),
                                  child: Icon(
                                    icon,
                                    size: 16,
                                    color: colors.primary,
                                  ),
                                ),
                              ),
                              Flexible(
                                child: Text(
                                  label,
                                  maxLines: 2,
                                  overflow: .ellipsis,
                                  style: Theme.of(context).textTheme.labelLarge!
                                      .copyWith(fontSize: labelSize),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      );
    },
  );
}
