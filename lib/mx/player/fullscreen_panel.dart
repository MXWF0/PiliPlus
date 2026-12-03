import 'package:PiliPlus/common/widgets/advanced_materials.dart';
import 'package:PiliPlus/mx/config/config_bus.dart';
import 'package:PiliPlus/mx/design/weeko_style.dart';
import 'package:PiliPlus/mx/player/fullscreen_panel_config.dart';
import 'package:PiliPlus/plugin/pl_player/widgets/player_hint_surface.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:material_ui/material_ui.dart';

void showFullscreenPanel(BuildContext context, {bool inPlayer = false}) {
  const panel = FullscreenPanelEditor();
  if (inPlayer) {
    PageUtils.showVideoBottomSheet(
      context,
      child: Builder(
        builder: (context) => Theme(
          data: AdvancedMaterials.playerTheme(
            Theme.of(context),
            enabled: AdvancedMaterials.isEnabled(context),
          ),
          child: panel,
        ),
      ),
    );
  } else {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      constraints: BoxConstraints(
        maxWidth: 560,
        maxHeight: MediaQuery.sizeOf(context).height * .85,
      ),
      builder: (_) => panel,
    );
  }
}

class FullscreenPanelEditor extends StatelessWidget {
  const FullscreenPanelEditor({super.key});

  @override
  Widget build(BuildContext context) => WeekoSheetSurface(
    child: Column(
      children: [
        WeekoSheetHeader(
          title: '全屏控件',
          trailing: IconButton(
            tooltip: '关闭',
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close, size: 20),
          ),
        ),
        Expanded(
          child: ListenableBuilder(
            listenable: MxConfigBus.instance.revision(.player),
            builder: (context, _) {
              final bottom = FullscreenPanelConfig.bottom;
              final quick = FullscreenPanelConfig.quick;
              return ListView(
                padding: const EdgeInsets.all(WeekoStyle.pageInset),
                children: [
                  _section(
                    '底栏左侧',
                    bottom,
                    fullscreenLeftControls,
                    SettingBoxKey.fullscreenBottomControls,
                    (value) => value.label,
                  ),
                  const SizedBox(height: WeekoStyle.sectionSpacing),
                  _section(
                    '底栏右侧',
                    bottom,
                    fullscreenRightControls,
                    SettingBoxKey.fullscreenBottomControls,
                    (value) => value.label,
                  ),
                  const SizedBox(height: WeekoStyle.sectionSpacing),
                  _section(
                    '更多设置中的快捷项',
                    quick,
                    FullscreenQuickAction.values.where(
                      (value) =>
                          value.supported(desktop: PlatformUtils.isDesktop),
                    ),
                    SettingBoxKey.fullscreenQuickActions,
                    (value) => value.label,
                  ),
                  const SizedBox(height: WeekoStyle.sectionSpacing),
                  TextButton.icon(
                    style: WeekoStyle.actionStyle(context),
                    onPressed: () async {
                      await GStorage.setting.deleteAll([
                        SettingBoxKey.fullscreenBottomControls,
                        SettingBoxKey.fullscreenQuickActions,
                      ]);
                      MxConfigBus.instance.notifyKey(
                        SettingBoxKey.fullscreenBottomControls,
                      );
                    },
                    icon: const Icon(Icons.restart_alt, size: 20),
                    label: const Text('恢复默认'),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    ),
  );

  Widget _section<T extends Enum>(
    String title,
    FullscreenPanelConfig<T> config,
    Iterable<T> group,
    String setting,
    String Function(T) labelFor,
  ) {
    final items = config.order(group);
    void move(int index, int target) {
      config.swap(items[index], items[target]);
      GStorage.putSetting(setting, config.encode());
    }

    return WeekoSection(
      title: title,
      child: Column(
        children: [
          for (final (index, item) in items.indexed)
            ListTile(
              minTileHeight: WeekoStyle.minActionHeight,
              title: Text(labelFor(item)),
              trailing: Row(
                mainAxisSize: .min,
                children: [
                  IconButton(
                    tooltip: '上移${labelFor(item)}',
                    onPressed: index > 0 ? () => move(index, index - 1) : null,
                    icon: const Icon(Icons.keyboard_arrow_up),
                  ),
                  IconButton(
                    tooltip: '下移${labelFor(item)}',
                    onPressed: index + 1 < items.length
                        ? () => move(index, index + 1)
                        : null,
                    icon: const Icon(Icons.keyboard_arrow_down),
                  ),
                  Semantics(
                    label: '显示${labelFor(item)}',
                    child: Switch(
                      value: config.isVisible(item),
                      onChanged: (value) {
                        config.setVisible(item, value);
                        GStorage.putSetting(setting, config.encode());
                      },
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class FullscreenSendDanmaku extends StatelessWidget {
  const FullscreenSendDanmaku({
    super.key,
    required this.available,
    required this.onTap,
  });

  final bool available;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    if (!available) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: PlayerHintSurface(
        padding: EdgeInsets.zero,
        child: InkWell(
          onTap: onTap,
          child: const SizedBox(
            height: 36,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 10),
              child: Row(
                mainAxisSize: .min,
                spacing: 3,
                children: [
                  Icon(Icons.edit_outlined, size: 13, color: Colors.white),
                  Text(
                    '发弹幕',
                    style: TextStyle(fontSize: 12, color: Colors.white),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
