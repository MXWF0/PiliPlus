import 'dart:async';
import 'dart:ui' as ui;

import 'package:PiliPlus/mx/player/playback_frame_hold.dart';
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
}
