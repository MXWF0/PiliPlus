import 'package:PiliPlus/mx/design/weeko_style.dart';
import 'package:material_ui/material_ui.dart';

const EdgeInsets _padding = EdgeInsets.symmetric(
  horizontal: WeekoStyle.rowInset,
  vertical: 12,
);

class DialogOption extends StatelessWidget {
  const DialogOption({
    super.key,
    this.onPressed,
    this.child,
  });

  final VoidCallback? onPressed;

  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onPressed,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: WeekoStyle.minActionHeight),
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          widthFactor: 1,
          child: Padding(
            padding: _padding,
            child: child,
          ),
        ),
      ),
    );
  }
}
