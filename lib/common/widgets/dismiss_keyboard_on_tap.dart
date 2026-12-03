import 'package:PiliPlus/common/widgets/flutter/text_field/editable_text.dart'
    as rich;
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:material_ui/material_ui.dart';

class DismissKeyboardOnTap extends StatelessWidget {
  const DismissKeyboardOnTap({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => !PlatformUtils.isMobile
      ? child
      : ListenableBuilder(
          listenable: FocusManager.instance,
          child: child,
          builder: (context, child) {
            final focus = FocusManager.instance.primaryFocus;
            final focusedContext = focus?.context;
            final editing =
                focusedContext != null &&
                focusedContext.mounted &&
                (focusedContext.findAncestorWidgetOfExactType<EditableText>() !=
                        null ||
                    focusedContext
                            .findAncestorWidgetOfExactType<
                              rich.EditableText
                            >() !=
                        null);
            return GestureDetector(
              behavior: HitTestBehavior.translucent,
              excludeFromSemantics: true,
              // A tap recognizer would otherwise compete with embedded platform views.
              onTap: editing
                  ? () => FocusManager.instance.primaryFocus?.unfocus()
                  : null,
              child: child,
            );
          },
        );
}
