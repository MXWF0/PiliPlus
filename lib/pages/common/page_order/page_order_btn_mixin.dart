import 'package:PiliPlus/mx/design/mx_popover_menu.dart';
import 'package:PiliPlus/pages/common/page_order/page_order_mixin.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';
import 'package:material_ui/material_ui.dart';

mixin PageOrderBtnMixin<S extends StatefulWidget, R, T> on State<S> {
  PageOrderMixin<R, T> get controller;

  Widget get pageOrderBtn => Builder(
    builder: (context) => IconButton(
      icon: controller.pageDesc
          ? const Icon(MdiIcons.sortNumericDescending)
          : const Icon(MdiIcons.sortNumericAscending),
      tooltip: '页码顺序',
      onPressed: () {
        showMxPopoverMenu<bool>(
          context: context,
          anchor: mxAnchorFromContext(context),
          selectedValue: controller.pageDesc,
          minWidth: 140,
          maxWidth: 180,
          items: const [
            MxMenuOption(value: false, label: '正序'),
            MxMenuOption(value: true, label: '倒序'),
          ],
        ).then((value) {
          if (value == null || !context.mounted) return;
          controller.updatePageOrder(value);
          (context as Element).markNeedsBuild();
        });
      },
    ),
  );
}
