import 'package:PiliPlus/common/widgets/advanced_materials.dart';
import 'package:PiliPlus/common/widgets/floating_navigation_bar.dart';
import 'package:PiliPlus/common/widgets/g2_shape_border.dart';
import 'package:PiliPlus/models/common/nav_bar_config.dart';
import 'package:PiliPlus/mx/design/weeko_style.dart';
import 'package:material_ui/material_ui.dart';

class MxAcrylicPreview extends StatelessWidget {
  const MxAcrylicPreview({
    super.key,
    required this.enabled,
    required this.opacity,
    required this.blur,
  });

  final bool enabled;
  final double opacity;
  final double blur;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Theme(
      data: theme.copyWith(
        extensions: [
          ...theme.extensions.values,
          AdvancedMaterials.theme(
            scheme,
            enabled: enabled,
            opacitySetting: opacity,
            blurRadius: blur,
          ),
        ],
      ),
      child: ExcludeSemantics(
        child: IgnorePointer(
          child: Align(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: ClipPath(
                clipper: const ShapeBorderClipper(
                  shape: G2ShapeBorder(radius: WeekoStyle.smallCardRadius),
                ),
                child: SizedBox(
                  height: 160,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ColoredBox(color: scheme.surface),
                      Padding(
                        padding: const EdgeInsets.all(8),
                        child: Column(
                          spacing: 6,
                          crossAxisAlignment: .stretch,
                          children: [
                            _PreviewStrip(
                              colors: [
                                scheme.primaryContainer,
                                scheme.tertiaryContainer,
                              ],
                            ),
                            _PreviewStrip(
                              colors: [
                                scheme.inverseSurface,
                                scheme.secondaryContainer,
                                scheme.primary,
                              ],
                            ),
                          ],
                        ),
                      ),
                      Align(
                        alignment: Alignment.bottomCenter,
                        child: MediaQuery.removeViewPadding(
                          context: context,
                          removeBottom: true,
                          child: FloatingNavigationBar(
                            destinations: [
                              for (final item in [
                                NavigationBarType.home,
                                NavigationBarType.dynamics,
                                NavigationBarType.mine,
                              ])
                                FloatingNavigationDestination(
                                  label: item.label,
                                  icon: item.icon,
                                  selectedIcon: item.selectIcon,
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PreviewStrip extends StatelessWidget {
  const _PreviewStrip({required this.colors});

  final List<Color> colors;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Row(
      spacing: 6,
      crossAxisAlignment: .stretch,
      children: [
        for (final color in colors)
          Expanded(
            child: DecoratedBox(
              decoration: ShapeDecoration(
                color: color,
                shape: const G2ShapeBorder(radius: WeekoStyle.controlRadius),
              ),
            ),
          ),
      ],
    ),
  );
}
