import 'dart:io';

import 'package:PiliPlus/common/skeleton/video_card_v.dart';
import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/dismiss_keyboard_on_tap.dart';

import 'package:PiliPlus/common/widgets/advanced_materials.dart';
import 'package:PiliPlus/common/widgets/flutter/refresh_indicator.dart' as pili;
import 'package:PiliPlus/common/widgets/scroll_behavior.dart';
import 'package:PiliPlus/common/widgets/scroll_under_toolbar.dart';
import 'package:PiliPlus/models/common/home_tab_type.dart';
import 'package:PiliPlus/pages/common/common_page.dart';
import 'package:PiliPlus/common/widgets/sliver/sliver_floating_header.dart';
import 'package:PiliPlus/pages/home/controller.dart';
import 'package:PiliPlus/pages/home/view.dart';
import 'package:PiliPlus/pages/live/controller.dart';
import 'package:PiliPlus/pages/main/controller.dart';
import 'package:PiliPlus/pages/rcmd/controller.dart';
import 'package:PiliPlus/services/account_service.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _Shell extends MainController {
  _Shell({this.sync = false});
  final bool sync;
  @override
  // No network/polling in the shell fixture.
  // ignore: must_call_super
  void onInit() {
    useBottomNav = true;
    showBottomBar = true.obs;
    if (sync) barOffset = 0.0.obs;
  }

  @override
  // ignore: must_call_super
  void onClose() {}
}

class _Account extends AccountService {
  @override
  // ignore: must_call_super
  void onInit() {}
}

class _Home extends HomeController {
  _Home(this.tab);
  final HomeTabType tab;

  @override
  // ignore: must_call_super
  void onInit() {
    hideTopBar = true;
    enableSearchWord = false;
    tabs = [tab];
    tabController = TabController(length: 1, vsync: this);
  }

  @override
  void onClose() {
    tabController.dispose();
    super.onClose();
  }
}

class _Live extends LiveController {
  @override
  // ignore: must_call_super
  void onInit() {}
}

class _Recommendations extends RcmdController {
  @override
  // ignore: must_call_super
  void onInit() {}
}

class _Page extends StatefulWidget {
  const _Page({super.key});
  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends CommonPageState<_Page> {
  final scroll = ScrollController();
  void drag(List<double> deltas, {VoidCallback? afterUpdate}) {
    final drag = scroll.position.drag(
      DragStartDetails(globalPosition: const Offset(100, 300)),
      () {},
    );
    for (final delta in deltas) {
      drag.update(
        DragUpdateDetails(
          globalPosition: const Offset(100, 300),
          delta: Offset(0, -delta),
          primaryDelta: -delta,
        ),
      );
      afterUpdate?.call();
    }
    drag.end(DragEndDetails(primaryVelocity: 0));
  }

  @override
  Widget build(BuildContext context) => onBuild(
    ListView.builder(
      controller: scroll,
      itemExtent: 80,
      itemCount: 100,
      itemBuilder: (_, i) => Text('内容 $i'),
    ),
  );
  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }
}

