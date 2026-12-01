import 'dart:typed_data';

import 'package:PiliPlus/common/widgets/advanced_materials.dart';
import 'package:PiliPlus/common/widgets/dialog/export_import.dart';
import 'package:PiliPlus/common/widgets/dialog/report.dart';
import 'package:PiliPlus/common/widgets/dialog/report_member.dart';
import 'package:PiliPlus/mx/design/weeko_style.dart';
import 'package:PiliPlus/pages/setting/widgets/multi_select_dialog.dart';
import 'package:PiliPlus/pages/setting/widgets/ordered_multi_select_dialog.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUpAll(() async {
    GStorage.setting = await Hive.openBox('setting', bytes: Uint8List(0));
  });
  tearDownAll(Hive.close);

  Future<BuildContext> showHost(WidgetTester tester, bool glass) async {
    await GStorage.setting.put(SettingBoxKey.advancedMaterials, glass);
    final theme = ThemeData.light();
    late BuildContext host;
    await tester.pumpWidget(
      MaterialApp(
        theme: theme.copyWith(
          extensions: [AdvancedMaterials.theme(theme.colorScheme)],
        ),
        home: Builder(
          builder: (context) {
            host = context;
            return const Scaffold();
          },
        ),
      ),
    );
    return host;
  }

  testWidgets('multi-select retains values and ordering in one dialog layer', (
    tester,
  ) async {
    for (final glass in [false, true]) {
      final host = await showHost(tester, glass);
      const values = {1: '甲', 2: '乙', 3: '丙'};
      final unordered = showDialog<Set<int>>(
        context: host,
        builder: (_) => const MultiSelectDialog(
          title: '选择',
          initValues: [1],
          values: values,
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byType(BackdropFilter),
        glass ? findsOneWidget : findsNothing,
      );
      expect(find.byType(WeekoCard), findsOneWidget);
      await tester.tap(find.text('丙'));
      await tester.tap(find.text('确定'));
      await tester.pumpAndSettle();
      expect(await unordered, {1, 3});

      final ordered = showDialog<List<int>>(
        context: host,
        builder: (_) => const OrderedMultiSelectDialog(
          title: Text('排序'),
          initValues: [3, 1],
          values: values,
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byType(BackdropFilter),
        glass ? findsOneWidget : findsNothing,
      );
      await tester.tap(find.text('丙'));
      await tester.pump();
      await tester.tap(find.text('乙'));
      await tester.pump();
      await tester.tap(find.text('确定'));
      await tester.pumpAndSettle();
      expect(await ordered, [1, 2]);
    }
  });

  testWidgets('import options open the editor on a live page context', (
    tester,
  ) async {
    final host = await showHost(tester, true);
    final options = showImportExportDialog<Map<String, Object?>>(
      host,
      title: '测试配置',
      onExport: () => '{}',
      onImport: (_) => fail('Invalid JSON must not be imported.'),
      localFileName: () => 'settings',
    );
    await tester.pumpAndSettle();
    expect(find.byType(WeekoCard), findsNWidgets(2));
    expect(find.byType(BackdropFilter), findsOneWidget);
    await tester.tap(find.text('输入'));
    await tester.pumpAndSettle();
    await options;
    expect(find.text('输入测试配置'), findsOneWidget);
    expect(find.byType(BackdropFilter), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), '{');
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    expect(find.textContaining('解析json失败'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
  });

  testWidgets('report forms retain selectable options and a single blur', (
    tester,
  ) async {
    final host = await showHost(tester, true);
    final video = autoWrapReportDialog(
      host,
      const {
        '问题': {0: '其他', 1: '不实信息'},
      },
      (_, _, _) async => fail('No report should be sent in this test.'),
    );
    await tester.pumpAndSettle();
    expect(find.byType(BackdropFilter), findsOneWidget);
    await tester.tap(find.text('其他'));
    await tester.pumpAndSettle();
    expect(find.text('补充说明（必填）'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    await video;

    final member = showMemberReportDialog(host, name: '演示用户', mid: 1);
    await tester.pumpAndSettle();
    expect(find.byType(BackdropFilter), findsOneWidget);
    expect(find.byType(WeekoCard), findsNWidgets(2));
    await tester.tap(find.text('头像违规'));
    await tester.pump();
    expect(find.byIcon(Icons.check_box), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    await member;
  });
}
