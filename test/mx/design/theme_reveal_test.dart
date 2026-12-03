import 'package:PiliPlus/mx/design/theme_reveal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('theme change before the first paint still applies', (
    tester,
  ) async {
    var applied = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.light(),
        builder: (_, child) =>
            ThemeReveal(key: ThemeReveal.appKey, child: child!),
        home: Builder(
          builder: (_) {
            ThemeReveal.change(.dark, () => applied++);
            return const SizedBox();
          },
        ),
      ),
    );
    expect(applied, 1);
    final reveal = find
        .descendant(of: find.byType(ThemeReveal), matching: find.byType(Stack))
        .first;
    expect(tester.widget<Stack>(reveal).children, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a second switch applies immediately during a reveal', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetDevicePixelRatio);
    final mode = ValueNotifier(ThemeMode.light);
    addTearDown(mode.dispose);
    var applied = 0;
    await tester.pumpWidget(
      ValueListenableBuilder(
        valueListenable: mode,
        builder: (_, value, _) => MaterialApp(
          theme: ThemeData.light(),
          darkTheme: ThemeData.dark(),
          themeMode: value,
          builder: (_, child) =>
              ThemeReveal(key: ThemeReveal.appKey, child: child!),
          home: const Scaffold(),
        ),
      ),
    );
    ThemeReveal.change(.dark, () => mode.value = .dark);
    await tester.pump();
    ThemeReveal.change(.light, () {
      applied++;
      mode.value = .light;
    });
    expect(applied, 1);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(mode.value, ThemeMode.light);
  });

  for (final reducedMotion in [false, true]) {
    testWidgets('theme switch respects reduced motion=$reducedMotion', (
      tester,
    ) async {
      final mode = ValueNotifier(ThemeMode.light);
      addTearDown(mode.dispose);
      await tester.pumpWidget(
        ValueListenableBuilder(
          valueListenable: mode,
          builder: (_, value, _) => MaterialApp(
            theme: ThemeData.light(),
            darkTheme: ThemeData.dark(),
            themeMode: value,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                disableAnimations: reducedMotion,
              ),
              child: ThemeReveal(key: ThemeReveal.appKey, child: child!),
            ),
            home: Scaffold(
              body: TextButton(
                onPressed: () =>
                    ThemeReveal.change(.dark, () => mode.value = .dark),
                child: const Text('切换'),
              ),
            ),
          ),
        ),
      );

      Stack revealStack() => tester.widget<Stack>(
        find
            .descendant(
              of: find.byType(ThemeReveal),
              matching: find.byType(Stack),
            )
            .first,
      );
      await tester.tap(find.text('切换'));
      await tester.pump();
      expect(mode.value, ThemeMode.dark);
      expect(revealStack().children.length, reducedMotion ? 1 : 2);
      await tester.pumpAndSettle();
      expect(revealStack().children.length, 1);
      expect(find.text('切换'), findsOneWidget);
    });
  }
}
