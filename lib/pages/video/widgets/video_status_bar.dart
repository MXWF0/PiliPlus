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
  });

  final double height;
  final Brightness brightness;
  final Color background;
  final Color source;
  final Animation<double> animation;

  // Black and white have equal contrast at this relative luminance.
  static const _equalContrast = .17913;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: animation,
    builder: (context, _) {
      final progress = Curves.easeInOut.transform(animation.value);
      final color = Color.lerp(source, background, progress)!;
      final barBrightness = color.computeLuminance() >= _equalContrast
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