void main() {
  late Directory temp;
  setUpAll(() async {
    temp = await Directory.systemTemp.createTemp('piliplus-scroll-');
    Hive.init(temp.path);
    GStorage.setting = await Hive.openBox('setting');
  });
  tearDownAll(() async {
    await Hive.close();
    await temp.delete(recursive: true);
  });
  tearDown(Get.reset);

  testWidgets(
    'toolbar drag preserves feed layout and ignores layout-phase notification writes',
    (tester) async {
      final first = TabController(length: 1, vsync: tester);
      final second = TabController(length: 1, vsync: tester);
      final active = ValueNotifier(first);
      final offset = ValueNotifier(0.0);
      addTearDown(first.dispose);
      addTearDown(second.dispose);
      addTearDown(active.dispose);
      addTearDown(offset.dispose);
      var builds = 0;
      var report = true;
      final page = LayoutBuilder(
        builder: (context, constraints) {
          builds++;
          if (report) {
            report = false;
            ScrollMetricsNotification(
              metrics: FixedScrollMetrics(
                minScrollExtent: 0,
                maxScrollExtent: 100,
                pixels: 60,
                viewportDimension: 60,
                axisDirection: AxisDirection.down,
                devicePixelRatio: 1,
              ),
              context: context,
            ).dispatch(context);
          }
          return SizedBox(
            height: ToolbarScrollInset.of(context)!.extent,
            child: const Text('Feed'),
          );
        },
      );
      final scheme = ColorScheme.fromSeed(seedColor: Colors.blue);
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(
            colorScheme: scheme,
            extensions: [AdvancedMaterials.theme(scheme, enabled: true)],
          ),
          home: ValueListenableBuilder(
            valueListenable: active,
            builder: (_, controller, _) => ScrollUnderToolbar(
              extent: 56,
              controller: controller,
              pages: [page],
              underlaps: controller == first ? const {0} : const {},
              leadingSpaces: const {},
              keepBackdropAtTop: true,
              toolbar: const SizedBox.shrink(),
              animateOffset: (build) => ValueListenableBuilder(
                valueListenable: offset,
                builder: (_, value, _) => build(value),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      final before = builds;
      final initialFeedBounds = tester.getRect(find.byType(ToolbarScrollInset));
      for (final next in [10.0, 20.0, 40.0, 56.0, 0.0]) {
        offset.value = next;
        await tester.pump(const Duration(microseconds: 8333));
        expect(
          tester.getRect(find.byType(ToolbarScrollInset)),
          initialFeedBounds,
        );
      }
      expect(builds, before);
      expect(
        tester
            .widget<ToolbarScrollInset>(find.byType(ToolbarScrollInset))
            .extent,
        56,
      );
      active.value = second;
      await tester.pumpAndSettle();
      final content = find.byType(ToolbarScrollInset);
      final resting = tester.getTopLeft(content).dy;
      offset.value = 40;
      await tester.pump();
      expect(tester.getTopLeft(content).dy, resting - 40);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  for (final (tab, materials) in [
    (HomeTabType.rcmd, false),
    (HomeTabType.live, true),
  ]) {
    testWidgets(
      'home $tab with materials=$materials moves once and settles without jumping',
      (tester) async {
        tester.view
          ..physicalSize = const Size(400, 620)
          ..devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        Get.put<AccountService>(_Account());
        final shell = Get.put<MainController>(_Shell(sync: true));
        Get.put<HomeController>(_Home(tab));
        final scroll = tab == HomeTabType.live
            ? Get.put<LiveController>(_Live()).scrollController
            : Get.put<RcmdController>(_Recommendations()).scrollController;
        final scheme = ColorScheme.fromSeed(seedColor: Colors.blue);
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(
              colorScheme: scheme,
              extensions: [AdvancedMaterials.theme(scheme, enabled: materials)],
            ),
            home: const Scaffold(body: HomePage()),
          ),
        );
        await tester.pump();
        final firstCard = find.byType(VideoCardVSkeleton).first;
        final initialTop = tester.getTopLeft(firstCard).dy;
        expect(
          tester
              .widget<ToolbarScrollInset>(find.byType(ToolbarScrollInset))
              .extent,
          0,
        );
        final drag =
            scroll.position.drag(
              DragStartDetails(globalPosition: const Offset(100, 300)),
              () {},
            )..update(
              DragUpdateDetails(
                globalPosition: const Offset(100, 272),
                delta: const Offset(0, -28),
                primaryDelta: -28,
              ),
            );
        await tester.pump();
        expect(scroll.offset, 0);
        expect(shell.barOffset!.value, 28);
        expect(tester.getTopLeft(firstCard).dy, closeTo(initialTop - 28, .01));
        drag.end(DragEndDetails(primaryVelocity: 0));
        await tester.pump();
        var top = tester.getTopLeft(firstCard).dy;
        expect(top, closeTo(initialTop - 28, .01));
        for (var frame = 0; frame < 24; frame++) {
          await tester.pump(const Duration(microseconds: 8333));
          final next = tester.getTopLeft(firstCard).dy;
          expect(next, inInclusiveRange(top - 4, top + .01));
          top = next;
        }
        expect(top, closeTo(initialTop - Style.topBarHeight, .01));
        expect(scroll.offset, 0);
        scroll.jumpTo(80);
        await tester.pump();
        scroll.jumpTo(0);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        expect(shell.barOffset!.value, 0);
        expect(tester.getTopLeft(firstCard).dy, closeTo(initialTop, .01));
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  testWidgets('desktop background taps preserve the current editor focus', (
    tester,
  ) async {
    final focus = FocusNode();
    addTearDown(focus.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DismissKeyboardOnTap(
            child: Column(
              children: [
                TextField(focusNode: focus, onTapOutside: (_) {}),
                const Expanded(
                  child: ColoredBox(
                    color: Colors.white,
                    child: SizedBox.expand(),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byType(TextField));
    await tester.pump();
    expect(focus.hasPrimaryFocus, isTrue);
    await tester.tapAt(const Offset(110, 250));
    await tester.pump();
    expect(focus.hasPrimaryFocus, isTrue);
  }, skip: Platform.isAndroid || Platform.isIOS);

  testWidgets('pull to refresh still triggers through bouncing physics', (
    tester,
  ) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);
    var refreshes = 0;
    await tester.pumpWidget(
      MaterialApp(
        scrollBehavior: const CustomScrollBehavior(),
        home: Scaffold(
          body: pili.RefreshIndicator(
            onRefresh: () async => refreshes++,
            child: ListView(
              controller: controller,
              children: const [Text('短列表')],
            ),
          ),
        ),
      ),
    );
    final drag = await tester.startGesture(const Offset(250, 120));
    await drag.moveBy(const Offset(0, 25));
    await drag.moveBy(const Offset(0, 205));
    await tester.pump();
    expect(controller.offset, lessThan(0));
    expect(refreshes, 0);
    await drag.up();
    await tester.pumpAndSettle();
    expect(refreshes, 1);
    expect(controller.offset, closeTo(0, .01));
  });

  testWidgets(
    'floating list headers do not reappear for a small reverse drag',
    (tester) async {
      final scroll = ScrollController();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CustomScrollView(
              controller: scroll,
              slivers: [
                const SliverFloatingHeaderWidget(
                  backgroundColor: Colors.white,
                  child: SizedBox(height: 80, child: Text('筛选')),
                ),
                SliverList.builder(
                  itemCount: 100,
                  itemBuilder: (_, i) =>
                      SizedBox(height: 80, child: Text('结果 $i')),
                ),
              ],
            ),
          ),
        ),
      );
      scroll.jumpTo(400);
      await tester.pumpAndSettle();
      final drag =
          scroll.position.drag(
            DragStartDetails(globalPosition: const Offset(100, 300)),
            () {},
          )..update(
            DragUpdateDetails(
              globalPosition: const Offset(100, 300),
              delta: const Offset(0, 12),
              primaryDelta: 12,
            ),
          );
      await tester.pump();
      final render = tester.renderObject<RenderSliverFloatingHeader>(
        find.byType(SliverFloatingHeaderWidget, skipOffstage: false),
      );
      expect(render.geometry!.paintExtent, 0);
      drag.update(
        DragUpdateDetails(
          globalPosition: const Offset(100, 300),
          delta: const Offset(0, 48),
          primaryDelta: 48,
        ),
      );
      await tester.pump();
      expect(render.geometry!.paintExtent, greaterThan(0));
      drag.end(DragEndDetails(primaryVelocity: 0));
      await tester.pumpAndSettle();
      scroll.jumpTo(0);
      await tester.pumpAndSettle();
      expect(render.geometry!.paintExtent, 80);
      await tester.pumpWidget(const SizedBox());
      scroll.dispose();
    },
  );

  testWidgets(
    'synchronous bars ignore jitter, keep their position on short reversal, and restore on resume',
    (tester) async {
      Get.put<AccountService>(_Account());
      final shell = Get.put<MainController>(_Shell(sync: true));
      final key = GlobalKey<_PageState>();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: _Page(key: key)),
        ),
      );
      key.currentState!.drag([
        8,
        -6,
        7,
        -10,
      ], afterUpdate: () => expect(shell.barOffset!.value, 0));
      key.currentState!.drag([100]);
      await tester.pumpAndSettle();
      final hidden = shell.barOffset!.value;
      expect(hidden, greaterThan(0));
      key.currentState!.drag([-12]);
      await tester.pumpAndSettle();
      expect(shell.barOffset!.value, hidden);
      final offset = key.currentState!.scroll.offset;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(shell.barOffset!.value, 0);
      expect(key.currentState!.scroll.offset, offset);
    },
  );

  testWidgets(
    'tiny reverse gestures do not reveal shell bars; deliberate reverse and top do',
    (tester) async {
      Get.put<AccountService>(_Account());
      final shell = Get.put<MainController>(_Shell());
      final key = GlobalKey<_PageState>();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: _Page(key: key)),
        ),
      );
      key.currentState!.drag([80]);
      await tester.pumpAndSettle();
      expect(shell.showBottomBar!.value, isFalse);
      key.currentState!.drag([-12]);
      await tester.pumpAndSettle();
      expect(shell.showBottomBar!.value, isFalse);
      key.currentState!.drag([-24, -24]);
      await tester.pumpAndSettle();
      expect(shell.showBottomBar!.value, isTrue);
      key.currentState!.drag([80]);
      await tester.pumpAndSettle();
      key.currentState!.scroll.jumpTo(0);
      await tester.pumpAndSettle();
      expect(shell.showBottomBar!.value, isTrue);
      shell.showBottomBar!.value = false;
      final scrollable = tester.state<ScrollableState>(find.byType(Scrollable));
      OverscrollNotification(
        metrics: scrollable.position,
        context: scrollable.context,
        overscroll: -8,
        dragDetails: DragUpdateDetails(globalPosition: const Offset(100, 300)),
      ).dispatch(scrollable.context);
      expect(shell.showBottomBar!.value, isTrue);
    },
  );

  testWidgets(
    'switching controllers clears the previous tab leading extent',
    (tester) async {
      final first = TabController(length: 1, vsync: tester);
      final second = TabController(length: 1, vsync: tester);
      final active = ValueNotifier(first);
      final offset = ValueNotifier(0.0);
      addTearDown(first.dispose);
      addTearDown(second.dispose);
      addTearDown(active.dispose);
      addTearDown(offset.dispose);

      var toolbarBuilds = 0;

      Widget pageFor(TabController controller) => Builder(
        builder: (context) {
          if (controller == first) {
            ToolbarScrollInset.of(context)!.onLeadingExtent(100);
          }
          ScrollMetricsNotification(
            metrics: FixedScrollMetrics(
              minScrollExtent: 0,
              maxScrollExtent: 400,
              pixels: 36,
              viewportDimension: 200,
              axisDirection: AxisDirection.down,
              devicePixelRatio: 1,
            ),
            context: context,
          ).dispatch(context);
          return SizedBox(
            height: 200,
            child: Text(controller == first ? 'underlap' : 'plain'),
          );
        },
      );

      final scheme = ColorScheme.fromSeed(seedColor: Colors.blue);
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(
            colorScheme: scheme,
            extensions: [AdvancedMaterials.theme(scheme, enabled: true)],
          ),
          home: ValueListenableBuilder(
            valueListenable: active,
            builder: (_, controller, _) => ScrollUnderToolbar(
              extent: 56,
              controller: controller,
              pages: [pageFor(controller)],
              underlaps: const {0},
              leadingSpaces: const {},
              keepBackdropAtTop: false,
              toolbar: const SizedBox.shrink(),
              toolbarAtOffset: (_) {
                toolbarBuilds++;
                return const SizedBox.shrink();
              },
              animateOffset: (build) => ValueListenableBuilder(
                valueListenable: offset,
                builder: (_, value, _) => build(value),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(toolbarBuilds, 1);

      // Underlap tab reported leading=100, so pixels=36 keeps overlap at 0.
      final blurStackFinder = find.descendant(
        of: find.byType(ScrollUnderToolbar),
        matching: find.byWidgetPredicate(
          (widget) => widget.runtimeType.toString() == 'MxContinuousBlurStack',
        ),
      );
      expect(blurStackFinder, findsNothing);

      // Switch controller: stale _leadingExtents[0]=100 must be cleared, so
      // pixels=36 now produces full overlap blur.
      active.value = second;
      await tester.pumpAndSettle();
      expect(blurStackFinder, findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'non-underlap padding reacts without rebuilding a second toolbar',
    (tester) async {
      final controller = TabController(length: 1, vsync: tester);
      final offset = ValueNotifier(0.0);
      addTearDown(controller.dispose);
      addTearDown(offset.dispose);

      var toolbarBuilds = 0;
      final scheme = ColorScheme.fromSeed(seedColor: Colors.blue);
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(
            colorScheme: scheme,
            extensions: [AdvancedMaterials.theme(scheme, enabled: false)],
          ),
          home: ScrollUnderToolbar(
            extent: 56,
            controller: controller,
            pages: const [SizedBox(height: 200, child: Text('plain'))],
            underlaps: const {0},
            leadingSpaces: const {},
            keepBackdropAtTop: true,
            toolbar: const SizedBox.shrink(),
            toolbarAtOffset: (_) {
              toolbarBuilds++;
              return const SizedBox.shrink();
            },
            animateOffset: (build) => ValueListenableBuilder(
              valueListenable: offset,
              builder: (_, value, _) => build(value),
            ),
          ),
        ),
      );
      await tester.pump();
      final initialToolbarBuilds = toolbarBuilds;
      offset.value = 28;
      await tester.pump();
      expect(toolbarBuilds - initialToolbarBuilds, 1);
      final pagePadding = tester.widget<Padding>(
        find
            .ancestor(of: find.text('plain'), matching: find.byType(Padding))
            .first,
      );
      expect(pagePadding.padding.resolve(TextDirection.ltr).top, 28);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
