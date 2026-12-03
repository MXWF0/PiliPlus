import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

class ThemeReveal extends StatefulWidget {
  const ThemeReveal({super.key, required this.child});

  final Widget child;
  static final appKey = GlobalKey<_ThemeRevealState>();

  static void change(ThemeMode mode, VoidCallback apply) {
    final state = appKey.currentState;
    if (state == null) {
      apply();
    } else {
      state._change(mode, apply);
    }
  }

  @override
  State<ThemeReveal> createState() => _ThemeRevealState();
}

class _ThemeRevealState extends State<ThemeReveal>
    with SingleTickerProviderStateMixin {
  final _surface = GlobalKey();
  final _pointerAge = Stopwatch();
  Offset? _pointer;
  Offset _origin = Offset.zero;
  ui.Image? _previous;
  late final _animation =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 320),
      )..addStatusListener((status) {
        if (status == .completed) setState(_clear);
      });

  void _clear() {
    final image = _previous;
    _previous = null;
    if (image != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => image.dispose());
    }
  }

  void _change(ThemeMode mode, VoidCallback apply) {
    if (_animation.isAnimating) {
      _animation.stop();
      setState(_clear);
      apply();
      return;
    }
    final media = MediaQuery.maybeOf(context);
    if (media == null) {
      apply();
      return;
    }
    final target = switch (mode) {
      .light => Brightness.light,
      .dark => Brightness.dark,
      .system => media.platformBrightness,
    };
    if (target == Theme.of(context).brightness || media.disableAnimations) {
      apply();
      return;
    }
    final surface = _surface.currentContext?.findRenderObject();
    if (surface is! RenderRepaintBoundary ||
        !surface.attached ||
        !surface.hasSize ||
        surface.size.isEmpty) {
      apply();
      return;
    }
    var needsPaint = false;
    assert(() {
      needsPaint = surface.debugNeedsPaint;
      return true;
    }());
    if (needsPaint) {
      apply();
      return;
    }
    final ui.Image image;
    try {
      // Retain native detail up to the memory needed for a 4K snapshot.
      final ratio = math.min(
        media.devicePixelRatio,
        math.sqrt((3840 * 2160) / (surface.size.width * surface.size.height)),
      );
      image = surface.toImageSync(pixelRatio: ratio);
    } catch (error) {
      debugPrint('Theme reveal snapshot: $error');
      apply();
      return;
    }
    setState(() {
      _clear();
      _previous = image;
      _origin = _pointer != null && _pointerAge.elapsedMilliseconds < 800
          ? surface.globalToLocal(_pointer!)
          : surface.size.center(Offset.zero);
    });
    _animation.forward(from: 0);
    apply();
  }

  @override
  void dispose() {
    _animation.dispose();
    _previous?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (event) {
      _pointer = event.position;
      _pointerAge
        ..reset()
        ..start();
    },
    child: Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(key: _surface, child: widget.child),
        if (_previous case final image?)
          Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _ThemeRevealPainter(image, _origin, _animation),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

class _ThemeRevealPainter extends CustomPainter {
  _ThemeRevealPainter(this.image, this.origin, this.progress)
    : super(repaint: progress);

  final ui.Image image;
  final Offset origin;
  final Animation<double> progress;

  @override
  void paint(Canvas canvas, Size size) {
    final dx = math.max(origin.dx.abs(), (size.width - origin.dx).abs());
    final dy = math.max(origin.dy.abs(), (size.height - origin.dy).abs());
    final radius =
        math.sqrt(dx * dx + dy * dy) *
        Curves.easeOutCubic.transform(progress.value);
    final bounds = Offset.zero & size;
    canvas
      ..save()
      ..clipPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(bounds)
          ..addOval(Rect.fromCircle(center: origin, radius: radius)),
      )
      ..drawImageRect(
        image,
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        bounds,
        Paint(),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_ThemeRevealPainter oldDelegate) =>
      image != oldDelegate.image || origin != oldDelegate.origin;
}
