import 'package:PiliPlus/common/widgets/advanced_materials.dart';
import 'package:PiliPlus/common/widgets/g2_shape_border.dart';
import 'package:PiliPlus/mx/design/weeko_style.dart';
import 'package:PiliPlus/mx/player/dual_subtitle.dart';
import 'package:PiliPlus/pages/video/controller.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/theme_utils.dart';
import 'package:material_ui/material_ui.dart';

void showSubtitlePanel(BuildContext context, VideoDetailController controller) {
  final cid = controller.cid.value;
  final tracks = controller.subtitles.toList();
  var main = controller.vttSubtitlesIndex.value.clamp(0, tracks.length);
  var secondary = controller.secondarySubtitleChoice.value;
  var above = Pref.subtitleSecondaryAbove;

  PageUtils.showVideoBottomSheet(
    context,
    fitContent: true,
    child: Theme(
      data: AdvancedMaterials.playerTheme(
        ThemeUtils.darkTheme,
        enabled: AdvancedMaterials.isEnabled(context),
      ),
      child: WeekoSheetSurface(
        expand: false,
        child: StatefulBuilder(
          builder: (context, setDraft) => Column(
            mainAxisSize: .min,
            children: [
              const WeekoSheetHeader(title: '双语字幕'),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.all(WeekoStyle.pageInset),
                  children: [
                    _trackSection('主字幕', [
                      _track('关闭', main == 0, () => setDraft(() => main = 0)),
                      for (final (i, track) in tracks.indexed)
                        _track(track.lanDoc ?? track.lan, main == i + 1, () {
                          setDraft(() {
                            main = i + 1;
                            if (secondary == main) secondary = 0;
                          });
                        }),
                    ]),
                    if (main > 0 && tracks.length > 1) ...[
                      const SizedBox(height: 16),
                      _trackSection('副字幕', [
                        _track(
                          '无',
                          secondary == 0,
                          () => setDraft(() => secondary = 0),
                        ),
                        _track(
                          '自动双语',
                          secondary == -1,
                          () => setDraft(() => secondary = -1),
                        ),
                        for (final (i, track) in tracks.indexed)
                          if (main != i + 1 &&
                              controller.supportsSecondarySubtitle(i))
                            _track(
                              track.lanDoc ?? track.lan,
                              secondary == i + 1,
                              () => setDraft(() => secondary = i + 1),
                            ),
                      ]),
                      const SizedBox(height: 16),
                      _subtitleOrder(
                        above,
                        (value) => setDraft(() => above = value),
                      ),
                    ],
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: WeekoActionRow(
                  onCancel: () => Navigator.of(context).pop(),
                  onConfirm: () async {
                    Navigator.of(context).pop();
                    if (controller.isClosed || controller.cid.value != cid) {
                      return;
                    }
                    if (above != Pref.subtitleSecondaryAbove) {
                      await GStorage.putSetting(
                        SettingBoxKey.subtitleSecondaryAbove,
                        above,
                      );
                    }
                    if (controller.isClosed || controller.cid.value != cid) {
                      return;
                    }
                    if (main != controller.vttSubtitlesIndex.value) {
                      await controller.setSubtitle(
                        main,
                        secondaryChoice: secondary,
                      );
                    } else if (main > 0 &&
                        secondary != controller.secondarySubtitleChoice.value) {
                      await controller.setSecondarySubtitle(secondary);
                    }
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

Widget _trackSection(String title, List<Widget> choices) => WeekoSection(
  title: title,
  child: Padding(
    padding: const EdgeInsets.all(12),
    child: Wrap(spacing: 8, runSpacing: 4, children: choices),
  ),
);

Widget _track(String label, bool selected, VoidCallback select) => ChoiceChip(
  label: Text(label),
  selected: selected,
  onSelected: (_) => select(),
  shape: const G2ShapeBorder(radius: WeekoStyle.controlRadius),
);

Widget _subtitleOrder(bool above, ValueChanged<bool> onChanged) => WeekoCard(
  child: SwitchListTile(
    title: const Text('副字幕显示在上方'),
    value: above,
    onChanged: onChanged,
  ),
);

Future<void> showSubtitleOrderDialog(BuildContext context) async {
  var above = Pref.subtitleSecondaryAbove;
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setDraft) => WeekoDialog(
        title: const Text('双语字幕'),
        content: _subtitleOrder(
          above,
          (value) => setDraft(() => above = value),
        ),
        actions: WeekoActionRow(
          onCancel: () => Navigator.of(context).pop(),
          onConfirm: () => Navigator.of(context).pop(above),
        ),
      ),
    ),
  );
  if (result != null && result != Pref.subtitleSecondaryAbove) {
    await GStorage.putSetting(SettingBoxKey.subtitleSecondaryAbove, result);
  }
}

Future<void> showSubtitleTimingDialog(
  BuildContext context, {
  bool player = false,
}) async {
  var delay = Pref.subtitleDelay;
  final enabled = AdvancedMaterials.isEnabled(context);
  final result = await showDialog<double>(
    context: context,
    builder: (context) {
      final dialog = StatefulBuilder(
        builder: (context, setDraft) => WeekoDialog(
          title: const Text('字幕时间微调'),
          content: SizedBox(
            width: 360,
            child: WeekoCard(
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Row(
                  children: [
                    for (final (step, label) in [
                      (-500, '−0.5s'),
                      (-100, '−0.1s'),
                      (0, '${delay.toStringAsFixed(1)}s ↺'),
                      (100, '+0.1s'),
                      (500, '+0.5s'),
                    ])
                      Expanded(
                        child: TextButton(
                          onPressed: () => setDraft(() {
                            delay = step == 0
                                ? 0
                                : DualSubtitle.stepDelay(delay, step);
                          }),
                          style: WeekoStyle.actionStyle(context).copyWith(
                            padding: const WidgetStatePropertyAll(
                              EdgeInsets.symmetric(horizontal: 2, vertical: 8),
                            ),
                          ),
                          child: FittedBox(fit: .scaleDown, child: Text(label)),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          actions: WeekoActionRow(
            onCancel: () => Navigator.of(context).pop(),
            onConfirm: () => Navigator.of(context).pop(delay),
          ),
        ),
      );
      return player
          ? Theme(
              data: AdvancedMaterials.playerTheme(
                ThemeUtils.darkTheme,
                enabled: enabled,
              ),
              child: dialog,
            )
          : dialog;
    },
  );
  if (result != null && result != Pref.subtitleDelay) {
    await GStorage.putSetting(SettingBoxKey.subtitleDelay, result);
  }
}
