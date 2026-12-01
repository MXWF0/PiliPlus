import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:material_ui/material_ui.dart';

const Curve _kExpandCurve = Cubic(.20, .78, .25, 1);

enum SearchOpening { immediate }

final class SearchExpansion {
  SearchExpansion({
    required this.source,
    required this.viewport,
    required this.color,
    required this.prompt,
    required this.icon,
    required this.iconColor,
    this.iconData = Icons.search_outlined,
    this.sourceBorder,
  });

  final RRect source;
  final Size viewport;
  final Color color;
  final ({InlineSpan span, Offset baseline, double width, TextScaler scaler})
  prompt;
  final Rect icon;
  final Color iconColor;
  final IconData iconData;
  final BorderSide? sourceBorder;

  final hintKey = GlobalKey();
  final fieldKey = GlobalKey();
  final submitIconKey = GlobalKey();
}

class SearchExpansionTransitionsBuilder extends PageTransitionsBuilder {
  const SearchExpansionTransitionsBuilder({
    this.immediate = false,
    this.staged = false,
  });

  final bool immediate;
  final bool staged;
  static const contentHandoff = Interval(.68, .93, curve: Curves.easeOut);
  static const fieldHandoff = Threshold(.86);
  static const iconHandoff = Interval(.88, .98, curve: Curves.easeOut);

  @override
  Duration get transitionDuration =>
      immediate ? Duration.zero : Duration(milliseconds: staged ? 280 : 210);

