import 'dart:async';
import 'dart:developer' as developer;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

class PlaybackFrameHold extends ChangeNotifier {
  static const fadeDuration = Duration(milliseconds: 140);
  static const _captureBudget = Duration(milliseconds: 150);
  static const _holdLimit = Duration(seconds: 3);

  ui.Image? _frame;
  WidgetsBinding? _frameBinding;
  bool _fading = false;
  int _generation = 0;
  Timer? _deadline, _fade;

  ui.Image? get frame => _frame;
  bool get fading => _fading;

  Future<int?> capture(Future<ui.Image?> Function() screenshot) async {
    final generation = ++_generation;
    _fade?.cancel();
    _deadline?.cancel();
    if (_frame == null) {
      var expired = false;
      final captured = await Future<ui.Image?>.sync(screenshot)
          .then(
            (image) {
              if (!expired && generation == _generation) return image;
              image?.dispose();
              return null;
            },
            onError: (Object error, StackTrace stack) {
              developer.log(
                'Playback frame capture failed',
                error: error,
                stackTrace: stack,
              );
              return null;
            },
          )
          .timeout(
            _captureBudget,
            onTimeout: () {
              expired = true;
              return null;
            },
          );
      if (captured == null) return null;
      if (generation != _generation) {
        captured.dispose();
        return null;
      }
      _frame = captured;
    }
    _fading = false;
    notifyListeners();
    _deadline = Timer(_holdLimit, clear);
    return generation;
  }

  void releaseOn(int generation, Future<void> firstFrame) {
    unawaited(
      firstFrame.then((_) {
        if (generation != _generation || _frame == null) return;
        _fading = true;
        notifyListeners();
        _fade = Timer(fadeDuration, clear);
      }),
    );
  }

  void clear() {
    _generation++;
    _deadline?.cancel();
    _fade?.cancel();
    final previous = _frame;
    if (previous == null) return;
    _frame = null;
    _fading = false;
    final binding = _frameBinding;
    _frameBinding = null;
    notifyListeners();
    _release(previous, binding);
  }

  static void _release(ui.Image image, WidgetsBinding? binding) {
    if (binding == null) {
      image.dispose();
      return;
    }
    binding
      ..addPostFrameCallback((_) => image.dispose())
      ..ensureVisualUpdate();
  }

  @override
  void dispose() {
    _generation++;
    _deadline?.cancel();
    _fade?.cancel();
    if (_frame case final frame?) _release(frame, _frameBinding);
    _frame = null;
    _frameBinding = null;
    super.dispose();
  }
}

class PlaybackFrameSurface extends StatelessWidget {
  const PlaybackFrameSurface({
    super.key,
    required this.hold,
    required this.aspectRatio,
    required this.child,
  });

  final PlaybackFrameHold hold;
  final double? aspectRatio;
  final Widget child;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: hold,
    child: child,
    builder: (context, video) {
      final frame = hold.frame;
      if (frame == null) return video!;
      hold._frameBinding = WidgetsBinding.instance;
      final pixelRatio = MediaQuery.devicePixelRatioOf(context);
      return Stack(
        alignment: Alignment.center,
        children: [
          SizedBox(
            width:
                (aspectRatio == null
                    ? frame.width.toDouble()
                    : frame.height * aspectRatio!) /
                pixelRatio,
            height: frame.height / pixelRatio,
          ),
          Positioned.fill(child: video!),
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedOpacity(
                duration: PlaybackFrameHold.fadeDuration,
                opacity: hold.fading ? 0 : 1,
                child: RawImage(
                  image: frame,
                  alignment: Alignment.center,
                  fit: aspectRatio == null ? BoxFit.contain : BoxFit.fill,
                ),
              ),
            ),
          ),
        ],
      );
    },
  );
}
