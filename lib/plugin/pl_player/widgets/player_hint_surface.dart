import 'package:PiliPlus/common/widgets/advanced_materials.dart';
import 'package:PiliPlus/common/widgets/g2_shape_border.dart';
import 'package:PiliPlus/utils/theme_utils.dart';
import 'package:material_ui/material_ui.dart';

class PlayerHintSurface extends StatelessWidget {
  const PlayerHintSurface({
    super.key,
    required this.padding,
    required this.child,
    this.radius = 64,
  });

  final EdgeInsetsGeometry padding;
  final Widget child;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark
        ? theme
        : ThemeUtils.darkTheme;
    return Theme(
      data: AdvancedMaterials.playerTheme(
        dark,
        enabled: AdvancedMaterials.isEnabled(context),
      ),
      child: SurfaceMaterial(
        kind: SurfaceMaterialKind.menu,
        material: Material(
          color: AdvancedMaterials.playerMenuColor,
          shape: G2ShapeBorder(radius: radius),
          clipBehavior: Clip.antiAlias,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}
