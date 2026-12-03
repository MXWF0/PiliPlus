import 'dart:typed_data';

import 'package:PiliPlus/common/widgets/advanced_materials.dart';
import 'package:PiliPlus/mx/design/weeko_style.dart';
import 'package:PiliPlus/mx/player/fullscreen_panel.dart';
import 'package:PiliPlus/mx/player/fullscreen_panel_config.dart';
import 'package:PiliPlus/plugin/pl_player/models/bottom_control_type.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUpAll(() async {
    GStorage.setting = await Hive.openBox('fullscreen', bytes: Uint8List(0));
  });
  setUp(() => GStorage.setting.clear());
  tearDownAll(Hive.close);

  test(
    'saved defaults and reset use the same visibility and platform choices',
    () {
      expect(FullscreenPanelConfig.bottom.isVisible(.superResolution), isFalse);
      expect(FullscreenPanelConfig.bottom.isVisible(.aiTranslate), isFalse);
      expect(FullscreenPanelConfig.quick.isVisible(.background), isFalse);
      expect(
        FullscreenQuickAction.rotateLeft.supported(desktop: false),
        isFalse,
      );
      expect(
        FullscreenQuickAction.rotateRight.supported(desktop: true),
        isTrue,
      );
      expect(
        FullscreenQuickAction.background.supported(desktop: true),
        isFalse,
      );
      expect(
        FullscreenQuickAction.background.supported(desktop: false),
        isTrue,
      );
    },
  );

  test('invalid entries fall back and future controls receive defaults', () {
    final config = FullscreenPanelConfig.decode(fullscreenRightControls, {
      'unknown': true,
      'speed': 'false',
      'qa': false,
      'sendDanmaku': false,
    });
    expect(config.order(fullscreenRightControls).first, BottomControlType.qa);
    expect(
      config.visible(fullscreenRightControls),
      contains(BottomControlType.speed),
    );
    expect(
      config.visible(fullscreenRightControls),
      isNot(contains(BottomControlType.sendDanmaku)),
    );
    final oldVersion = FullscreenPanelConfig.decode(
      fullscreenRightControls,
      42,
    );
    expect(
      oldVersion.visible(fullscreenRightControls),
      fullscreenRightControls,
    );
  });

  test(
    'bottom and quick orders persist independently including hidden entries',
    () async {
      final bottom = FullscreenPanelConfig.bottom
        ..swap(.sendDanmaku, .dmChart)
        ..setVisible(.qa, false);
      await GStorage.putSetting(
        SettingBoxKey.fullscreenBottomControls,
        bottom.encode(),
      );
      final quick = FullscreenPanelConfig.quick
        ..swap(.flipX, .flipY)
        ..setVisible(.listen, false);
      await GStorage.putSetting(
        SettingBoxKey.fullscreenQuickActions,
        quick.encode(),
      );

      final restored = FullscreenPanelConfig.bottom;
      expect(
        restored.order(fullscreenRightControls).first,
        BottomControlType.dmChart,
      );
      expect(restored.isVisible(.qa), isFalse);
      final restoredQuick = FullscreenPanelConfig.quick;
      expect(restoredQuick.order([.flipX, .flipY]), [
        FullscreenQuickAction.flipY,
        FullscreenQuickAction.flipX,
      ]);
      expect(restoredQuick.isVisible(.listen), isFalse);
    },
  );

  testWidgets('send capsule is clickable and removed when unavailable', (
    tester,
  ) async {
    var taps = 0;
    final theme = ThemeData.dark();
    Future<void> show(bool available, {bool materials = false}) =>
        tester.pumpWidget(
          MaterialApp(
            theme: theme.copyWith(
              extensions: [
                AdvancedMaterials.theme(theme.colorScheme, enabled: materials),
              ],
            ),
            home: Scaffold(
              body: FullscreenSendDanmaku(
                available: available,
                onTap: () => taps++,
              ),
            ),
          ),
        );
    await show(true);
    await tester.tap(find.text('发弹幕'));
    expect(taps, 1);
    expect(find.byType(BackdropFilter), findsNothing);
    await show(true, materials: true);
    await tester.pumpAndSettle();
    expect(find.byType(BackdropFilter), findsOneWidget);
    await show(false);
    expect(find.text('发弹幕'), findsNothing);
  });

  testWidgets(
    'player editor follows the app theme and uses one glass surface',
    (
      tester,
    ) async {
      final mode = ValueNotifier(ThemeMode.light);
      addTearDown(mode.dispose);
      ThemeData theme(Brightness brightness) {
        final scheme = ColorScheme.fromSeed(
          seedColor: Colors.green,
          brightness: brightness,
        );
        return ThemeData(colorScheme: scheme).copyWith(
          extensions: [AdvancedMaterials.theme(scheme, enabled: true)],
        );
      }

      await tester.pumpWidget(
        ValueListenableBuilder(
          valueListenable: mode,
          builder: (_, value, _) => GetMaterialApp(
            theme: theme(.light),
            darkTheme: theme(.dark),
            themeMode: value,
            home: Theme(
              data: theme(.dark),
              child: Builder(
                builder: (context) => TextButton(
                  onPressed: () => showFullscreenPanel(context, inPlayer: true),
                  child: const Text('打开编辑器'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('打开编辑器'));
      await tester.pumpAndSettle();
      final editor = find.byType(FullscreenPanelEditor);
      expect(Theme.of(tester.element(editor)).brightness, Brightness.light);
      expect(find.byType(BackdropFilter), findsOneWidget);
      mode.value = ThemeMode.dark;
      await tester.pumpAndSettle();
      expect(Theme.of(tester.element(editor)).brightness, Brightness.dark);
      expect(find.byType(BackdropFilter), findsOneWidget);
      await tester.tap(find.byTooltip('关闭'));
      await tester.pumpAndSettle();
      expect(editor, findsNothing);
    },
  );

  testWidgets('isolated menu content respects the glass preference', (
    tester,
  ) async {
    final scheme = ColorScheme.fromSeed(seedColor: Colors.green);
    for (final enabled in [true, false]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(colorScheme: scheme).copyWith(
            extensions: [AdvancedMaterials.theme(scheme, enabled: enabled)],
          ),
          home: const WeekoSheetSurface(
            isolateContentRepaint: true,
            child: WeekoCard(key: ValueKey('menu'), child: Text('视频操作')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byType(BackdropFilter),
        enabled ? findsOneWidget : findsNothing,
      );
      final card = tester.element(find.byKey(const ValueKey('menu')));
      expect(
        card.findAncestorWidgetOfExactType<RepaintBoundary>()?.child,
        card.widget,
      );
      expect(WeekoStyle.inGlassSurface(card), enabled);
    }
  });

  testWidgets('editor reorders on tap and restores both groups', (
    tester,
  ) async {
    final quick = FullscreenPanelConfig.quick..setVisible(.background, true);
    await GStorage.putSetting(
      SettingBoxKey.fullscreenQuickActions,
      quick.encode(),
    );
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: FullscreenPanelEditor())),
    );
    await tester.tap(find.byTooltip('下移播放时间'));
    await tester.pumpAndSettle();
    expect(
      FullscreenPanelConfig.bottom.order(fullscreenLeftControls).first,
      BottomControlType.playOrPause,
    );
    await tester.scrollUntilVisible(find.text('恢复默认'), 350);
    await tester.tap(find.text('恢复默认'));
    await tester.pumpAndSettle();
    expect(
      FullscreenPanelConfig.bottom.order(fullscreenLeftControls),
      <BottomControlType>[.time, .playOrPause, .pre, .next],
    );
    expect(FullscreenPanelConfig.bottom.isVisible(.aiTranslate), isFalse);
    expect(FullscreenPanelConfig.quick.isVisible(.background), isFalse);
  });
}
