import 'package:PiliPlus/common/widgets/dismiss_keyboard_on_tap.dart';
import 'package:PiliPlus/common/widgets/flutter/text_field/controller.dart';
import 'package:PiliPlus/common/widgets/flutter/text_field/text_field.dart'
    show RichTextField;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:PiliPlus/common/widgets/view_insets_safe_area.dart';
import 'package:PiliPlus/utils/platform_utils.dart';

void main() {
  testWidgets(
    'a shared modal sheet avoids the keyboard once even with the existing inset wrapper',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(400, 800);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpWidget(
        MaterialApp(
          builder: (_, child) => DismissKeyboardOnTap(child: child!),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => ViewInsetsSafeArea(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const TextField(autofocus: true),
                        const SizedBox(
                          key: ValueKey('sheet-blank'),
                          width: double.infinity,
                          height: 32,
                        ),
                        TextButton(onPressed: () {}, child: const Text('确认')),
                      ],
                    ),
                  ),
                ),
                child: const Text('打开输入面板'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('打开输入面板'));
      await tester.pumpAndSettle();
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();
      final bottom = tester
          .getBottomRight(find.widgetWithText(TextButton, '确认'))
          .dy;
      expect(bottom, lessThanOrEqualTo(500));
      expect(bottom, greaterThan(450));
      expect(tester.testTextInput.isVisible, isTrue);
      await tester.tapAt(
        tester.getCenter(find.byKey(const ValueKey('sheet-blank'))),
      );
      await tester.pump();
      expect(tester.testTextInput.isVisible, !PlatformUtils.isMobile);
      expect(find.text('确认'), findsOneWidget);
      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pumpAndSettle();
      expect(
        tester.getBottomRight(find.widgetWithText(TextButton, '确认')).dy,
        greaterThan(750),
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'only mobile blank taps dismiss the keyboard, while buttons and scrolling preserve focus',
    (tester) async {
      final standard = FocusNode();
      final rich = FocusNode();
      final richText = RichTextEditingController();
      final scroll = ScrollController();
      addTearDown(standard.dispose);
      addTearDown(rich.dispose);
      addTearDown(richText.dispose);
      addTearDown(scroll.dispose);
      const blank = ValueKey('blank');
      var presses = 0;
      await tester.pumpWidget(
        MaterialApp(
          builder: (_, child) => DismissKeyboardOnTap(child: child!),
          home: Scaffold(
            body: ListView(
              controller: scroll,
              children: [
                TextField(focusNode: standard),
                RichTextField(focusNode: rich, controller: richText),
                TextButton(onPressed: () => presses++, child: const Text('操作')),
                const SizedBox(key: blank, height: 120),
                const SizedBox(height: 1200),
              ],
            ),
          ),
        ),
      );
      await tester.tap(find.byType(TextField));
      await tester.pump();
      expect(standard.hasFocus, isTrue);
      expect(tester.testTextInput.isVisible, isTrue);

      await tester.tap(find.text('操作'));
      await tester.pump();
      expect(presses, 1);
      expect(standard.hasFocus, isTrue);
      await tester.tap(find.byType(RichTextField));
      await tester.pumpAndSettle();
      expect(rich.hasFocus, isTrue);
      expect(standard.hasFocus, isFalse);
      expect(tester.testTextInput.isVisible, isTrue);

      final blankPoint = tester.getCenter(find.byKey(blank));
      await tester.dragFrom(blankPoint, const Offset(0, -44));
      await tester.pumpAndSettle();
      expect(scroll.offset, greaterThan(0));
      expect(rich.hasFocus, isTrue);

      await tester.tapAt(tester.getCenter(find.byKey(blank)));
      await tester.pump();
      expect(rich.hasFocus, !PlatformUtils.isMobile);
      expect(tester.testTextInput.isVisible, !PlatformUtils.isMobile);
    },
  );

  testWidgets('shared inset padding follows the keyboard on the next layout', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    const footer = ValueKey('footer');
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          resizeToAvoidBottomInset: false,
          body: ViewInsetsSafeArea(
            child: Align(
              alignment: Alignment.bottomCenter,
              child: SizedBox(key: footer, width: 100, height: 20),
            ),
          ),
        ),
      ),
    );
    final baseline = tester.getBottomLeft(find.byKey(footer)).dy;
    await tester.pump();
    tester.view.viewInsets = const FakeViewPadding(bottom: 240);
    await tester.pump();
    expect(tester.getBottomLeft(find.byKey(footer)).dy, baseline - 240);
    tester.view.resetViewInsets();
    await tester.pump();
    expect(tester.getBottomLeft(find.byKey(footer)).dy, baseline);
  });
  testWidgets('a plain modal sheet keeps its input action above the keyboard', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 800);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                builder: (_) => Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const TextField(autofocus: true),
                    TextButton(onPressed: () {}, child: const Text('确认')),
                  ],
                ),
              ),
              child: const Text('打开面板'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开面板'));
    await tester.pumpAndSettle();
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();
    expect(
      tester.getBottomRight(find.widgetWithText(TextButton, '确认')).dy,
      lessThanOrEqualTo(500),
    );
    await tester.pumpWidget(const SizedBox());
  });
}
