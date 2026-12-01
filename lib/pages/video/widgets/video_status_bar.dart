import 'package:PiliPlus/common/widgets/simple_app_bar.dart';
import 'package:PiliPlus/utils/extension/theme_ext.dart';
import 'package:material_ui/material_ui.dart';

class VideoStatusBar extends StatelessWidget {
  const VideoStatusBar({
    super.key,
    required this.height,
    required this.brightness,
    required this.background,
    required this.source,
    required this.animation,
    required this.coverTransition,
  });

  final double height;
  final Brightness brightness;
  final Color background;
  final Color source;
  final Animation<double> animation;
  final bool coverTransition;

  // Android animates the system icons independently from Flutter. Keep both
  // icon colors legible while the platform processes the style change.
  static const _handoffColor = Color(0xff757575);
  static const _equalContrast = .17913;
  static const _toHandoff = Interval(0, .28, curve: Curves.easeOut);
  static const _fromHandoff = Interval(.90, 1, curve: Curves.easeIn);

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: animation,
    builder: (context, _) {
      final progress = animation.value;
      final handoff =
          coverTransition &&
          progress > 0 &&
          progress < 1 &&
          source.computeLuminance() >= _equalContrast &&
          background.computeLuminance() < _equalContrast;
      final color = handoff
          ? progress <= .90
                ? Color.lerp(
                    source,
                    _handoffColor,
                    _toHandoff.transform(progress),
                  )!
                : Color.lerp(
                    _handoffColor,
                    background,
                    _fromHandoff.transform(progress),
                  )!
          : Color.lerp(source, background, progress)!;
      final lightBackground = handoff
          ? progress < (animation.status == AnimationStatus.reverse ? .91 : .10)
          : color.computeLuminance() >= _equalContrast;
      final barBrightness = lightBackground
          ? Brightness.light
          : Brightness.dark;
      return SimpleAppBar(
        height: height,
        brightness: brightness,
        backgroundColor: color,
        statusBarBrightness: barBrightness,
        statusBarIconBrightness: barBrightness.reverse,
      );
    },
  );
}
