import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/scroll_intent.dart';
import 'package:PiliPlus/pages/main/controller.dart';

class MallScrollNavigation {
  MallScrollNavigation(this.controller);

  final MainController controller;
  final _intent = ScrollVisibility();

  void reset() => _intent.reset();

  void update(double delta, bool ended, bool atTop) {
    if (!controller.useBottomNav) return;
    final direction = ended
        ? _intent.finish(atTop: atTop)
        : _intent.updateDelta(delta, atTop: atTop);
    if (controller.barOffset case final offset?) {
      if (!ended && controller.bottomBarSettling.value) {
        if (controller.bottomNavVisibility.value case final visibility?) {
          offset.value = (1 - visibility) * Style.topBarHeight;
        }
      }
      controller.bottomBarSettling.value = ended;
      if (ended) {
        offset.value = ScrollVisibility.settledOffset(
          offset.value,
          Style.topBarHeight,
          direction,
        );
      } else if (direction != null) {
        offset.value = (offset.value + delta).clamp(0.0, Style.topBarHeight);
      }
    } else if (direction != null) {
      controller.showBottomBar?.value = direction == .forward;
    }
  }
}
