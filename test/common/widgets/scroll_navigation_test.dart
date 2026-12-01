import 'dart:ui' show ImageFilter;

import 'package:PiliPlus/common/widgets/scroll_behavior.dart';
import 'package:PiliPlus/common/widgets/scroll_intent.dart';
import 'package:PiliPlus/common/widgets/main_layout.dart';
import 'package:flutter/rendering.dart'
    show BackdropFilterLayer, ScrollDirection;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final reduceMotion in [false, true]) {
    testWidgets('bottom edge motion respects reduced motion: $reduceMotion', (
      tester,
    ) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      final visibility = ScrollVisibility();
      final intents = <ScrollDirection>[];
      await tester.pumpWidget(
        MaterialApp(
          scrollBehavior: const CustomScrollBehavior(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(disableAnimations: reduceMotion),
            child: child!,
          ),
          home: NotificationListener<ScrollNotification>(
            onNotification: (notification) {
              if (visibility.update(notification) case final direction?) {
                intents.add(direction);
              }
              return false;
            },
            child: ListView.builder(
              controller: controller,
              itemCount: 20,
              itemExtent: 80,
              itemBuilder: (_, i) => Text('Item $i'),
            ),
          ),
        ),
      );
      final edge = controller.position.maxScrollExtent;
      controller.jumpTo(edge);
      await tester.pumpAndSettle();
      final drag = await tester.startGesture(const Offset(200, 400));
      await drag.moveBy(const Offset(0, -25));
      await drag.moveBy(const Offset(0, -90));
      await drag.moveBy(const Offset(0, -70));
      if (reduceMotion) {
        expect(controller.offset, edge);
      } else {
        expect(controller.offset - edge, inExclusiveRange(0, 185));
      }
      await drag.up();
      await tester.pumpAndSettle();
      expect(controller.offset, closeTo(edge, .01));
      expect(intents, isEmpty);
    });
  }

  for (final animate in [false, true]) {
    testWidgets(
      'partial navigation accepts visible taps, fully hidden releases body $animate',
      (tester) async {
        final offset = ValueNotifier(0.0);
        var navTaps = 0, bodyTaps = 0;
        double? visibleFraction;
        await tester.pumpWidget(
          MaterialApp(
            home: SizedBox.expand(
              child: MainLayout(
                sideBar: null,
                body: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => bodyTaps++,
                  child: const SizedBox.expand(),
                ),
                bottomNav: ValueListenableBuilder<double>(
                  valueListenable: offset,
                  builder: (_, value, _) => ScrollLinkedNavigation(
                    offset: value,
                    animate: animate,
                    onVisibilityChanged: (value) => visibleFraction = value,
                    child: SizedBox(
                      key: const ValueKey('bar'),
                      width: 320,
                      height: 80,
                      child: ClipRect(
                        child: BackdropFilter(
                          filter: ImageFilter.blur(sigmaX: 5, sigmaY: 5),
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => navTaps++,
                            child: const Text('navigation'),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        final screen = tester.getSize(find.byType(MainLayout));
        offset.value = animate ? 1 : .5;
        await tester.pump();
        if (animate) await tester.pump(const Duration(milliseconds: 90));
        final rect = tester.getRect(find.byKey(const ValueKey('bar')));
        expect(rect.top, greaterThan(screen.height - 80));
        expect(rect.top, lessThan(screen.height));
        expect(tester.layers.whereType<BackdropFilterLayer>(), hasLength(1));
        expect(visibleFraction, closeTo((screen.height - rect.top) / 80, .001));
        await tester.tapAt(
          Offset(rect.center.dx, (rect.top + screen.height) / 2),
        );
        expect(navTaps, 1);
        offset.value = 1;
        await tester.pumpAndSettle();
        expect(tester.layers.whereType<BackdropFilterLayer>(), isEmpty);
        await tester.tapAt(Offset(rect.center.dx, screen.height - 10));
        expect(navTaps, 1);
        expect(bodyTaps, 1);
        expect(visibleFraction, 0);
        offset.value = 0;
        await tester.pump();
        if (animate) await tester.pump(const Duration(milliseconds: 90));
        final showing = tester.getRect(find.byKey(const ValueKey('bar')));
        await tester.tapAt(
          Offset(showing.center.dx, (showing.top + screen.height) / 2),
        );
        expect(navTaps, 2);
        offset.dispose();
      },
    );
  }
}
