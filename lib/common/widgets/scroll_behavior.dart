import 'dart:io' show Platform;

import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:material_ui/material_ui.dart';

const Set<PointerDeviceKind> desktopDragDevices = {
  .touch,
  .mouse,
  .trackpad,
  .stylus,
  .invertedStylus,
  .unknown,
};

class CustomScrollBehavior extends MaterialScrollBehavior {
  const CustomScrollBehavior();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context)
      ? const ClampingScrollPhysics(parent: RangeMaintainingScrollPhysics())
      : const BouncingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(
            parent: RangeMaintainingScrollPhysics(),
          ),
        );

  @override
  Widget buildScrollbar(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => child;

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    if (Platform.isAndroid && !MediaQuery.disableAnimationsOf(context)) {
      return StretchingOverscrollIndicator(
        axisDirection: details.direction,
        clipBehavior: details.decorationClipBehavior ?? .hardEdge,
        child: child,
      );
    }
    return child;
  }

  @override
  Set<PointerDeviceKind> get dragDevices =>
      PlatformUtils.isDesktop ? desktopDragDevices : super.dragDevices;
}

class NoOverscrollIndicator extends CustomScrollBehavior {
  const NoOverscrollIndicator();

  // The outer view hands off unused drag distance to its nested list.
  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context)
      ? super.getScrollPhysics(context)
      : const MaterialScrollBehavior().getScrollPhysics(context);

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => child;
}
