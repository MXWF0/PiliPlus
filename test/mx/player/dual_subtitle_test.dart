import 'dart:async';
import 'dart:typed_data';

import 'package:PiliPlus/mx/player/dual_subtitle.dart';
import 'package:PiliPlus/mx/player/subtitle_panel.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:media_kit/media_kit.dart' as media;

class _SubtitleStream extends Fake implements media.PlayerStream {
  final positions = StreamController<Duration>.broadcast(sync: true);

  @override
  Stream<Duration> get position => positions.stream;

  @override
  Stream<media.Subtitle> get subtitle => const Stream.empty();
}

class _SubtitlePlayer extends Fake implements media.Player {
  @override
  final _SubtitleStream stream = _SubtitleStream();

  @override
  final state = media.PlayerState();
}

void main() {
  test('auto picks a different language and explicit, off and same-track modes work', () {
    const languages = ['zh-CN', 'ai-zh', 'en-US', 'ja'];
    expect(DualSubtitle.secondaryIndex(1, -1, languages), 3);
    expect(DualSubtitle.secondaryIndex(1, 4, languages), 4);
    expect(DualSubtitle.secondaryIndex(1, 1, languages), 0);
    expect(DualSubtitle.secondaryIndex(1, 0, languages), 0);
    expect(DualSubtitle.secondaryIndex(0, -1, languages), 0);
    expect(DualSubtitle.secondaryIndex(1, -1, ['zh', '', 'local', 'en']), 4);
    expect(DualSubtitle.secondaryIndex(1, 3, ['zh', '', 'local', 'en']), 3);
  });

  testWidgets('unchanged cue text does not rebuild the overlay lines', (
    tester,
  ) async {
    final player = _SubtitlePlayer();
    addTearDown(player.stream.positions.close);
    final timeline = SubtitleTimeline.parse(
      '00:00:01.000 --> 00:00:02.000\nEnglish',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: DualSubtitleOverlay(
          player: player,
          timeline: timeline,
          configuration: const SubtitleViewConfiguration(),
          delay: 0,
          secondaryAbove: false,
          onUpdatePadding: null,
        ),
      ),
    );
    player.stream.positions.add(const Duration(milliseconds: 1100));
    await tester.pump();
    final lines = tester.widget<DualSubtitleLines>(
      find.byType(DualSubtitleLines),
    );
    expect(lines.secondary, 'English');
    player.stream.positions.add(const Duration(milliseconds: 1200));
    player.stream.positions.add(const Duration(milliseconds: 1300));
    await tester.pump();
    expect(tester.widget(find.byType(DualSubtitleLines)), same(lines));
    player.stream.positions.add(const Duration(seconds: 3));
    await tester.pump();
    expect(find.text('English'), findsNothing);
  });

  test(
    'overlapping cues stay aligned across delay, backwards seek and gaps',
    () {
      final timeline = SubtitleTimeline.parse('''
WEBVTT

id
00:00:01.100 --> 00:00:03.250 align:start
<i>Hello</i> &amp; goodbye

00:02.500 --> 00:03.000
第二行

00:00:08,000 --> 00:00:09,000
後で
''');
      String text(int ms, [double delay = 0]) =>
          timeline.textAt(Duration(milliseconds: ms), delay);
      expect(text(8500), '後で');
      expect(text(2600), 'Hello & goodbye\n第二行');
      expect(text(3250), isEmpty);
      expect(text(1499, .4), isEmpty);
      expect(text(1500, .4), 'Hello & goodbye');
      expect(text(700, -.4), 'Hello & goodbye');
      expect(DualSubtitle.stepDelay(4.9, 500), 5);
      expect(DualSubtitle.stepDelay(-4.9, -500), -5);
    },
  );

  testWidgets('dual lines render at separate sizes and swap without overlap', (
    tester,
  ) async {
    Future<void> show({bool above = false, String secondary = 'English'}) =>
        tester.pumpWidget(
          MaterialApp(
            home: DualSubtitleLines(
              primary: '中文',
              secondary: secondary,
              secondaryAbove: above,
              configuration: const SubtitleViewConfiguration(
                style: TextStyle(fontSize: 20),
              ),
            ),
          ),
        );

    final primary = find.text('中文');
    final secondary = find.text('English');
    await show();
    expect(
      tester.getTopLeft(primary).dy,
      lessThan(tester.getTopLeft(secondary).dy),
    );
    expect(tester.widget<Text>(primary).style!.fontSize, 20);
    expect(tester.widget<Text>(secondary).style!.fontSize, 16.4);
    expect(
      tester
          .widget<Opacity>(
            find.ancestor(of: secondary, matching: find.byType(Opacity)),
          )
          .opacity,
      .85,
    );
    await show(above: true);
    expect(
      tester.getTopLeft(secondary).dy,
      lessThan(tester.getTopLeft(primary).dy),
    );
    await show(secondary: '');
    expect(secondary, findsNothing);
    expect(primary, findsOneWidget);
  });

  testWidgets('subtitle changes are separate and only confirmation persists', (
    tester,
  ) async {
    GStorage.setting = await Hive.openBox('subtitle', bytes: Uint8List(0));
    addTearDown(Hive.close);
    tester.view.physicalSize = const Size(360, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => Column(
              children: [
                TextButton(
                  onPressed: () => showSubtitleTimingDialog(context),
                  child: const Text('时间'),
                ),
                TextButton(
                  onPressed: () => showSubtitleOrderDialog(context),
                  child: const Text('排布'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('时间'));
    await tester.pumpAndSettle();
    expect(find.byType(Switch), findsNothing);
    expect(
      tester.getCenter(find.text('+0.5s')).dy,
      tester.getCenter(find.text('−0.5s')).dy,
    );
    await tester.tap(find.text('+0.5s'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('−0.1s'));
    await tester.pumpAndSettle();
    expect(find.text('0.4s ↺'), findsOneWidget);
    expect(Pref.subtitleDelay, 0);
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    expect(Pref.subtitleDelay, .4);
    await tester.tap(find.text('时间'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('0.4s ↺'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(Pref.subtitleDelay, .4);
    await tester.tap(find.text('排布'));
    await tester.pumpAndSettle();
    expect(find.text('+0.5s'), findsNothing);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(Pref.subtitleSecondaryAbove, isFalse);
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    expect(Pref.subtitleSecondaryAbove, isTrue);
  });
}
