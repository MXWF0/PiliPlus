import 'dart:typed_data';

import 'package:PiliPlus/common/widgets/advanced_materials.dart';
import 'package:PiliPlus/common/widgets/floating_navigation_bar.dart';
import 'package:PiliPlus/mx/design/acrylic_preview.dart';
import 'package:PiliPlus/mx/design/weeko_style.dart';
import 'package:PiliPlus/pages/setting/pages/color_select.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUpAll(() async {
    GStorage.setting = await Hive.openBox('setting', bytes: Uint8List(0));
  });
  tearDownAll(Hive.close);
  tearDown(Get.reset);

  for (final brightness in Brightness.values) {
    testWidgets('preview follows slider drafts in ${brightness.name}', (
      tester,
    ) async {
      await GStorage.setting.putAll({
        SettingBoxKey.advancedMaterials: true,
        SettingBoxKey.advancedMaterialLightOpacity: .50,
        SettingBoxKey.advancedMaterialDarkOpacity: .55,
        SettingBoxKey.advancedMaterialBlur: 14.0,
      });
      final scheme = ColorScheme.fromSeed(
        seedColor: Colors.teal,
        brightness: brightness,
      );
      await tester.pumpWidget(
        GetMaterialApp(
          theme: ThemeData(
            colorScheme: scheme,
            extensions: [AdvancedMaterials.theme(scheme)],
          ),
          home: const ColorSelectPage(),
        ),
      );
      await tester.pumpAndSettle();
      final preview = find.byType(MxAcrylicPreview);
      final bar = find.descendant(
        of: preview,
        matching: find.byType(FloatingNavigationBar),
      );
      final filter = find.descendant(
        of: bar,
        matching: find.byType(BackdropFilter),
      );
      double alpha() => tester
          .widget<Material>(
            find.descendant(of: filter, matching: find.byType(Material)).first,
          )
          .color!
          .a;
      Slider slider(String label) => tester.widget<Slider>(
        find.descendant(
          of: find.widgetWithText(WeekoSliderTile, label),
          matching: find.byType(Slider),
        ),
      );

      expect(filter, findsOneWidget);
      final initial = AdvancedMaterials.defaultOpacityFor(brightness);
      expect(alpha(), closeTo(initial, .001));
      final savedFilter = AdvancedMaterials.floatingBarBlur;
      final initialPreviewFilter = tester.widget<BackdropFilter>(filter).filter;
      expect(initialPreviewFilter, savedFilter);

      slider('材质不透明度').onChanged!(.82);
      await tester.pump();
      expect(alpha(), closeTo(.82, .001));
      expect(
        tester.widget<BackdropFilter>(filter).filter,
        same(initialPreviewFilter),
      );
      expect(AdvancedMaterials.opacitySettingFor(brightness), initial);

      slider('模糊半径').onChanged!(0);
      await tester.pump();
      expect(
        tester.widget<BackdropFilter>(filter).filter,
        isNot(initialPreviewFilter),
      );
      expect(AdvancedMaterials.floatingBarBlur, same(savedFilter));
      expect(GStorage.setting.get(SettingBoxKey.advancedMaterialBlur), 14.0);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('disabled preview keeps a solid floating bar', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: MxAcrylicPreview(enabled: false, opacity: .2, blur: 30),
        ),
      ),
    );
    expect(find.byType(FloatingNavigationBar), findsOneWidget);
    expect(find.byType(BackdropFilter), findsNothing);
  });
}
