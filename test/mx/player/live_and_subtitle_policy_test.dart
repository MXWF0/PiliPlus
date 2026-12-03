import 'package:PiliPlus/mx/player/danmaku_variant_rules.dart';
import 'package:PiliPlus/mx/player/live_catch_up.dart';
import 'package:PiliPlus/mx/player/subtitle_geometry.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'variant rules match normalized whole cues without blocking substrings',
    () {
      expect(DanmakuVariantRules.matches('哈、哈哈！', {'哈哈'}), isTrue);
      expect(DanmakuVariantRules.matches('先笑一声，哈哈！', {'哈哈'}), isFalse);
      expect(DanmakuVariantRules.matches('ＡＢＣ!', {'abc'}), isTrue);
      expect(DanmakuVariantRules.matches('abc', {}), isFalse);
    },
  );

  test('live latency uses bounded catch-up and returns to normal speed', () {
    expect(LiveCatchUp.chooseRate(5, 1), 1.1);
    expect(LiveCatchUp.chooseRate(7, 1), 1.2);
    expect(LiveCatchUp.chooseRate(20, 1), 1.25);
    expect(LiveCatchUp.chooseRate(3, 1.2), 1.1);
    expect(LiveCatchUp.chooseRate(1.5, 1.1), 1);
    expect(LiveCatchUp.chooseRate(null, 1.25), 1);
  });

  testWidgets('occupied area follows subtitle lines and clears on silence', (
    tester,
  ) async {
    final heights = <double>[];
    Widget preview(double size) => Center(
      child: SubtitleGeometry(
        bottomPadding: 12,
        report: heights.add,
        child: SizedBox(width: 100, height: size),
      ),
    );
    await tester.pumpWidget(preview(20));
    expect(heights.last, 36);
    await tester.pumpWidget(preview(38));
    expect(heights.last, 54);
    await tester.pumpWidget(preview(0));
    expect(heights.last, 0);
  });
}
