import 'package:PiliPlus/mx/config/config_bus.dart';
import 'package:PiliPlus/mx/design/weeko_style.dart';
import 'package:PiliPlus/pages/setting/widgets/switch_item.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:material_ui/material_ui.dart';

void showDownloadSettings(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    constraints: BoxConstraints(
      maxWidth: 520,
      maxHeight: MediaQuery.sizeOf(context).height * .8,
    ),
    builder: (_) => const WeekoSheetSurface(
      expand: false,
      child: DownloadSettingsPanel(),
    ),
  );
}

class DownloadSettingsPanel extends StatefulWidget {
  const DownloadSettingsPanel({super.key});

  @override
  State<DownloadSettingsPanel> createState() => _DownloadSettingsPanelState();
}

class _DownloadSettingsPanelState extends State<DownloadSettingsPanel> {
  int? _concurrencyDraft;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: MxConfigBus.instance.revision(.downloads),
    builder: (context, _) {
      final concurrency = _concurrencyDraft ?? Pref.downloadConcurrency;
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          crossAxisAlignment: .stretch,
          spacing: 12,
          children: [
            const WeekoSheetHeader(title: '下载策略'),
            WeekoCard(
              child: Column(
                children: [
                  if (PlatformUtils.isMobile)
                    const SetSwitchItem(
                      title: '仅 Wi-Fi 下载',
                      subtitle: '切换到移动网络时暂停，连接 Wi-Fi 后继续',
                      setKey: SettingBoxKey.downloadWifiOnly,
                    ),
                  WeekoSliderTile(
                    label: '同时下载任务数',
                    valueText: '$concurrency',
                    value: concurrency.toDouble(),
                    min: 1,
                    max: 4,
                    divisions: 3,
                    onChanged: (value) =>
                        setState(() => _concurrencyDraft = value.round()),
                    onChangeEnd: (value) => _setConcurrency(value.round()),
                    onReset: () => _setConcurrency(2),
                    resetTooltip: '恢复为 2 个任务',
                  ),
                ],
              ),
            ),
            WeekoSection(
              title: '媒体总下载速度',
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Wrap(
                  spacing: 8,
                  children: [
                    for (final limit in [0, 2, 5, 10])
                      ChoiceChip(
                        label: Text(limit == 0 ? '不限速' : '$limit MB/s'),
                        selected: Pref.downloadRateLimit == limit,
                        onSelected: (_) => GStorage.putSetting(
                          SettingBoxKey.downloadRateLimit,
                          limit,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    },
  );

  Future<void> _setConcurrency(int count) async {
    await GStorage.putSetting(SettingBoxKey.downloadConcurrency, count);
    if (mounted) setState(() => _concurrencyDraft = null);
  }
}
