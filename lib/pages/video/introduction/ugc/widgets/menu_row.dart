import 'package:PiliPlus/common/widgets/g2_shape_border.dart';
import 'package:PiliPlus/mx/design/weeko_style.dart';
import 'package:PiliPlus/utils/feed_back.dart';
import 'package:material_ui/material_ui.dart';

class ActionRowLineItem extends StatelessWidget {
  const ActionRowLineItem({
    super.key,
    required this.selectStatus,
    this.onTap,
    this.text,
    this.iconData,
    this.icon,
  });
  final bool selectStatus;
  final VoidCallback? onTap;
  final String? text;
  final IconData? iconData;
  final Widget? icon;

  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.of(context);
    const shape = G2ShapeBorder(radius: WeekoStyle.controlRadius);
    final fgColor = selectStatus
        ? colorScheme.primary
        : colorScheme.onSurfaceVariant;
    return Material(
      color: selectStatus
          ? WeekoStyle.accentFill(colorScheme)
          : WeekoStyle.tonal(
              colorScheme.surfaceContainerLow,
              colorScheme.onSurface,
              .05,
            ),
      shape: shape,
      clipBehavior: .antiAlias,
      child: InkWell(
        customBorder: shape,
        onTap: () {
          feedBack();
          onTap?.call();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 4,
            children: [
              if (iconData != null)
                Icon(iconData, size: 14, color: fgColor)
              else
                ?icon,
              Text(
                text!,
                style: TextStyle(fontSize: 13, color: fgColor),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ActionIconItem extends StatelessWidget {
  const ActionIconItem({
    super.key,
    required this.tooltip,
    required this.onTap,
    required this.iconData,
  });

  final String tooltip;
  final VoidCallback onTap;
  final IconData iconData;

  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.of(context);
    return Tooltip(
      message: tooltip,
      child: Material(
        color: WeekoStyle.tonal(
          colorScheme.surfaceContainerLow,
          colorScheme.onSurface,
          .05,
        ),
        shape: const CircleBorder(),
        clipBehavior: .antiAlias,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: () {
            feedBack();
            onTap();
          },
          child: Padding(
            padding: const .all(7),
            child: Icon(
              iconData,
              size: 20,
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}
