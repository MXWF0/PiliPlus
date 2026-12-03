import 'dart:io';

import 'package:PiliPlus/common/widgets/floating_navigation_bar.dart';
import 'package:PiliPlus/models/common/nav_bar_config.dart';
import 'package:PiliPlus/models/user/info.dart';
import 'package:PiliPlus/mx/navigation/destination_view.dart';
import 'package:PiliPlus/pages/main/controller.dart';
import 'package:PiliPlus/pages/mall/navigation.dart';
import 'package:PiliPlus/services/account_service.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('the electronic ticket shortcut and supported ticket routes agree', () {
    expect(
      MallNavigation.pageKind(
        Uri.parse(MallTicketDestination.electronicTicket.url),
      ),
      MallPageKind.ticketOrder,
    );
    for (final url in [
      'https://mall.bilibili.com/neul-next/ticket/eTicket.html?order_id=42',
      'https://show.bilibili.com/m/platform/eticket.html?orderId=42',
      'https://mall.bilibili.com/neul-next/index.html?page=ticket_eTicket',
    ]) {
      final kind = MallNavigation.pageKind(Uri.parse(url));
      expect(kind, MallPageKind.webTicket);
      expect(MallNavigation.supportsTicketHighlight(kind), isTrue);
    }
    expect(
      MallNavigation.supportsTicketHighlight(MallPageKind.orderDetail),
      isTrue,
    );
    expect(
      MallNavigation.supportsTicketHighlight(MallPageKind.receiving),
      isFalse,
    );
  });

  test('account ticket landing needs order context to open its detail', () {
    final empty = Uri.parse(
      'https://mall.bilibili.com/neul-next/ticket/eTicket.html?noTitleBar=1',
    );
    final ticket = empty.replace(queryParameters: {'order_id': '42'});
    expect(
      MallNavigation.accountNavigation(empty),
      MallNavigation.ticketOrders,
    );
    expect(MallNavigation.accountNavigation(ticket), ticket);
    final hashTicket = empty.replace(fragment: '/ticket?order_id=42');
    expect(MallNavigation.accountNavigation(hashTicket), hashTicket);
  });

  test('shared Mall router paths resolve known page families and receiving status', () {
    for (final path in ['/neul/index.html', '/neul-next/index.html']) {
      for (final (page, kind) in [
        ('mall_orderlist', MallPageKind.ticketOrder),
        ('order_detail', MallPageKind.orderDetail),
        ('aftersale_listRefund', MallPageKind.aftersale),
        ('address_list', MallPageKind.address),
        ('ticket_eTicket', MallPageKind.webTicket),
      ]) {
        expect(
          MallNavigation.pageKind(
            Uri.https('mall.bilibili.com', path, {'page': page}),
          ),
          kind,
        );
      }
    }
    final orders = Uri.parse('https://mall.bilibili.com/orderlist.html');
    final receiving = orders.replace(queryParameters: {'hashstatus': '3'});
    expect(MallNavigation.pageKind(receiving), MallPageKind.receiving);
    expect(MallNavigation.opensSecondary(orders, receiving), isFalse);
    expect(MallNavigation.opensSecondary(receiving, orders), isFalse);
    expect(
      MallNavigation.pageKind(
        Uri.parse(
          'https://mall.bilibili.com/neul-next/index.html?page=campaign_order',
        ),
      ),
      isNull,
    );
  });

  test(
    'share links carry only the public route and product or event identifier',
    () {
      final product = Uri.parse(
        'https://mall.bilibili.com/neul-next/detailuniversal/detail.html?itemsId=42&page=detailuniversal_detail&source=from_cart&token=private#internal',
      );
      expect(
        MallNavigation.shareLink(product).toString(),
        'https://mall.bilibili.com/neul-next/detailuniversal/detail.html?page=detailuniversal_detail&itemsId=42',
      );
      final event = Uri.parse(
        'https://show.bilibili.com/h5/detail.html?id=42&orderId=123&token=private#internal',
      );
      expect(
        MallNavigation.shareLink(event).toString(),
        'https://show.bilibili.com/h5/detail.html?id=42',
      );
      expect(
        MallNavigation.shareLink(
          Uri.parse('https://mall.bilibili.com/orderdetail.html?orderId=123'),
        ),
        isNull,
      );
    },
  );

  test(
    'known ticket aliases and account links stay within their official scope',
    () {
      final activity = Uri.parse(MallTicketDestination.activity.url);
      for (final path in [
        '/neul-next/ticket/detail.html',
        '/mall-dayu/neul-next/ticket/detail.html',
      ]) {
        final ticket = Uri.https('mall.bilibili.com', path, {'id': '123'});
        expect(MallNavigation.pageKind(ticket), MallPageKind.ticketDetail);
        expect(MallNavigation.opensSecondary(activity, ticket), isTrue);
        expect(
          MallNavigation.pageKind(Uri.https('mall.bilibili.com', path)),
          isNull,
        );
      }
      final account = Uri.parse(MallDestination.account.url);
      final order = MallNavigation.ticketOrders;
      final detail = Uri.parse('https://mall.bilibili.com/orderdetail.html');
      final oldTicket = Uri.parse(
        'https://show.bilibili.com/m/platform/eticket.html',
      );
      final webTicket = Uri.parse(
        'https://mall.bilibili.com/neul-next/ticket/eTicket.html',
      );
      expect(MallNavigation.opensSecondary(account, order), isTrue);
      expect(MallNavigation.opensSecondary(order, detail), isFalse);
      expect(MallNavigation.opensSecondary(order, oldTicket), isTrue);
      expect(MallNavigation.pageKind(webTicket), MallPageKind.webTicket);
      expect(MallNavigation.opensSecondary(oldTicket, webTicket), isFalse);
      expect(
        MallNavigation.pageKind(
          Uri.parse('https://service.bilibili.com/v2/chat/h5/index.html'),
        ),
        MallPageKind.service,
      );
      expect(
        MallNavigation.isOfficial(
          Uri.parse('https://service.bilibili.com/unknown'),
        ),
        isFalse,
      );
    },
  );
  test('secondary navigation follows page kinds, not query changes or business redirects', () {
    final home = Uri.parse('https://mall.bilibili.com/');
    final search = Uri.parse(
      'https://mall.bilibili.com/neul-next/index.html?page=flow_searchResult&keyword=A',
    );
    final category = Uri.parse('https://mall.bilibili.com/category.html');
    final list = Uri.parse('https://mall.bilibili.com/list.html?category=1');
    final cart = Uri.parse(MallDestination.cart.url);
    final product = Uri.parse(
      'https://mall.bilibili.com/detail.html?itemsId=10120458',
    );
    expect(MallNavigation.opensSecondary(home, search), isTrue);
    expect(MallNavigation.opensSecondary(home, category), isTrue);
    expect(MallNavigation.opensSecondary(home, cart), isTrue);
    expect(MallNavigation.opensSecondary(search, product), isTrue);
    expect(MallNavigation.opensSecondary(category, list), isFalse);
    expect(
      MallNavigation.opensSecondary(
        search,
        search.replace(
          queryParameters: {
            ...search.queryParameters,
            'keyword': 'B',
            'order': 'price',
          },
        ),
      ),
      isFalse,
    );
    expect(
      MallNavigation.opensSecondary(
        product,
        product.replace(queryParameters: {'itemsId': '2'}),
      ),
      isFalse,
    );
    expect(
      MallNavigation.opensSecondary(
        cart,
        Uri.parse('https://passport.bilibili.com/login'),
      ),
      isFalse,
    );
    expect(
      MallNavigation.pageKind(
        Uri.parse(
          'https://mall.bilibili.com/neul/index.html?page=mall_tryoutmissevanlist',
        ),
      ),
      isNull,
    );
    expect(
      MallNavigation.pageKind(
        Uri.parse('https://show.bilibili.com/h5/detail.html'),
      ),
      isNull,
    );
  });
  test(
    'official ticket list and event details use bounded secondary routes',
    () {
      final activity = Uri.parse(MallTicketDestination.activity.url);
      final showDetail = Uri.parse(
        'https://show.bilibili.com/platform/detail.html?id=113289',
      );
      final mallDetail = Uri.parse(
        'https://mall.bilibili.com/neul-next/ticket-renovation/detail.html?id=1006312&noTitleBar=1',
      );
      final movie = Uri.parse(MallTicketDestination.movie.url);
      final collection = Uri.parse(MallTicketDestination.collection.url);
      final orders = MallNavigation.ticketOrders;
      expect(MallNavigation.pageKind(activity), MallPageKind.ticketActivity);
      expect(MallNavigation.pageKind(showDetail), MallPageKind.ticketDetail);
      expect(MallNavigation.pageKind(mallDetail), MallPageKind.ticketDetail);
      expect(MallNavigation.pageKind(movie), MallPageKind.ticketMovie);
      expect(
        MallNavigation.pageKind(collection),
        MallPageKind.ticketCollection,
      );
      expect(MallNavigation.pageKind(orders), MallPageKind.ticketOrder);
      expect(MallNavigation.opensSecondary(activity, showDetail), isTrue);
      expect(MallNavigation.opensSecondary(activity, mallDetail), isTrue);
      expect(MallNavigation.opensSecondary(activity, collection), isTrue);
      expect(MallNavigation.opensSecondary(activity, orders), isTrue);
      expect(
        MallNavigation.opensSecondary(showDetail, mallDetail),
        isFalse,
      );
      expect(
        MallNavigation.pageKind(
          Uri.parse(
            'https://mall.bilibili.com/neul-next/ticket-renovation/detail.html',
          ),
        ),
        isNull,
      );
      expect(
        MallNavigation.pageKind(
          Uri.parse(
            'https://mall.bilibili.com.evil.example/platform/detail.html?id=1',
          ),
        ),
        isNull,
      );
    },
  );
  test(
    'product routes require the confirmed official host and product template',
    () {
      expect(
        MallNavigation.isProductDetail(
          Uri.parse('https://mall.bilibili.com/detail.html?itemsId=10120458'),
        ),
        isTrue,
      );
      expect(
        MallNavigation.isProductDetail(
          Uri.parse(
            'https://mall.bilibili.com/neul-next/detailuniversal/detail.html?page=detailuniversal_detail&itemsId=10120458',
          ),
        ),
        isTrue,
      );
      for (final url in [
        'https://show.bilibili.com/detail.html?itemsId=1',
        'https://mall.bilibili.com.evil.org/detail.html?itemsId=1',
        'http://mall.bilibili.com/detail.html?itemsId=1',
        'https://mall.bilibili.com/detail.html',
        'https://mall.bilibili.com/neul-next/ticket-renovation/detail.html?itemsId=1',
        'https://passport.bilibili.com/login?itemsId=1',
      ]) {
        expect(MallNavigation.isProductDetail(Uri.parse(url)), isFalse);
      }
    },
  );
  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('piliplus-mall-nav-');
    Hive.init(tempDir.path);
    GStorage.setting = await Hive.openBox('setting');
    GStorage.userInfo = await Hive.openBox<UserInfoData>('userInfo');
    Get.put<AccountService>(AccountService());
  });

  setUp(() => GStorage.setting.clear());

  tearDownAll(() async {
    Get.reset();
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  test('existing navigation IDs stay stable and new installs show mall', () {
    final controller = MainController()..setNavBarConfig();
    expect(NavigationBarType.home.index, 0);
    expect(NavigationBarType.dynamics.index, 1);
    expect(NavigationBarType.mine.index, 2);
    expect(controller.navigationBars, NavigationBarType.defaultOrder);
    expect(controller.floatingNavBar, isTrue);
  });

  test(
    'four fixed destinations keep old page IDs and retain stored user settings',
    () async {
      await GStorage.setting.put(SettingBoxKey.navBarSort, [2, 0, 1]);
      await GStorage.setting.put(SettingBoxKey.defaultHomePage, 2);
      final controller = MainController()..setNavBarConfig();
      expect(controller.navigationBars, NavigationBarType.defaultOrder);
      expect(controller.selectedIndex.value, 3);
      expect(GStorage.setting.get(SettingBoxKey.navBarSort), [2, 0, 1]);

      await GStorage.setting.put(SettingBoxKey.navBarSort, [0, 2]);
      controller.setNavBarConfig();
      expect(controller.navigationBars, NavigationBarType.defaultOrder);
    },
  );

  test('mall can be selected as the default page', () async {
    await GStorage.setting.put(SettingBoxKey.defaultHomePage, 3);
    final controller = MainController()..setNavBarConfig();
    expect(
      controller.navigationBars[controller.selectedIndex.value],
      NavigationBarType.mall,
    );
  });

  testWidgets(
    'bottom navigation skips unvisited pages with animations enabled',
    (
      tester,
    ) async {
      await tester.runAsync(
        () => GStorage.setting.put(SettingBoxKey.mainTabBarView, true),
      );
      final controller = MainController()..setNavBarConfig();
      final builtPages = <int>{};
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Obx(
              () => MxDestinationView(
                destinations: controller.navigationBars,
                selected:
                    controller.navigationBars[controller.selectedIndex.value],
                builder: (context, destination) {
                  final index = controller.navigationBars.indexOf(destination);
                  builtPages.add(index);
                  return Text('page $index');
                },
              ),
            ),
            bottomNavigationBar: Obx(
              () => FloatingNavigationBar(
                onDestinationSelected: controller.setIndex,
                selectedIndex: controller.selectedIndex.value,
                destinations: [
                  for (final page in controller.navigationBars)
                    FloatingNavigationDestination(
                      label: page.label,
                      icon: page.icon,
                    ),
                ],
              ),
            ),
          ),
        ),
      );

      expect(builtPages, {0});
      final home = find.text('page 0');
      final mine = find.text('page 3');
      final initialX = tester.getTopLeft(home).dx;
      await tester.tap(find.text('我的'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 130));
      expect(builtPages, {0, 3});
      final homeX = tester.getTopLeft(home).dx;
      final mineX = tester.getTopLeft(mine).dx;
      expect(homeX, lessThan(initialX));
      expect(mineX, greaterThan(initialX));
      expect(mineX - homeX, tester.getSize(home).width);

      await tester.tap(find.text('首页'));
      await tester.pump();
      expect(tester.getTopLeft(home).dx, closeTo(homeX, .001));
      expect(tester.getTopLeft(mine).dx, closeTo(mineX, .001));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(home).dx, initialX);
      expect(mine, findsNothing);
      expect(builtPages, {0, 3});
    },
  );

  testWidgets(
    'reversal before the first animation tick completes immediately',
    (tester) async {
      final selected = ValueNotifier(0);
      addTearDown(selected.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: ValueListenableBuilder(
            valueListenable: selected,
            builder: (_, value, _) => MxDestinationView(
              destinations: const [0, 1],
              selected: value,
              builder: (_, destination) => Text('page $destination'),
            ),
          ),
        ),
      );
      selected.value = 1;
      await tester.pump();
      selected.value = 0;
      await tester.pump();
      expect(find.text('page 0'), findsOneWidget);
      expect(find.text('page 1'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  test('web history consumes back before changing the selected tab', () async {
    final controller = MainController()..setNavBarConfig();
    final mallIndex = controller.navigationBars.indexOf(NavigationBarType.mall);
    controller.selectedIndex.value = mallIndex;
    var handled = false;
    controller.mallGoBack = () async {
      handled = true;
      return true;
    };
    await controller.onMallBack();
    expect(handled, isTrue);
    expect(controller.selectedIndex.value, mallIndex);
  });

  test('official destinations match and cart rewrite preserves navigation arguments', () {
    for (final destination in MallDestination.values) {
      expect(MallDestination.fromUri(Uri.parse(destination.url)), destination);
    }
    final cart = MallNavigation.normalize(
      Uri.parse(
        'https://mall.bilibili.com/cart.html?noTitleBar=1&foo=a&foo=b#cart',
      ),
    );
    expect(cart.path, '/neul/index.html');
    expect(cart.queryParameters['page'], 'mall_cart');
    expect(cart.queryParametersAll['foo'], ['a', 'b']);
    expect(cart.fragment, 'cart');
    expect(
      MallNavigation.normalize(Uri.parse('https://example.org/cart.html')).path,
      '/cart.html',
    );
  });

  test(
    'verified homepage list alias stays on B-site without widening the official domain boundary',
    () {
      final original = Uri.parse(
        'https://www.biligo.com/list.html?category=1_107&foo=a&foo=b#position',
      );
      final target = MallNavigation.normalize(original);
      expect(target.host, 'mall.bilibili.com');
      expect(target.path, '/list.html');
      expect(target.queryParametersAll, original.queryParametersAll);
      expect(target.fragment, 'position');
      expect(MallNavigation.isOfficial(original), isFalse);
      expect(MallNavigation.isOfficial(target), isTrue);
      for (final value in [
        'https://www.biligo.com/order.html',
        'https://www.biligo.com:8443/list.html',
        'https://www.biligo.com.example.org/list.html',
      ]) {
        expect(MallNavigation.normalize(Uri.parse(value)), Uri.parse(value));
      }
    },
  );

  test(
    'official domain boundary excludes lookalikes and unsupported schemes',
    () {
      expect(
        MallNavigation.isOfficial(Uri.parse('https://mall.bilibili.com/')),
        isTrue,
      );
      expect(
        MallNavigation.isOfficial(
          Uri.parse('https://show.bilibili.com/m/platform/home.html'),
        ),
        isTrue,
      );
      expect(
        MallNavigation.isOfficial(
          Uri.parse('https://mall.bilibili.com.example.org/'),
        ),
        isFalse,
      );
      expect(
        MallNavigation.isOfficial(Uri.parse('http://mall.bilibili.com/')),
        isFalse,
      );
      expect(
        MallNavigation.isOfficial(Uri.parse('javascript:alert(1)')),
        isFalse,
      );
    },
  );
}
