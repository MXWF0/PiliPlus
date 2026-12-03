import 'dart:io';
import 'dart:typed_data';

import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/models/common/nav_bar_config.dart';
import 'package:PiliPlus/mx/config/config_bus.dart';
import 'package:PiliPlus/mx/config/navigation_order.dart';
import 'package:PiliPlus/models/user/info.dart';
import 'package:PiliPlus/mx/stats/watch_stats_store.dart';
import 'package:PiliPlus/pages/setting/widgets/switch_item.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/accounts/account.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:dio_http2_adapter/dio_http2_adapter.dart';
import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _HttpClient extends Fake implements HttpClient {
  @override
  Duration idleTimeout = Duration.zero;
  @override
  bool autoUncompress = true;
  @override
  String Function(Uri)? findProxy;
  @override
  bool Function(X509Certificate, String, int)? badCertificateCallback;
}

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
      final http11 = Request.http11Dio;
      final oldFallback = http11.httpClientAdapter;
      client.options.headers['x-test-header'] = 'present';
      await GStorage.putSetting(SettingBoxKey.retryCount, 1);
      expect(client.httpClientAdapter, same(adapter));
      await GStorage.putSetting(SettingBoxKey.enableHttp2, false);
      expect(client.httpClientAdapter, isNot(isA<Http2Adapter>()));
      expect(Request.http11Dio, same(client));
      expect(http11.options.headers, client.options.headers);
      await expectLater(
        oldFallback.fetch(RequestOptions(), null, null),
        throwsStateError,
      );
    },
  );

  test('proxy addresses do not implicitly disable TLS verification', () async {
    Request();
    await GStorage.putSetting(SettingBoxKey.enableHttp2, false);
    await GStorage.putSetting(SettingBoxKey.systemProxyHost, '127.0.0.1');
    await GStorage.putSetting(SettingBoxKey.systemProxyPort, '80');
    await GStorage.putSetting(SettingBoxKey.badCertificateCallback, false);
    await GStorage.putSetting(SettingBoxKey.enableSystemProxy, true);
    _HttpClient createClient() => HttpOverrides.runZoned(
      () =>
          (Request.dio.httpClientAdapter as IOHttpClientAdapter)
                  .createHttpClient!()
              as _HttpClient,
      createHttpClient: (_) => _HttpClient(),
    );
    final https = Uri.parse('https://example.com');
    var client = createClient();
    expect(client.findProxy!(https), 'PROXY 127.0.0.1:80');
    expect(client.badCertificateCallback, isNull);
    await GStorage.putSetting(SettingBoxKey.badCertificateCallback, true);
    expect(createClient().badCertificateCallback, isNotNull);
    for (final value in ['0', '-1', '65536']) {
      await GStorage.putSetting(SettingBoxKey.systemProxyPort, value);
      client = createClient();
      expect(client.findProxy, isNull);
    }
    await GStorage.putSetting(SettingBoxKey.systemProxyPort, '8080');
    await GStorage.putSetting(SettingBoxKey.systemProxyHost, '[::invalid]');
    expect(createClient().findProxy, isNull);
    await GStorage.putSetting(SettingBoxKey.systemProxyHost, '::1');
    expect(createClient().findProxy!(https), 'PROXY [::1]:8080');
    await GStorage.putSetting(SettingBoxKey.badCertificateCallback, false);
    await GStorage.putSetting(SettingBoxKey.enableSystemProxy, false);
  });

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

  test(
    'clearing all app data notifies each domain after the boxes are cleared',
    () async {
      GStorage.userInfo = await Hive.openBox<UserInfoData>(
        'userInfo',
        bytes: Uint8List(0),
      );
      GStorage.historyWord = await Hive.openBox(
        'historyWord',
        bytes: Uint8List(0),
      );
      GStorage.localCache = await Hive.openBox(
        'localCache',
        bytes: Uint8List(0),
      );
      GStorage.watchProgress = await Hive.openBox<int>(
        'watchProgress',
        bytes: Uint8List(0),
      );
      Accounts.account = await Hive.openBox<LoginAccount>(
        'account',
        bytes: Uint8List(0),
      );
      await Hive.openBox(WatchStatsStore.boxName, bytes: Uint8List(0));
      Request();
      final stub = InterceptorsWrapper(
        onRequest: (options, handler) => handler.resolve(
          Response(requestOptions: options, data: {'code': 0}),
        ),
      );
      Request.dio.interceptors.insert(0, stub);
      addTearDown(() => Request.dio.interceptors.remove(stub));
      await GStorage.setting.put(SettingBoxKey.floatingNavBar, false);
      await GStorage.video.put('sample', 1);
      final before = [
        for (final domain in MxConfigDomain.values) bus.revision(domain).value,
      ];
      final nav = bus.revision(.navigation);
      void check() {
        expect(GStorage.setting, isNotNull);
        expect(GStorage.setting.toMap(), isEmpty);
        expect(GStorage.video.toMap(), isEmpty);
      }

      nav.addListener(check);
      addTearDown(() => nav.removeListener(check));
      await GStorage.clear();
      for (final (index, domain) in MxConfigDomain.values.indexed) {
        expect(bus.revision(domain).value, before[index] + 1);
      }
    },
  );
}