  @override
  Duration get reverseTransitionDuration =>
      immediate ? Duration.zero : Duration(milliseconds: staged ? 230 : 170);

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (immediate) return child;
    // GetX also calls this builder for the route underneath the search page.
    if (route.settings.arguments is! SearchExpansion) {
      if (MediaQuery.disableAnimationsOf(context)) return child;
      return AnimatedBuilder(
        animation: secondaryAnimation,
        child: child,
        builder: (context, child) {
          final t = secondaryAnimation.value;
          final progress = Curves.easeOutCubic.transform(t);
          return Stack(
            fit: StackFit.expand,
            children: [
              child!,
              if (t > 0 && t < 1)
                IgnorePointer(
                  child: ColoredBox(
                    color: Colors.black.withValues(alpha: 0.06 * progress),
                  ),
                ),
            ],
          );
        },
      );
    }
    final expansion = route.settings.arguments as SearchExpansion;
    final theme = Theme.of(context);
    final surface = theme.canvasColor;
    final brightness = theme.brightness;
    final viewport = route.navigator!.overlay!.context.findRenderObject()!;
    final direction = Directionality.of(context);
    // Keyboard insets shrink page content independently of the window size.
    if (MediaQuery.sizeOf(context) != expansion.viewport) {
      return FadeTransition(
        opacity: animation,
        child: ColoredBox(color: surface, child: child),
      );
    }
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, child) {
        final t = animation.value;
        final progress = (staged ? Curves.easeInOutCubic : _kExpandCurve)
            .transform(t);
        final clipper = _SearchPanelClipper(expansion.source, t, staged);
        return ClipRRect(
          clipper: clipper,
          child: ColoredBox(
            color: Color.lerp(expansion.color, surface, progress)!,
            child: IgnorePointer(
              ignoring: !animation.isCompleted,
              child: ExcludeSemantics(
                excluding: !animation.isCompleted,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    child!,
                    if (!animation.isCompleted)
                      IgnorePointer(
                        child: CustomPaint(
                          painter: _SearchHeaderPainter(
                            expansion,
                            viewport,
                            direction,
                            brightness,
                            t,
                            progress,
                            clipper,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _SearchHeaderPainter extends CustomPainter {
  const _SearchHeaderPainter(
    this.expansion,
    this.viewport,
    this.direction,
    this.brightness,
    this.time,
    this.progress,
    this.clipper,
  );

  final SearchExpansion expansion;
  final RenderObject viewport;
  final TextDirection direction;
  final Brightness brightness;
  final double time;
  final double progress;
  final _SearchPanelClipper clipper;

  @override
  void paint(Canvas canvas, Size size) {
    final border =
        expansion.sourceBorder ??
        BorderSide(
          color: brightness == Brightness.dark
              ? Colors.white.withValues(alpha: .18)
              : Colors.black.withValues(alpha: .14),
          width: .9,
        );
    final borderAlpha = border.color.a * (1 - progress);
    if (borderAlpha > 0.005) {
      final borderPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = border.width
        ..color = border.color.withValues(alpha: borderAlpha);
      canvas.drawRRect(
        clipper.getClip(size).deflate(border.width / 2),
        borderPaint,
      );
    }

    final source = expansion.prompt;
    final painterOpacity =
        1 -
        (clipper.staged
                ? SearchExpansionTransitionsBuilder.fieldHandoff
                : SearchExpansionTransitionsBuilder.contentHandoff)
            .transform(time);
    final iconOpacity = clipper.staged
        ? 1 - SearchExpansionTransitionsBuilder.iconHandoff.transform(time)
        : painterOpacity;
    if (painterOpacity <= 0.005 && iconOpacity <= 0.005) return;
    final hint = expansion.hintKey.currentContext?.findRenderObject();
    final original = source.span.toPlainText();
    var baseline = source.baseline;
    var width = source.width;

    void paintText(
      String textValue,
      TextStyle? style, {
      double opacity = 1.0,
      required double maxWidth,
    }) {
      final alpha = opacity * painterOpacity;
      if (textValue.isEmpty || alpha <= 0.005) return;
      final baseColor = style?.color ?? Colors.black;
      final effectiveStyle = (style ?? const TextStyle()).copyWith(
        color: baseColor.withValues(alpha: baseColor.a * alpha),
      );
      final tp = TextPainter(
        text: TextSpan(text: textValue, style: effectiveStyle),
        textDirection: direction,
        textScaler: source.scaler,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: maxWidth);
      tp.paint(
        canvas,
        baseline -
            Offset(
              0,
              tp.computeDistanceToActualBaseline(TextBaseline.alphabetic),
            ),
      );
      tp.dispose();
    }

    if (hint is RenderParagraph && hint.hasSize) {
      final textProgress = clipper.staged
          ? const Interval(0, .79, curve: Curves.easeInOutCubic).transform(time)
          : progress;
      final targetBaseline = hint.localToGlobal(
        Offset(
          0,
          hint.getDryBaseline(hint.constraints, TextBaseline.alphabetic)!,
        ),
        ancestor: viewport,
      );
      baseline = Offset.lerp(baseline, targetBaseline, textProgress)!;
      width += (hint.size.width - width) * textProgress;
      final fieldContext = expansion.fieldKey.currentContext!;
      final field = fieldContext.widget as TextField;
      final input = field.controller!.text;
      final destination = input.isEmpty ? hint.text.toPlainText() : input;
      final changed = original != destination;
      final targetStyle = input.isNotEmpty && hint.text.style != null
          ? hint.text.style!.copyWith(
              color: Theme.of(fieldContext).colorScheme.onSurface,
            )
          : hint.text.style;
      final style = TextStyle.lerp(
        source.span.style,
        targetStyle,
        textProgress,
      );

      if (!changed) {
        paintText(original, style, maxWidth: width);
      } else {
        if (original.isNotEmpty && time < 0.56) {
          final fadeOut =
              1.0 -
              const Interval(
                0.10,
                0.56,
                curve: Curves.easeInOut,
              ).transform(time);
          paintText(original, style, opacity: fadeOut, maxWidth: width);
        }
        final fadeInStart = original.isEmpty ? 0.04 : 0.28;
        final fadeInEnd = original.isEmpty ? 0.46 : 0.82;
        if (time > fadeInStart) {
          final fadeIn = Interval(
            fadeInStart,
            fadeInEnd,
            curve: Curves.easeOutCubic,
          ).transform(time);
          paintText(destination, style, opacity: fadeIn, maxWidth: width);
        }
      }
    } else {
      paintText(original, source.span.style, maxWidth: width);
    }

    void paintGlyph(
      IconData glyph,
      Rect rect,
      Color color,
      double opacity, {
      double scale = 1.0,
    }) {
      if (opacity <= 0.005) return;
      final tp = TextPainter(
        text: TextSpan(
          text: String.fromCharCode(glyph.codePoint),
          style: TextStyle(
            fontFamily: glyph.fontFamily,
            package: glyph.fontPackage,
            fontSize: rect.width * scale,
            color: color.withValues(alpha: color.a * opacity),
            height: 1,
          ),
        ),
        textDirection: direction,
      )..layout();
      tp.paint(canvas, rect.center - tp.size.center(Offset.zero));
      tp.dispose();
    }

    final iconContext = expansion.submitIconKey.currentContext;
    final iconBox = iconContext?.findRenderObject();
    if (clipper.staged && iconBox is RenderBox && iconBox.hasSize) {
      final travel = const Interval(
        .23,
        .88,
        curve: Curves.easeInOutCubic,
      ).transform(time);
      var icon = Rect.lerp(
        expansion.icon,
        iconBox.localToGlobal(Offset.zero, ancestor: viewport) & iconBox.size,
        travel,
      )!;
      final room = math.max(
        0.0,
        clipper.getClip(size).bottom - icon.bottom - 3,
      );
      icon = icon.shift(
        Offset(0, math.min(room, 6 * math.sin(math.pi * travel))),
      );
      final color = Color.lerp(
        expansion.iconColor,
        IconTheme.of(iconContext!).color ?? expansion.iconColor,
        travel,
      )!;
      final glyphMix = const Interval(.50, .76).transform(time);
      paintGlyph(
        expansion.iconData,
        icon,
        color,
        (1 - glyphMix) * iconOpacity,
      );
      paintGlyph(Icons.search, icon, color, glyphMix * iconOpacity);
      return;
    }

    final srcFade =
        1.0 - const Interval(0.0, 0.38, curve: Curves.easeOut).transform(time);
    paintGlyph(
      expansion.iconData,
      expansion.icon,
      expansion.iconColor,
      srcFade,
      scale: ui.lerpDouble(1.0, 0.85, 1.0 - srcFade)!,
    );
    if (iconBox is RenderBox && iconBox.hasSize) {
      final dstFade = const Interval(
        0.42,
        0.88,
        curve: Curves.easeOut,
      ).transform(time);
      final targetRect =
          iconBox.localToGlobal(Offset.zero, ancestor: viewport) & iconBox.size;
      final targetColor =
          IconTheme.of(iconContext!).color ?? expansion.iconColor;
      paintGlyph(
        Icons.search,
        targetRect,
        targetColor,
        dstFade * painterOpacity,
        scale: ui.lerpDouble(0.85, 1.0, dstFade)!,
      );
    }
  }

  @override
  bool shouldRepaint(_SearchHeaderPainter oldDelegate) =>
      time != oldDelegate.time || expansion != oldDelegate.expansion;
}

class _SearchPanelClipper extends CustomClipper<RRect> {
  const _SearchPanelClipper(this.source, this.time, this.staged);

  final RRect source;
  final double time;
  final bool staged;

  @override
  RRect getClip(Size size) {
    if (time == 0) return source;
    final p = _kExpandCurve.transform(time);
    const ease = Curves.easeInOutCubic;
    // Settle the horizontal bounds before extending the full page vertically.
    final center = staged
        ? const Interval(0, .24, curve: ease).transform(time)
        : 0.0;
    final width = staged
        ? const Interval(.08, .59, curve: ease).transform(time)
        : p;
    final top = staged
        ? const Interval(.24, 1, curve: ease).transform(time)
        : p;
    final bottom = staged
        ? const Interval(.17, 1, curve: ease).transform(time)
        : p;
    final radiusFactor =
        1 -
        (staged
            ? ease.transform(time)
            : const Interval(
                .18,
                1,
                curve: Curves.easeInCubic,
              ).transform(time));
    final rightInset = size.width - source.right;
    final centeredInset = math.min(source.left, rightInset);
    final rect = Rect.fromLTRB(
      ui.lerpDouble(source.left, centeredInset, center)! * (1 - width),
      source.top * (1 - top),
      size.width -
          ui.lerpDouble(rightInset, centeredInset, center)! * (1 - width),
      ui.lerpDouble(source.bottom, size.height, bottom)!,
    );
    return RRect.fromRectAndCorners(
      rect,
      topLeft: source.tlRadius * radiusFactor,
      topRight: source.trRadius * radiusFactor,
      bottomLeft: source.blRadius * radiusFactor,
      bottomRight: source.brRadius * radiusFactor,
    );
  }

  @override
  bool shouldReclip(_SearchPanelClipper oldClipper) =>
      source != oldClipper.source ||
      time != oldClipper.time ||
      staged != oldClipper.staged;
}
