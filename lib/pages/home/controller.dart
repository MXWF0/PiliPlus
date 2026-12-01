import 'dart:async';
import 'dart:math';

import 'package:PiliPlus/http/api.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/models/common/home_tab_type.dart';
import 'package:PiliPlus/mx/config/navigation_order.dart';
import 'package:PiliPlus/pages/common/common_controller.dart';
import 'package:PiliPlus/services/account_service.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/wbi_sign.dart';
import 'package:collection/collection.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class HomeController extends GetxController
    with GetTickerProviderStateMixin, ScrollOrRefreshMixin {
  late List<HomeTabType> tabs;
  late TabController tabController;

  RxBool? showTopBar;
  late bool hideTopBar;
  final _instantTop = true.obs;

  bool enableSearchWord = Pref.enableSearchWord;
  late final RxString defaultSearch = ''.obs;
  late int lateCheckSearchAt = 0;

  ScrollOrRefreshMixin get controller => tabs[tabController.index].ctr();

  @override
  ScrollController get scrollController => controller.scrollController;

  AccountService accountService = Get.find<AccountService>();

  @override
  void onInit() {
    super.onInit();

    _configureTopBar();

    if (enableSearchWord) {
      lateCheckSearchAt = DateTime.now().millisecondsSinceEpoch;
      querySearchDefault();
    }

    setTabConfig();
  }

  @override
  Future<void> onRefresh() => controller.onRefresh();

  @override
  Future<void> showRefresh() => controller.showRefresh();

  void _configureTopBar() {
    hideTopBar = !Pref.useSideBar && Pref.hideTopBar;
    showTopBar = hideTopBar && Pref.barHideType == .instant
        ? _instantTop
        : null;
  }

  List<HomeTabType> _readTabs() => mxNavigationOrder(
    GStorage.setting.get(SettingBoxKey.tabBarSort),
    HomeTabType.values,
  );

  void setTabConfig() {
    tabs = _readTabs();

    tabController = TabController(
      initialIndex: max(0, tabs.indexOf(HomeTabType.rcmd)),
      length: tabs.length,
      vsync: this,
    );
  }

  void updateNavigation() {
    _configureTopBar();
    final next = _readTabs();
    if (const ListEquality<HomeTabType>().equals(next, tabs)) return;
    final active = tabs[tabController.index];
    tabController.dispose();
    tabs = next;
    tabController = TabController(
      length: next.length,
      vsync: this,
      initialIndex: max(0, next.indexOf(active)),
    );
  }

  @override
  void dispose() {
    tabController.dispose();
    super.dispose();
  }

  Future<void> querySearchDefault() async {
    try {
      final res = await Request().get(
        Api.searchDefault,
        queryParameters: await WbiSign.makSign({'web_location': 333.1365}),
      );
      if (res.data['code'] == 0) {
        defaultSearch.value = res.data['data']?['name'] ?? '';
        // defaultSearch.value = res.data['data']?['show_name'] ?? '';
      }
    } catch (_) {}
  }
}
