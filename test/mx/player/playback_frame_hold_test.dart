import 'dart:async';
import 'dart:ui' as ui;

import 'package:PiliPlus/mx/player/playback_frame_hold.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  ui.Image frame() {
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawColor(const ui.Color(0xff116633), ui.BlendMode.src);
    final picture = recorder.endRecording();
    final image = picture.toImageSync(4, 4);
    picture.dispose();
    return image;
  }

  test(
    'an image that never reaches a surface is released without a frame',
    () async {
      final hold = PlaybackFrameHold();
      final cleared = frame();
      await hold.capture(() async => cleared);
      hold.clear();
      expect(cleared.debugDisposed, isTrue);
      final disposed = frame();
      await hold.capture(() async => disposed);
      hold.dispose();
      expect(disposed.debugDisposed, isTrue);
    },
  );

  testWidgets('new output fades only after its own first frame', (
    tester,
  ) async {
    final hold = PlaybackFrameHold();
    final stale = Completer<void>();
    final current = Completer<void>();
    final original = frame();
    final first = await hold.capture(() async => original);
    hold.releaseOn(first!, stale.future);
    final second = await hold.capture(
      () async => fail('reuse the visible frame during rapid switching'),
    );
    hold.releaseOn(second!, current.future);
    stale.complete();
    await tester.pump();
    expect(hold.fading, isFalse);
    expect(hold.frame, same(original));
    current.complete();
    await tester.pump();
    expect(hold.fading, isTrue);
    await tester.pump(PlaybackFrameHold.fadeDuration);
    expect(hold.frame, isNull);
    expect(original.debugDisposed, isTrue);
    hold.dispose();
  });

  testWidgets('removes the frozen frame when no decoder frame arrives', (
    tester,
  ) async {
    final hold = PlaybackFrameHold();
    await hold.capture(() async => frame());
    await tester.pump(const Duration(seconds: 3));
    expect(hold.frame, isNull);
    hold.dispose();
  });

  testWidgets('a late screenshot never covers a newer source', (tester) async {
    final hold = PlaybackFrameHold();
    final screenshot = Completer<ui.Image?>();
    final pending = hold.capture(() => screenshot.future);
    await tester.pump(const Duration(milliseconds: 151));
    expect(await pending, isNull);
    final late = frame();
    screenshot.complete(late);
    await tester.pump();
    expect(late.debugDisposed, isTrue);
    expect(hold.frame, isNull);
    hold.dispose();
  });

  testWidgets('a painted image survives clear and is released after removal', (
    tester,
  ) async {
    final hold = PlaybackFrameHold();
    final painted = frame();
    await hold.capture(() async => painted);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(),
        child: Center(
          child: PlaybackFrameSurface(
            hold: hold,
            aspectRatio: null,
            child: const SizedBox(width: 4, height: 4),
          ),
        ),
      ),
    );
    expect(find.byType(RawImage), findsOneWidget);
    hold.clear();
    expect(hold.frame, isNull);
    expect(painted.debugDisposed, isFalse);
    await tester.pump();
    expect(find.byType(RawImage), findsNothing);
    expect(painted.debugDisposed, isTrue);
    expect(tester.takeException(), isNull);
    hold.dispose();
  });

  testWidgets('overlay follows the centered video bounds when aspect changes', (
    tester,
  ) async {
    final hold = PlaybackFrameHold();
    final painted = frame();
    await hold.capture(() async => painted);
    const video = Key('video');
    Future<void> show(double? ratio) => tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(),
        child: Center(
          child: SizedBox(
            width: 160,
            height: 100,
            child: FittedBox(
              child: PlaybackFrameSurface(
                hold: hold,
                aspectRatio: ratio,
                child: const SizedBox(key: video),
              ),
            ),
          ),
        ),
      ),
    );
    await show(null);
    final image = find.byType(RawImage);
    expect(tester.getRect(image), tester.getRect(find.byKey(video)));
    expect(tester.widget<RawImage>(image).fit, BoxFit.contain);
    await show(16 / 9);
    expect(tester.getRect(image), tester.getRect(find.byKey(video)));
    expect(tester.widget<RawImage>(image).fit, BoxFit.fill);
    await tester.pumpWidget(const SizedBox.shrink());
    hold.dispose();
    expect(painted.debugDisposed, isFalse);
    await tester.pump();
    expect(painted.debugDisposed, isTrue);
  });
}
