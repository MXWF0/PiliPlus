import 'package:PiliPlus/common/widgets/custom_arc.dart';
import 'package:PiliPlus/common/widgets/g2_shape_border.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class LoadingWidget extends StatelessWidget {
  const LoadingWidget({
    super.key,
    this.msg = 'loading...',
    required this.progress,
  });

  ///loading msg
  final String msg;
  final RxDouble progress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final onSurfaceVariant = colors.onSurfaceVariant;
    final isDark = colors.brightness == Brightness.dark;
    return SurfaceMaterial(
      kind: SurfaceMaterialKind.menu,
      material: Material(
        color: theme.dialogTheme.backgroundColor ?? colors.surface,
        shape: const G2ShapeBorder(radius: 18),
        elevation: 6,
        shadowColor: colors.shadow.withValues(alpha: isDark ? .45 : .18),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 20),
          child: Column(
            spacing: 20,
            mainAxisSize: MainAxisSize.min,
            children: [
              //loading animation
              Obx(
                () => Arc(
                  size: 40,
                  color: onSurfaceVariant,
                  strokeWidth: 3,
                  progress: progress.value,
                ),
              ),
              //msg
              Text(msg, style: TextStyle(color: onSurfaceVariant)),
            ],
          ),
        ),
      ),
    );
  }
}
