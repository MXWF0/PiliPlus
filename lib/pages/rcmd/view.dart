import 'dart:math' as math;

import 'package:PiliPlus/common/skeleton/video_card_v.dart';
import 'package:PiliPlus/common/sliver_single_child_delegate.dart';
import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/flutter/refresh_indicator.dart';
import 'package:PiliPlus/common/widgets/loading_widget/list_body.dart';
import 'package:PiliPlus/common/widgets/scroll_under_toolbar.dart';
import 'package:PiliPlus/common/widgets/video_card/video_card_v.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/mx/config/config_bus.dart';
import 'package:PiliPlus/pages/main/controller.dart';
import 'package:PiliPlus/pages/rcmd/controller.dart';
import 'package:PiliPlus/utils/grid.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class RcmdPage extends StatefulWidget {
  const RcmdPage({super.key});

  @override
  State<RcmdPage> createState() => _RcmdPageState();
}

class _RcmdPageState extends State<RcmdPage>
    with AutomaticKeepAliveClientMixin {
  final controller = Get.put(RcmdController());

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    MxConfigScope.watch(context, .feeds);
    final colorScheme = ColorScheme.of(context);
    final child = Container(
      clipBehavior: .hardEdge,
      margin: const .symmetric(horizontal: Style.safeSpace),
      decoration: const BoxDecoration(borderRadius: Style.mdRadius),
      child: refreshIndicator(
        key: controller.refreshKey,
        onRefresh: controller.onRefresh,
        child: CustomScrollView(
          controller: controller.scrollController,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverPadding(
              padding: EdgeInsets.only(
                top:
                    Style.cardSpace +
                    (ToolbarScrollInset.of(context)?.extent ?? 0),
                bottom: 100,
              ),
              sliver: Obx(
                () => _buildBody(colorScheme, controller.loadingState.value),
              ),
            ),
          ],
        ),
      ),
    );
    final showFab = PlatformUtils.isDesktop && Pref.showRefreshFAB;
    final main = Get.find<MainController>();
    final safeBottom = MediaQuery.paddingOf(context).bottom;
    return Stack(
      fit: StackFit.expand,
      children: [
        child,
        Obx(
          () {
            final navigationHeight = main.bottomNavHeight.value;
            final hasFresh = controller.hasFreshRecommendations;
            return ValueListenableBuilder<double?>(
              valueListenable: main.bottomNavVisibility,
              builder: (context, visible, _) {
                final bottom = math.max(
                  safeBottom,
                  navigationHeight * (visible ?? 1),
                );
                return Positioned(
                  right: kFloatingActionButtonMargin,
                  bottom: bottom + kFloatingActionButtonMargin,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      if (hasFresh)
                        ActionChip(
                          label: const Text('有新推荐'),
                          onPressed: controller.showFreshRecommendations,
                        ),
                      if (hasFresh && showFab) const SizedBox(height: 8),
                      if (showFab)
                        FloatingActionButton(
                          tooltip: '刷新',
                          onPressed: controller.toTopAndRefresh,
                          backgroundColor: colorScheme.secondaryContainer,
                          foregroundColor: colorScheme.onSecondaryContainer,
                          child: const Icon(Icons.refresh),
                        ),
                    ],
                  ),
                );
              },
            );
          },
        ),
      ],
    );
  }

  SliverGridDelegateWithExtentAndRatio get gridDelegate =>
      SliverGridDelegateWithExtentAndRatio(
        mainAxisSpacing: Style.cardSpace,
        crossAxisSpacing: Style.cardSpace,
        maxCrossAxisExtent: Pref.recommendCardWidth,
        childAspectRatio: Style.aspectRatio,
        mainAxisExtent: MediaQuery.textScalerOf(context).scale(90),
      );

  Widget _buildBody(
    ColorScheme colorScheme,
    LoadingState<List<dynamic>?> loadingState,
  ) {
    return SliverListBody(
      controller: controller,
      state: loadingState,
      loading: _buildSkeleton,
      emptyMessage: '暂时没有推荐内容',
      builder: (response) => SliverGrid.builder(
        gridDelegate: gridDelegate,
        itemBuilder: (context, index) {
          if (index == response.length - 1) {
            controller.onLoadMore();
          }
          if (controller.lastRefreshAt != null) {
            if (controller.lastRefreshAt == index) {
              return GestureDetector(
                onTap: () => controller
                  ..animateToTop()
                  ..onRefresh(),
                child: Card(
                  child: Container(
                    alignment: Alignment.center,
                    padding: const .symmetric(horizontal: 10),
                    child: Text(
                      '上次看到这里\n点击刷新',
                      textAlign: .center,
                      style: TextStyle(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              );
            }
            final actualIndex = index > controller.lastRefreshAt!
                ? index - 1
                : index;
            return VideoCardV(
              isHomeFeed: true,
              coverMotion: true,
              videoItem: response[actualIndex],
              onRemove: () {
                if (controller.lastRefreshAt != null &&
                    actualIndex < controller.lastRefreshAt!) {
                  controller.lastRefreshAt = controller.lastRefreshAt! - 1;
                }
                controller.loadingState
                  ..value.data!.removeAt(actualIndex)
                  ..refresh();
              },
            );
          } else {
            return VideoCardV(
              isHomeFeed: true,
              coverMotion: true,
              videoItem: response[index],
              onRemove: () => controller.loadingState
                ..value.data!.removeAt(index)
                ..refresh(),
            );
          }
        },
        itemCount: controller.lastRefreshAt != null
            ? response.length + 1
            : response.length,
      ),
    );
  }

  Widget get _buildSkeleton => SliverGrid(
    gridDelegate: gridDelegate,
    delegate: const SliverSingleChildDelegate(
      count: 10,
      child: VideoCardVSkeleton(),
    ),
  );
}
