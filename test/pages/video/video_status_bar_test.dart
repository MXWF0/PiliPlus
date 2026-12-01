import 'package:PiliPlus/pages/video/widgets/video_status_bar.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('cover entry and exit switch icon brightness once each', (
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
          coverTransition: true,
        ),
      ),
    );

    final overlay = find.byType(AnnotatedRegion<SystemUiOverlayStyle>);
    Brightness? icons() => tester
        .widget<AnnotatedRegion<SystemUiOverlayStyle>>(overlay)
        .value
        .statusBarIconBrightness;
    expect(icons(), Brightness.dark);
    animation.forward();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 105));
    expect(icons(), Brightness.light);
    expect(
      tester.widget<ColoredBox>(find.byType(ColoredBox)).color,
      const Color(0xff757575),
    );
    await tester.pump(const Duration(milliseconds: 215));
    expect(icons(), Brightness.light);

    animation.reverse();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 85));
    expect(icons(), Brightness.dark);
    expect(
      tester.widget<ColoredBox>(find.byType(ColoredBox)).color,
      const Color(0xff757575),
    );
    await tester.pump(const Duration(milliseconds: 235));
    expect(icons(), Brightness.dark);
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
        coverTransition: false,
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
