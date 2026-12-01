import 'package:PiliPlus/common/widgets/appbar/appbar.dart';
import 'package:PiliPlus/common/widgets/flutter/pop_scope.dart';
import 'package:PiliPlus/common/widgets/flutter/refresh_indicator.dart';
import 'package:PiliPlus/common/widgets/gesture/horizontal_drag_gesture_recognizer.dart';
import 'package:PiliPlus/common/widgets/keep_alive_wrapper.dart';
import 'package:PiliPlus/common/widgets/loading_widget/list_body.dart';
import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/common/widgets/scroll_physics.dart'
    show tabBarScrollPhysics;
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models_new/history/list.dart';
import 'package:PiliPlus/mx/design/mx_floating_island.dart';
import 'package:PiliPlus/mx/design/mx_popover_menu.dart';
import 'package:PiliPlus/mx/design/mx_progressive_app_bar.dart';
import 'package:PiliPlus/pages/history/base_controller.dart';
import 'package:PiliPlus/pages/history/controller.dart';
import 'package:PiliPlus/pages/history/widgets/item.dart';
import 'package:PiliPlus/utils/extension/scroll_controller_ext.dart';
import 'package:PiliPlus/utils/grid.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key, this.type});

  final String? type;

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage>
    with AutomaticKeepAliveClientMixin, GridMixin {
  late final HistoryController _historyController;
  final ValueNotifier<double> _headerProgress = ValueNotifier(0.0);

  @override
  void initState() {
    super.initState();
    _historyController = Get.put(
      HistoryController(widget.type),
      tag: widget.type ?? 'all',
    );
  }

  HistoryController currCtr([int? index]) {
    try {
      index ??= _historyController.tabController!.index;
      if (index != 0) {
        return Get.find<HistoryController>(
          tag: _historyController.tabs[index - 1].type,
        );
      }
    } catch (_) {}
    return _historyController;
  }

  bool _onHeaderScroll(ScrollNotification notification) {
    if (widget.type == null &&
        _historyController.tabs.isEmpty &&
        notification.depth == 0 &&
        notification.metrics.axis == Axis.vertical) {
      final next = (notification.metrics.pixels / 32.0).clamp(0.0, 1.0);
      if ((_headerProgress.value - next).abs() > 0.002) {
        _headerProgress.value = next;
      }
    }
    return false;
  }

  @override
  void dispose() {
    _headerProgress.dispose();
    Get.delete<HistoryBaseController>();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final padding = MediaQuery.viewPaddingOf(context);
    Widget child = refreshIndicator(
      onRefresh: _historyController.onRefresh,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        controller: _historyController.scrollController,
        slivers: [
          if (widget.type == null)
            Obx(
              () => SliverPadding(
                padding: EdgeInsets.only(
                  top: _historyController.tabs.isEmpty
                      ? MxProgressiveScaffold.topInsetOf(context)
                      : 0,
                ),
              ),
            ),
          SliverPadding(
            padding: EdgeInsets.only(
              top: 7,
              bottom: padding.bottom + 100,
            ),
            sliver: Obx(
              () => _buildBody(_historyController.loadingState.value),
            ),
          ),
        ],
      ),
    );
    if (widget.type != null) {
      return child;
    }
    return Obx(
      () {
        final enableMultiSelect =
            _historyController.baseCtr.enableMultiSelect.value;
        return popScope(
          canPop: !enableMultiSelect,
          onPopInvokedWithResult: (didPop, result) {
            if (enableMultiSelect) {
              currCtr().handleSelect();
            }
          },
          child: SimpleScaffold(
            extendBodyBehindAppBar: true,
            appBar: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  bottom: -28,
                  child: IgnorePointer(
                    child: MxProgressiveBlurBackdrop(
                      progressListenable: _headerProgress,
                    ),
                  ),
                ),
                MultiSelectAppBarWidget(
                  visible: enableMultiSelect,
                  ctr: currCtr(),
                  child: _buildAppBar,
                ),
              ],
            ),
            body: NotificationListener<ScrollNotification>(
              onNotification: _onHeaderScroll,
              child: Obx(() {
                final tabs = _historyController.tabs;
                if (tabs.isEmpty) {
                  return Padding(
                    padding: .only(left: padding.left, right: padding.right),
                    child: child,
                  );
                }
                return Padding(
                  padding: .only(
                    top: MxProgressiveScaffold.topInsetOf(context),
                    left: padding.left,
                    right: padding.right,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ?_buildPauseTip,
                      TabBar(
                        controller: _historyController.tabController,
                        onTap: (index) {
                          if (!_historyController
                              .tabController!
                              .indexIsChanging) {
                            currCtr().scrollController.animToTop();
                          } else {
                            if (enableMultiSelect) {
                              currCtr(
                                _historyController.tabController!.previousIndex,
                              ).handleSelect();
                            }
                          }
                        },
                        tabs: [
                          const Tab(text: '全部'),
                          ...tabs.map((item) => Tab(text: item.name)),
                        ],
                      ),
                      Expanded(
                        child: TabBarView(
                          physics: enableMultiSelect
                              ? const NeverScrollableScrollPhysics()
                              : tabBarScrollPhysics,
                          controller: _historyController.tabController,
                          horizontalDragGestureRecognizer:
                              CustomHorizontalDragGestureRecognizer.new,
                          children: [
                            KeepAliveWrapper(child: child),
                            ...tabs.map(
                              (item) => HistoryPage(type: item.type),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ),
          ),
        );
      },
    );
  }

  AppBar get _buildAppBar {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final canPop = ModalRoute.of(context)?.impliesAppBarDismissal == true;
    return AppBar(
      title: const Text('观看记录'),
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      automaticallyImplyLeading: false,
      leadingWidth: canPop ? 60 : null,
      leading: canPop
          ? const Padding(
              padding: EdgeInsetsDirectional.only(start: 12),
              child: Center(child: MxBackIsland()),
            )
          : null,
      titleSpacing: canPop ? null : 16,
      systemOverlayStyle: isDark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      actions: [
        MxCapsuleIsland(
          children: [
            MxIslandAction(
              tooltip: '搜索',
              onPressed: () => Get.toNamed('/historySearch'),
              icon: const Icon(Icons.search_outlined),
            ),
            Builder(
              builder: (btnContext) => MxIslandAction(
                tooltip: MaterialLocalizations.of(btnContext).showMenuTooltip,
                icon: const Icon(Icons.more_vert),
                onPressed: () {
                  final paused = _historyController.baseCtr.pauseStatus.value;
                  showMxPopoverMenu<int>(
                    context: btnContext,
                    anchor: mxAnchorFromContext(btnContext),
                    items: [
                      MxMenuOption(
                        value: 0,
                        label: !paused ? '暂停观看记录' : '恢复观看记录',
                        leading: Icon(
                          !paused
                              ? Icons.pause_circle_outline
                              : Icons.play_circle_outline,
                        ),
                        onTap: () =>
                            _historyController.baseCtr.onPauseHistory(context),
                      ),
                      MxMenuOption(
                        value: 1,
                        label: '清空观看记录',
                        destructive: true,
                        leading: const Icon(Icons.delete_sweep_outlined),
                        onTap: () => _historyController.baseCtr.onClearHistory(
                          context,
                          () {
                            _historyController.loadingState.value =
                                const Success(null);
                            if (_historyController.tabController != null) {
                              for (final item in _historyController.tabs) {
                                try {
                                  Get.find<HistoryController>(
                                    tag: item.type,
                                  ).loadingState.value = const Success(
                                    null,
                                  );
                                } catch (_) {}
                              }
                            }
                          },
                        ),
                      ),
                      MxMenuOption(
                        value: 2,
                        label: '删除已看记录',
                        leading: const Icon(Icons.cleaning_services_outlined),
                        onTap: currCtr().onDelViewedHistory,
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
        const SizedBox(width: 14),
      ],
    );
  }

  Widget _buildBody(LoadingState<List<HistoryItemModel>?> loadingState) {
    return SliverListBody(
      controller: _historyController,
      state: loadingState,
      loading: gridSkeleton,
      emptyMessage: '暂无观看记录',
      builder: (response) => SliverGrid.builder(
        gridDelegate: gridDelegate,
        itemBuilder: (context, index) {
          if (index == response.length - 1) {
            _historyController.onLoadMore();
          }
          final item = response[index];
          return HistoryItem(
            item: item,
            ctr: _historyController,
            onDelete: (kid, business) => _historyController.delHistory(item),
          );
        },
        itemCount: response.length,
      ),
    );
  }

  PreferredSizeWidget? get _buildPauseTip {
    if (_historyController.baseCtr.pauseStatus.value) {
      final theme = Theme.of(context).colorScheme;
      return PreferredSize(
        preferredSize: const Size.fromHeight(38),
        child: Container(
          height: 38,
          color: theme.secondaryContainer.withValues(alpha: 0.8),
          padding: const EdgeInsets.only(left: 16, right: 6),
          child: Row(
            children: [
              Expanded(
                child: Text.rich(
                  strutStyle: const StrutStyle(height: 1, leading: 0),
                  style: TextStyle(
                    height: 1,
                    color: theme.onSecondaryContainer,
                  ),
                  TextSpan(
                    children: [
                      WidgetSpan(
                        alignment: PlaceholderAlignment.middle,
                        child: Icon(
                          Icons.info_outline,
                          size: 18,
                          color: theme.onSecondaryContainer,
                        ),
                      ),
                      const TextSpan(text: ' 历史记录功能已关闭'),
                    ],
                  ),
                ),
              ),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _historyController.baseCtr.onPauseHistory(context),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 6,
                    horizontal: 10,
                  ),
                  child: Text(
                    '点击开启',
                    strutStyle: const StrutStyle(height: 1, leading: 0),
                    style: TextStyle(height: 1, color: theme.primary),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return null;
  }

  @override
  bool get wantKeepAlive => widget.type != null;
}
