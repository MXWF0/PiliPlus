import 'dart:typed_data';

import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/models/common/nav_bar_config.dart';
import 'package:PiliPlus/mx/config/config_bus.dart';
import 'package:PiliPlus/mx/config/navigation_order.dart';
import 'package:PiliPlus/pages/setting/widgets/switch_item.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:dio_http2_adapter/dio_http2_adapter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final bus = MxConfigBus.instance;
  setUpAll(() async {
    GStorage.setting = await Hive.openBox('setting', bytes: Uint8List(0));
    GStorage.video = await Hive.openBox('video', bytes: Uint8List(0));
  });
  tearDownAll(Hive.close);

  test(
    'restore advances each domain once after both boxes are committed',
    () async {
      const domains = MxConfigDomain.values;
      final before = [for (final domain in domains) bus.revision(domain).value];
      final navigation = bus.revision(.navigation);
      final observed = <(bool, int?)>[];
      void onNavigation() =>
          observed.add((Pref.floatingNavBar, GStorage.video.get('test')));
      navigation.addListener(onNavigation);
      addTearDown(() => navigation.removeListener(onNavigation));

      await GStorage.importAllJsonSettings({
        'setting': {SettingBoxKey.floatingNavBar: false},
        'video': {'test': 7},
      });
      expect(observed, [(false, 7)]);
      expect([
        for (final (index, domain) in domains.indexed)
          bus.revision(domain).value - before[index],
      ], everyElement(1));

      await expectLater(
        GStorage.importAllJsonSettings({'setting': {}}),
        throwsFormatException,
      );
      expect(observed, hasLength(1));
    },
  );

  testWidgets('switch changes and restores rebuild only subscribed domains', (
    tester,
  ) async {
    var feedBuilds = 0;
    await tester.pumpWidget(
      MaterialApp(
        builder: (_, child) => MxConfigScope(child: child!),
        home: Scaffold(
          body: Column(
            children: [
              const SetSwitchItem(
                title: '悬浮底栏',
                setKey: SettingBoxKey.floatingNavBar,
                defaultVal: true,
              ),
              Builder(
                builder: (context) {
                  MxConfigScope.watch(context, .navigation);
                  return Text(Pref.floatingNavBar ? '悬浮' : '普通');
                },
              ),
              Builder(
                builder: (context) {
                  MxConfigScope.watch(context, .feeds);
                  feedBuilds++;
                  return const SizedBox();
                },
              ),
            ],
          ),
        ),
      ),
    );
    expect(find.text('普通'), findsOneWidget);
    final before = feedBuilds;
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(find.text('悬浮'), findsOneWidget);
    expect(feedBuilds, before);
    await GStorage.importAllJsonSettings({
      'setting': {SettingBoxKey.floatingNavBar: false},
      'video': {},
    });
    await tester.pumpAndSettle();
    expect(find.text('普通'), findsOneWidget);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
    expect(feedBuilds, before + 1);
  });

  test(
    'network changes install the new adapter on the existing client',
    () async {
      Request();
      final client = Request.dio;
      await GStorage.putSetting(SettingBoxKey.enableHttp2, true);
      expect(Request.dio, same(client));
      expect(client.httpClientAdapter, isA<Http2Adapter>());
      final adapter = client.httpClientAdapter;
      await GStorage.putSetting(SettingBoxKey.retryCount, 1);
      expect(client.httpClientAdapter, same(adapter));
      await GStorage.putSetting(SettingBoxKey.enableHttp2, false);
      expect(client.httpClientAdapter, isNot(isA<Http2Adapter>()));
      expect(Request.http11Dio, same(client));
    },
  );

  test(
    'complete reorders keep enum indices and accept legacy three-tab archives',
    () {
      const entries = NavigationBarType.defaultOrder;
      List<NavigationBarType> read(List<int> values) => mxNavigationOrder(
        values,
        NavigationBarType.values,
        fixedOrder: entries,
      );
      expect(read([2, 0, 1]), entries);
      expect(read([2, 0, 3, 1]), [
        NavigationBarType.mine,
        NavigationBarType.home,
        NavigationBarType.mall,
        NavigationBarType.dynamics,
      ]);
    },
  );
}
