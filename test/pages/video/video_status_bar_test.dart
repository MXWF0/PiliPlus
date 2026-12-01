import 'package:PiliPlus/pages/video/widgets/video_status_bar.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('entry and exit fade continuously and switch icons once each', (
    tester,
  ) async {
    final animation = AnimationController(
      vsync: tester,
      duration: const Duration(milliseconds: 320),
    );
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: VideoStatusBar(
          height: 32,
          brightness: Brightness.light,
          source: Colors.white,
          background: Colors.black,
          animation: animation,
        ),
      ),
    );

    final overlay = find.byType(AnnotatedRegion<SystemUiOverlayStyle>);
    Brightness? icons() => tester
        .widget<AnnotatedRegion<SystemUiOverlayStyle>>(overlay)
        .value
        .statusBarIconBrightness;
    Color background() =>
        tester.widget<ColoredBox>(find.byType(ColoredBox)).color;
    expect(background(), Colors.white);
    expect(icons(), Brightness.dark);

    for (final entering in [true, false]) {
      if (entering) {
        animation.forward();
      } else {
        animation.reverse();
      }
      await tester.pump();
      var previousColor = background();
      var previousIcons = icons();
      var switches = 0;
      for (var frame = 0; frame < 8; frame++) {
        await tester.pump(const Duration(milliseconds: 40));
        final color = background();
        expect(
          color.r,
          entering ? lessThan(previousColor.r) : greaterThan(previousColor.r),
        );
        previousColor = color;
        final currentIcons = icons();
        if (currentIcons != previousIcons) switches++;
        previousIcons = currentIcons;
      }
      expect(switches, 1);
      expect(background(), entering ? Colors.black : Colors.white);
      expect(icons(), entering ? Brightness.light : Brightness.dark);
    }
    await tester.pumpWidget(const SizedBox.shrink());
    animation.dispose();
  });

  testWidgets('settled status bar uses actual background with no delay', (
    tester,
  ) async {
    await tester.pumpWidget(
      const VideoStatusBar(
        height: 32,
        brightness: Brightness.light,
        source: Colors.white,
        background: Color(0xff777777),
        animation: kAlwaysCompleteAnimation,
      ),
    );
    final style = tester
        .widget<AnnotatedRegion<SystemUiOverlayStyle>>(
          find.byType(AnnotatedRegion<SystemUiOverlayStyle>),
        )
        .value;
    expect(style.statusBarIconBrightness, Brightness.dark);
    expect(
      tester.widget<ColoredBox>(find.byType(ColoredBox)).color,
      const Color(0xff777777),
    );
  });
}
