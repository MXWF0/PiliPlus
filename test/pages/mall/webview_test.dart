import 'dart:async';
import 'dart:convert';
import 'dart:io' show Directory, File, Platform;

import 'package:PiliPlus/models/common/account_type.dart';
import 'package:PiliPlus/mx/design/weeko_style.dart';
import 'package:PiliPlus/mx/mall/browser_fallback.dart';
import 'package:PiliPlus/mx/mall/loading_surface.dart';
import 'package:PiliPlus/mx/mall/toolbar_actions.dart';
import 'package:PiliPlus/pages/main/controller.dart';
import 'package:PiliPlus/pages/mall/view.dart';
import 'package:PiliPlus/services/account_service.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/accounts/account.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/soft_dynamic_colors.dart';
import 'package:PiliPlus/pages/mall/navigation.dart';
import 'package:PiliPlus/pages/mall/webview.dart';
import 'package:PiliPlus/pages/webview/view.dart';
import 'package:flutter/foundation.dart'
    show debugDefaultTargetPlatformOverride;
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:screen_brightness_platform_interface/screen_brightness_platform_interface.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
// The platform interface supplies WakelockPlus's public test hook.
// ignore: depend_on_referenced_packages
import 'package:wakelock_plus_platform_interface/wakelock_plus_platform_interface.dart';

class _Wakelock extends WakelockPlusPlatformInterface {
  final changes = <bool>[];
  Object? enableError;

  @override
  Future<void> toggle({required bool enable}) async {
    changes.add(enable);
    if (enable && enableError != null) throw enableError!;
  }
}

class _Brightness extends ScreenBrightnessPlatform {
  final changes = <String>[];
  Completer<void>? pendingEnable;
  double? overrideBrightness;
  Object? resetError;

  @override
  Future<bool> get hasApplicationScreenBrightnessChanged async =>
      overrideBrightness != null;

  @override
  Future<double> get application async => overrideBrightness!;

  @override
  Future<void> setApplicationScreenBrightness(double brightness) async {
    changes.add('set:$brightness');
    await pendingEnable?.future;
  }

  @override
  Future<void> resetApplicationScreenBrightness() async {
    changes.add('reset');
    if (resetError case final error?) throw error;
  }
}

class _Controller extends PlatformInAppWebViewController {
  _Controller(super.params) : super.implementation();
  final calls = <String>[];
  final loads = <Uri>[];
  final handlers = <String>[];
  final handlerCallbacks = <String, JavaScriptHandlerCallback>{};
  final sources = <String>[];
  bool back = false;
  bool popup = false;
  bool aftersaleTemplate = false;
  String? accountAppShortcut;
  WebHistory? history;
  bool disposed = false;
  int reloads = 0;
  Completer<bool>? pendingBack;
  PlatformException? adaptationFailure;
  PlatformException? backFailure;
  PlatformException? reloadFailure;
  PlatformException? navigationFailure;
  PlatformException? activityFailure;
  final activity = <String>[];
  String get bridgeToken =>
      RegExp(r'const piliMallBridgeToken = "([^"]+)"')
          .firstMatch(events.initialUserScripts!.single.source)![1]!;
  InAppWebViewController get facade =>
      InAppWebViewController.fromPlatform(platform: this);
  PlatformWebViewCreationParams get events => params.webviewParams!;
  @override
  Future<dynamic> evaluateJavascript({
    required String source,
    ContentWorld? contentWorld,
  }) async {
    sources.add(source);
    if (source.contains('__piliMallConfig')) {
      if (adaptationFailure case final failure?) throw failure;
    }
    if (source.contains('dismissOverlay()')) {
      calls.add('popup');
      return popup;
    }
    if (source.contains('activeElement')) calls.add('blur');
    if (source.contains('dataset.ppPage')) return aftersaleTemplate;
    if (source.contains('accountAppShortcut(')) return accountAppShortcut;
    return null;
  }

  @override
  Future<bool> canGoBack() async {
    calls.add('canGoBack');
    if (backFailure case final failure?) throw failure;
    if (pendingBack case final pending?) return pending.future;
    return back;
  }

  @override
  Future<WebHistory?> getCopyBackForwardList() async {
    if (navigationFailure case final failure?) throw failure;
    return history;
  }

  @override
  Future<void> goBack() async {
    calls.add('goBack');
  }

  @override
  Future<void> goBackOrForward({required int steps}) async {
    calls.add('goBackOrForward:$steps');
  }

  @override
  Future<void> clearFocus() async {
    calls.add('clearFocus');
  }

  @override
  Future<void> reload() async {
    reloads++;
    if (reloadFailure case final failure?) throw failure;
  }

  @override
  Future<void> pause() async {
    activity.add('pause');
    if (activityFailure case final failure?) throw failure;
  }

  @override
  Future<void> resume() async {
    activity.add('resume');
    if (activityFailure case final failure?) throw failure;
  }

  @override
  Future<void> stopLoading() async {
    calls.add('stop');
    if (navigationFailure case final failure?) throw failure;
  }

  @override
  Future<void> loadUrl({
    required URLRequest urlRequest,
    Uri? iosAllowingReadAccessTo,
    WebUri? allowingReadAccessTo,
  }) async {
    loads.add(urlRequest.url!.uriValue);
    if (navigationFailure case final failure?) throw failure;
  }

  @override
  void addJavaScriptHandler({
    required String handlerName,
    required JavaScriptHandlerCallback callback,
  }) {
    handlers.add(handlerName);
    handlerCallbacks[handlerName] = callback;
  }

  @override
  void dispose({bool isKeepAlive = false}) {
    disposed = true;
  }
}

class _Platform extends InAppWebViewPlatform {
  final controllers = <_Controller>[];
  final cookies = _CookieStore();

  @override
  PlatformCookieManager createPlatformCookieManager(
    PlatformCookieManagerCreationParams params,
  ) => cookies;

  @override
  PlatformInAppWebViewWidget createPlatformInAppWebViewWidget(
    PlatformInAppWebViewWidgetCreationParams params,
  ) => _WebWidget(params, this);
}

class _CookieStore extends PlatformCookieManager {
  _CookieStore()
    : super.implementation(const PlatformCookieManagerCreationParams());

  final deleted = <String>[];

  @override
  Future<bool> deleteCookies({
    required WebUri url,
    String path = '/',
    String? domain,
    PlatformInAppWebViewController? iosBelow11WebViewController,
    PlatformInAppWebViewController? webViewController,
  }) async {
    deleted.add(url.host);
    return true;
  }

  @override
  Future<bool> setCookie({
    required WebUri url,
    required String name,
    required String value,
    String path = '/',
    String? domain,
    int? expiresDate,
    int? maxAge,
    bool? isSecure,
    bool? isHttpOnly,
    HTTPCookieSameSitePolicy? sameSite,
    PlatformInAppWebViewController? iosBelow11WebViewController,
    PlatformInAppWebViewController? webViewController,
  }) async => true;
}

class _WebWidget extends PlatformInAppWebViewWidget {
  _WebWidget(super.params, this.owner) : super.implementation();
  final _Platform owner;
  @override
  Widget build(BuildContext context) =>
      _NativeStub(key: params.key, params: params, owner: owner);
  @override
  T controllerFromPlatform<T>(PlatformInAppWebViewController controller) =>
      params.controllerFromPlatform!(controller) as T;
  @override
  void dispose() {}
}

class _NativeStub extends StatefulWidget {
  const _NativeStub({super.key, required this.params, required this.owner});
  final PlatformInAppWebViewWidgetCreationParams params;
  final _Platform owner;
  @override
  State<_NativeStub> createState() => _NativeStubState();
}

class _NativeStubState extends State<_NativeStub> {
  late final _Controller controller;
  @override
  void initState() {
    super.initState();
    controller = _Controller(
      PlatformInAppWebViewControllerCreationParams(
        id: widget.owner.controllers.length,
        webviewParams: widget.params,
      ),
    );
    widget.owner.controllers.add(controller);
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => widget.params.onWebViewCreated?.call(controller.facade),
    );
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}

class _AccountService extends AccountService {
  @override
  // The fixture publishes controlled sessions without reading cached user data.
  // ignore: must_call_super
  void onInit() {}
}

class _Shell extends MainController {
  @override
  // This shell fixture does not start polling or allocate a TabController.
  // ignore: must_call_super
  void onInit() {}
  @override
  // ignore: must_call_super
  void onClose() {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory directory;
  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp('piliplus-mall-webview-');
    Hive.init(directory.path);
    GStorage.setting = await Hive.openBox('setting');
    // Serve the real source bytes deterministically inside the fake async zone.
    final assets = <String, ByteData>{};
    for (final name in [
      'adapter.js',
      'home.css',
      'core.css',
      'detail.css',
      'secondary.css',
    ]) {
      final bytes = await File('assets/mall/$name').readAsBytes();
      assets['assets/mall/$name'] = bytes.buffer.asByteData();
    }
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler(
          'flutter/assets',
          (message) async =>
              assets[utf8.decode(
                message!.buffer.asUint8List(
                  message.offsetInBytes,
                  message.lengthInBytes,
                ),
              )],
        );
    rootBundle.clear();
  });
  tearDownAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler('flutter/assets', null);
    rootBundle.clear();
    await Hive.close();
    await directory.delete(recursive: true);
  });
  late _Platform platform;
  late GlobalKey<MallWebViewState> key;
  setUp(() {
    rootBundle.clear();
    platform = _Platform();
    InAppWebViewPlatform.instance = platform;
    key = GlobalKey();
    Get.testMode = true;
  });
  tearDown(Get.reset);
  Widget app({
    double keyboard = 0,
    ThemeData? theme,
    double textScale = 1,
    Uri? initialUrl,
    ValueNotifier<double?>? visibility,
    int depth = 0,
    bool selected = true,
    bool smartDialog = false,
    void Function(double, bool, bool)? onPageScroll,
  }) => GetMaterialApp(
    theme: theme,
    builder: smartDialog ? FlutterSmartDialog.init() : null,
    navigatorObservers: [if (smartDialog) FlutterSmartDialog.observer],
    getPages: [
      GetPage(
        name: '/loginPage',
        page: () => const Scaffold(body: Text('原生登录验证页')),
      ),
    ],
    home: MediaQuery(
      data: MediaQueryData(
        size: const Size(800, 600),
        viewInsets: EdgeInsets.only(bottom: keyboard),
        textScaler: TextScaler.linear(textScale),
      ),
      child: MallWebView(
        key: key,
        initialUrl: initialUrl,
        depth: depth,
        isSelected: selected,
        bottomVisibility: visibility,
        onPageScroll: onPageScroll,
        onRootBack: () {},
        adapterSource: '// adapter fixture',
        homeStyleSource: '/* home style fixture */',
        bottomOverlayInset: 107,
      ),
    ),
  );

  testWidgets(
    'cold start keeps the same toolbar and placeholder while the session prepares',
    (tester) async {
      final pending = Completer<void>();
      Get.put<AccountService>(_AccountService()).webSession.value =
          pending.future;
      Get.put<MainController>(_Shell());
      await tester.pumpWidget(const GetMaterialApp(home: MallPage()));
      await tester.pump();
      expect(find.byType(MallLoadingSurface), findsOneWidget);
      expect(platform.controllers, isEmpty);
      final toolbar = tester.getRect(find.byType(AppBar));

      pending.complete();
      await tester.pumpAndSettle();
      expect(find.byType(MallLoadingSurface), findsOneWidget);
      expect(tester.getRect(find.byType(AppBar)), toolbar);
      final browser = platform.controllers.single;
      browser.events.onLoadStop!(browser.facade, WebUri(MallPage.homeUrl));
      await tester.pumpAndSettle();
      expect(find.byType(MallLoadingSurface), findsNothing);
    },
  );

  testWidgets(
    'progress stays monotonic and a committed page stays visible during refresh',
    (tester) async {
      await tester.pumpWidget(app(theme: ThemeData.dark()));
      await tester.pumpAndSettle();
      final browser = platform.controllers.single;
      final url = WebUri(MallPage.homeUrl);
      final originalView = tester.widget<InAppWebView>(
        find.byType(InAppWebView),
      );
      expect(browser.events.initialSettings!.transparentBackground, isTrue);
      expect(find.byType(MallLoadingSurface), findsOneWidget);
      double? progress() => tester
          .widget<LinearProgressIndicator>(
            find.byType(LinearProgressIndicator),
          )
          .value;
      browser.events.onProgressChanged!(browser.facade, 76);
      await tester.pump();
      expect(progress(), .76);
      browser.events.onProgressChanged!(browser.facade, 40);
      await tester.pump();
      expect(progress(), .76);
      expect(
        tester.widget<InAppWebView>(find.byType(InAppWebView)),
        same(originalView),
      );
      browser.events.onProgressChanged!(browser.facade, 100);
      await tester.pump();
      expect(find.byType(MallLoadingSurface), findsOneWidget);
      expect(progress(), .95);

      browser.events.onPageCommitVisible!(
        browser.facade,
        WebUri('https://mall.bilibili.com/unknown.html'),
      );
      await tester.pumpAndSettle();
      expect(find.byType(MallLoadingSurface), findsOneWidget);
      browser.events.onPageCommitVisible!(browser.facade, url);
      await tester.pumpAndSettle();
      expect(find.byType(MallLoadingSurface), findsNothing);
      expect(progress(), .95);
      browser.events.onLoadStop!(browser.facade, url);
      await tester.pumpAndSettle();
      browser.events.onProgressChanged!(browser.facade, 90);
      await tester.pump();
      expect(find.byType(LinearProgressIndicator), findsNothing);

      await tester.tap(find.byTooltip('刷新商城'));
      browser.events.onLoadStart!(browser.facade, url);
      await tester.pumpAndSettle();
      expect(browser.reloads, 1);
      expect(find.byType(MallLoadingSurface), findsNothing);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      expect(platform.controllers, hasLength(1));
    },
  );

  testWidgets(
    'a verified generic landing updates the native title and shell agreement',
    (tester) async {
      final uri = Uri.parse('https://mall.bilibili.com/neul-next/index.html');
      await tester.pumpWidget(app(initialUrl: uri));
      await tester.pumpAndSettle();
      final browser = platform.controllers.single;
      final report = browser.handlerCallbacks['piliMallPageFamily']!;
      report(['https://mall.bilibili.com/orderlist.html', 'ticket-order']);
      report(['untrusted', uri.toString(), 'address']);
      report([browser.bridgeToken, 'https://other.example/', 'address']);
      await tester.pump();
      expect(find.text('会员购'), findsOneWidget);
      report([browser.bridgeToken, uri.toString(), 'address']);
      await tester.pumpAndSettle();
      expect(find.text('地址管理'), findsOneWidget);
      expect(
        browser.sources.last,
        contains('"family":"address","title":"地址管理"'),
      );
      report([browser.bridgeToken, uri.toString(), '']);
      await tester.pumpAndSettle();
      expect(find.text('会员购'), findsOneWidget);
    },
  );

  testWidgets(
    'public detail toolbar offers share and copy while root toolbar is compact',
    (tester) async {
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      final root = tester.widget<AppBar>(find.byType(AppBar));
      expect(root.toolbarHeight, 48);
      expect(root.bottom!.preferredSize.height, 46);
      expect(find.byTooltip('分享或复制链接'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        app(
          initialUrl: Uri.parse(
            'https://mall.bilibili.com/detail.html?itemsId=1',
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('分享或复制链接'));
      await tester.pumpAndSettle();
      expect(find.text('分享链接'), findsOneWidget);
      expect(find.text('复制链接'), findsOneWidget);
    },
  );

  testWidgets(
    'root electronic ticket shortcut opens the official order picker',
    (tester) async {
      await tester.pumpWidget(app(depth: MallNavigation.maxSecondaryDepth));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('电子票'));
      await tester.pumpAndSettle();
      expect(
        platform.controllers.single.loads.last.toString(),
        MallTicketDestination.electronicTicket.url,
      );
    },
  );

  testWidgets(
    'ticket brightness restores on exit and recovers from failed or superseded requests',
    (tester) async {
      final original = ScreenBrightnessPlatform.instance;
      final brightness = _Brightness();
      ScreenBrightnessPlatform.instance = brightness;
      addTearDown(() => ScreenBrightnessPlatform.instance = original);
      final oldWakelock = wakelockPlusPlatformInstance;
      final wakelock = _Wakelock();
      wakelockPlusPlatformInstance = wakelock;
      addTearDown(() => wakelockPlusPlatformInstance = oldWakelock);
      final ticket = Uri.parse(
        'https://mall.bilibili.com/neul-next/ticket/eTicket.html',
      );
      await tester.pumpWidget(
        app(
          initialUrl: ticket,
          depth: MallNavigation.maxSecondaryDepth,
          smartDialog: true,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('高亮票码'));
      await tester.pumpAndSettle();
      expect(brightness.changes, ['set:1.0']);
      expect(wakelock.changes, [true]);
      await tester.tap(find.byTooltip('关闭票码高亮'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(brightness.changes, ['set:1.0', 'reset']);
      expect(wakelock.changes, [true, false]);
      expect(
        platform.controllers.single.sources.any(
          (call) => call.contains('"ticketHighlight":"${ticket.toString()}"'),
        ),
        isTrue,
      );

      brightness.pendingEnable = Completer<void>();
      await tester.tap(find.byTooltip('高亮票码'));
      await tester.pump();
      final browser = platform.controllers.single;
      browser.events.onUpdateVisitedHistory!(
        browser.facade,
        WebUri('https://mall.bilibili.com/addresslist.html'),
        false,
      );
      await tester.pump();
      expect(find.byTooltip('高亮票码'), findsNothing);
      expect(brightness.changes.last, 'set:1.0');
      brightness.pendingEnable!.complete();
      await tester.pumpAndSettle();
      expect(brightness.changes.last, 'reset');
      browser.events.onUpdateVisitedHistory!(
        browser.facade,
        WebUri.uri(ticket),
        false,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('高亮票码'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      expect(brightness.changes, [
        'set:1.0',
        'reset',
        'set:1.0',
        'reset',
        'set:1.0',
        'reset',
      ]);

      brightness.changes.clear();
      await tester.pumpWidget(
        MaterialApp(
          navigatorObservers: [FlutterSmartDialog.observer],
          builder: FlutterSmartDialog.init(),
          home: const Scaffold(body: MallTicketBrightnessButton()),
        ),
      );
      final first = brightness.pendingEnable = Completer<void>();
      await tester.tap(find.byTooltip('高亮票码'));
      await tester.pump();
      expect(brightness.changes, ['set:1.0']);
      first.completeError(PlatformException(code: 'brightness_unavailable'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('高亮票码'), findsOneWidget);
      expect(brightness.changes, ['set:1.0']);
      expect(find.text('无法高亮票码'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();

      final stale = brightness.pendingEnable = Completer<void>();
      await tester.tap(find.byTooltip('高亮票码'));
      await tester.pump();
      await tester.tap(find.byTooltip('关闭票码高亮'));
      await tester.pump();
      await tester.tap(find.byTooltip('高亮票码'));
      brightness.pendingEnable = null;
      stale.completeError(StateError('stale platform failure'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('关闭票码高亮'), findsOneWidget);
      expect(brightness.changes, ['set:1.0', 'set:1.0', 'set:1.0']);
      expect(find.text('无法高亮票码'), findsNothing);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      expect(brightness.changes.last, 'reset');

      brightness.overrideBrightness = .4;
      await tester.pumpWidget(
        MaterialApp(
          navigatorObservers: [FlutterSmartDialog.observer],
          builder: FlutterSmartDialog.init(),
          home: const Scaffold(body: MallTicketBrightnessButton()),
        ),
      );
      await tester.tap(find.byTooltip('高亮票码'));
      await tester.pumpAndSettle();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pumpAndSettle();
      expect(brightness.changes.last, 'set:1.0');
      expect(wakelock.changes.last, isTrue);
      expect(find.byTooltip('关闭票码高亮'), findsOneWidget);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await tester.pumpAndSettle();
      expect(brightness.changes.last, 'set:0.4');
      expect(wakelock.changes.last, isFalse);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(find.byTooltip('高亮票码'), findsOneWidget);

      brightness
        ..changes.clear()
        ..overrideBrightness = null
        ..resetError = MissingPluginException();
      wakelock
        ..changes.clear()
        ..enableError = MissingPluginException();
      await tester.tap(find.byTooltip('高亮票码'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('高亮票码'), findsOneWidget);
      expect(find.text('此设备不支持高亮票码'), findsOneWidget);
      expect(brightness.changes, ['set:1.0', 'reset']);
      expect(wakelock.changes, [true]);
      brightness.resetError = null;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await tester.pumpAndSettle();
      expect(brightness.changes, ['set:1.0', 'reset', 'reset']);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'Linux shows a native system browser entry without creating a WebView',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      try {
        Get
          ..put<AccountService>(_AccountService())
          ..put<MainController>(_Shell());
        await tester.pumpWidget(const GetMaterialApp(home: MallPage()));
        await tester.pumpAndSettle();
        expect(find.text('在系统浏览器打开'), findsOneWidget);
        expect(platform.controllers, isEmpty);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );

  testWidgets('scroll bridge ignores a background tab and keeps one browser', (
    tester,
  ) async {
    final deltas = <double>[];
    Widget page(bool selected) => app(
      selected: selected,
      onPageScroll: (delta, _, _) => deltas.add(delta),
    );
    await tester.pumpWidget(page(false));
    await tester.pumpAndSettle();
    final browser = platform.controllers.single;
    expect(browser.activity, ['pause']);
    final report = browser.handlerCallbacks['piliMallScroll']!;
    report([
      browser.bridgeToken,
      MallDestination.home.url,
      {'delta': 32, 'ended': false, 'top': false},
    ]);
    expect(deltas, isEmpty);
    await tester.pumpWidget(page(true));
    await tester.pumpAndSettle();
    report([
      {'delta': 32, 'ended': false, 'top': false},
    ]);
    report([
      browser.bridgeToken,
      'https://other.example/',
      {'delta': 32, 'ended': false, 'top': false},
    ]);
    expect(deltas, isEmpty);
    report([
      browser.bridgeToken,
      MallDestination.home.url,
      {'delta': 32, 'ended': false, 'top': false},
    ]);
    expect(deltas, [32]);
    expect(browser.activity, ['pause', 'resume']);
    expect(platform.controllers, hasLength(1));
  });

  testWidgets(
    'a blocked login closes an unpainted popup before opening the native login',
    (tester) async {
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      final parent = platform.controllers.single;
      final accepted = await parent.events.onCreateWindow!(
        parent.facade,
        CreateWindowAction(
          windowId: 48,
          request: URLRequest(url: WebUri('about:blank')),
          isForMainFrame: true,
        ),
      );
      expect(accepted, isTrue);
      await tester.pumpAndSettle();
      final child = platform.controllers.last;
      expect(child.bridgeToken, isNot(parent.bridgeToken));
      final interception = child.events.shouldOverrideUrlLoading!(
        child.facade,
        NavigationAction(
          request: URLRequest(
            url: WebUri('https://passport.bilibili.com/login'),
          ),
          isForMainFrame: true,
        ),
      );
      await tester.pumpAndSettle();
      expect(child.disposed, isTrue);
      expect(find.text('原生登录验证页'), findsOneWidget);
      Get.back<void>();
      await tester.pumpAndSettle();
      expect(await interception, NavigationActionPolicy.CANCEL);
      expect(key.currentState!.currentUrl.toString(), MallDestination.home.url);
      expect(find.text('重新加载'), findsNothing);
    },
  );

  testWidgets(
    'an external payment closes the blank popup before showing confirmation',
    (tester) async {
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      final parent = platform.controllers.single;
      final blank = WebUri('about:blank');
      expect(
        await parent.events.onCreateWindow!(
          parent.facade,
          CreateWindowAction(
            windowId: 50,
            request: URLRequest(url: blank),
            isForMainFrame: true,
          ),
        ),
        isTrue,
      );
      await tester.pumpAndSettle();
      final child = platform.controllers.last;
      child.events.onLoadStop!(child.facade, blank);
      await tester.pump();
      final interception = child.events.shouldOverrideUrlLoading!(
        child.facade,
        NavigationAction(
          request: URLRequest(url: WebUri('alipays://platformapi/startapp')),
          isForMainFrame: true,
        ),
      );
      await tester.pumpAndSettle();
      expect(child.disposed, isTrue);
      expect(parent.disposed, isFalse);
      expect(find.text('打开外部链接'), findsOneWidget);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(await interception, NavigationActionPolicy.CANCEL);
      expect(key.currentState!.currentUrl.toString(), MallDestination.home.url);
      expect(find.text('重新加载'), findsNothing);
    },
  );

  testWidgets(
    'new transports use the normalized URL and platform failures can recover',
    (tester) async {
      await tester.pumpWidget(app(depth: MallNavigation.maxSecondaryDepth));
      await tester.pumpAndSettle();
      final parent = platform.controllers.single;
      parent.events.onLoadStop!(
        parent.facade,
        WebUri(MallDestination.home.url),
      );
      await tester.pumpAndSettle();
      expect(
        await parent.events.onCreateWindow!(
          parent.facade,
          CreateWindowAction(
            windowId: 49,
            request: URLRequest(
              url: WebUri('http://mall.bilibili.com/cart.html'),
            ),
            isForMainFrame: true,
          ),
        ),
        isTrue,
      );
      await tester.pumpAndSettle();
      final child = platform.controllers.last
        ..backFailure = PlatformException(code: 'disposed_webview');
      expect(
        key.currentState!.currentUrl.toString(),
        MallDestination.cart.url.replaceFirst(
          'page=mall_cart&noTitleBar=1',
          'page=mall_cart',
        ),
      );
      expect(await key.currentState!.goBack(), isTrue);
      await tester.pumpAndSettle();
      expect(child.disposed, isTrue);

      parent.reloadFailure = PlatformException(code: 'reload_unavailable');
      await key.currentState!.refreshSession(accountChanged: true);
      expect(parent.reloads, 1);
      parent
        ..reloadFailure = null
        ..activityFailure = PlatformException(code: 'pause_unavailable');
      tester.binding.handleAppLifecycleStateChanged(.hidden);
      await tester.pump();
      expect(tester.takeException(), isNull);
      parent.activityFailure = null;
      tester.binding.handleAppLifecycleStateChanged(.resumed);
      await tester.pumpAndSettle();
      expect(parent.reloads, 2);
    },
  );

  testWidgets(
    'native channel failures during navigation leave refresh usable',
    (tester) async {
      await tester.pumpWidget(app(depth: MallNavigation.maxSecondaryDepth));
      await tester.pumpAndSettle();
      final browser = platform.controllers.single;
      final error = PlatformException(code: 'renderer_unavailable');
      browser.navigationFailure = error;
      final alias = WebUri('http://mall.bilibili.com/cart.html');
      browser.events.onLoadStart!(browser.facade, alias);
      await tester.pumpAndSettle();
      browser.events.onLoadStop!(
        browser.facade,
        WebUri(MallDestination.home.url),
      );
      await tester.pumpAndSettle();
      final policy = await browser.events.shouldOverrideUrlLoading!(
        browser.facade,
        NavigationAction(request: URLRequest(url: alias), isForMainFrame: true),
      );
      expect(policy, NavigationActionPolicy.CANCEL);
      await tester.pumpAndSettle();
      expect(find.text('网页加载失败，请重新加载'), findsOneWidget);
      browser.navigationFailure = null;
      await tester.tap(find.byTooltip('刷新商城'));
      await tester.pumpAndSettle();
      browser.reloadFailure = error;
      await tester.tap(find.byTooltip('刷新商城'));
      await tester.pumpAndSettle();
      expect(find.text('网页加载失败，请重新加载'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('at the route depth limit a GET stays in the existing browser', (
    tester,
  ) async {
    await tester.pumpWidget(
      app(
        initialUrl: Uri.parse(MallDestination.category.url),
        depth: MallNavigation.maxSecondaryDepth,
      ),
    );
    await tester.pumpAndSettle();
    final browser = platform.controllers.single;
    final policy = await browser.events.shouldOverrideUrlLoading!(
      browser.facade,
      NavigationAction(
        request: URLRequest(
          url: WebUri('https://mall.bilibili.com/detail.html?itemsId=1'),
        ),
        isForMainFrame: true,
      ),
    );
    expect(policy, NavigationActionPolicy.ALLOW);
    expect(platform.controllers, hasLength(1));
  });

  testWidgets(
    'system back consumes web history before popping a native mall route',
    (tester) async {
      Get.put<AccountService>(_AccountService()).webSession.value =
          Future.value();
      Get.put<MainController>(_Shell());
      await tester.pumpWidget(
        const GetMaterialApp(home: Scaffold(body: Text('商城入口'))),
      );
      Get.to<void>(
        () => MallPage(initialUrl: Uri.parse(MallDestination.category.url)),
      );
      await tester.pumpAndSettle();
      final browser = platform.controllers.single..back = true;
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(browser.calls, contains('goBack'));
      expect(browser.disposed, isFalse);
      browser.back = false;
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(browser.disposed, isTrue);
      expect(find.text('商城入口'), findsOneWidget);
    },
  );

  testWidgets(
    'visible bottom inset changes without rebuilding the browser and keyboard removes it',
    (tester) async {
      final visibility = ValueNotifier<double?>(1);
      await tester.pumpWidget(app(visibility: visibility));
      await tester.pumpAndSettle();
      final browser = platform.controllers.single;
      browser.sources.clear();
      visibility.value = .5;
      await tester.pump(const Duration(milliseconds: 40));
      expect(browser.sources.single, contains('"bottom":53.5'));
      expect(browser.sources.single, isNot(contains('"theme"')));
      visibility.value = 0;
      await tester.pump(const Duration(milliseconds: 40));
      expect(browser.sources.last, contains('"bottom":0.0'));
      visibility.value = 1;
      await tester.pumpWidget(app(visibility: visibility, keyboard: 250));
      await tester.pump(const Duration(milliseconds: 40));
      expect(browser.sources.last, contains('"bottom":0.0'));
      expect(platform.controllers, hasLength(1));
      expect(browser.reloads, 0);
      await tester.pumpWidget(const SizedBox());
      visibility.dispose();
    },
  );

  testWidgets(
    'web back from an unknown official child restores its page without opening another route',
    (tester) async {
      final url = Uri.parse(
        'https://mall.bilibili.com/neul-next/index.html?page=flow_searchResult&keyword=test',
      );
      await tester.pumpWidget(app(initialUrl: url));
      await tester.pump();
      final controller = platform.controllers.single;
      controller.events.onLoadStart!(
        controller.facade,
        WebUri('https://mall.bilibili.com/unknown.html'),
      );
      controller.back = true;
      expect(await key.currentState!.goBack(), isTrue);
      controller.events.onUpdateVisitedHistory!(controller.facade, null, false);
      controller.events.onUpdateVisitedHistory!(
        controller.facade,
        WebUri.uri(url),
        false,
      );
      await tester.pump();
      expect(platform.controllers, hasLength(1));
      expect(controller.calls, contains('goBack'));
      expect(find.text('搜索'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'a home cart link opens one secondary view and leaves its parent unloaded',
    (tester) async {
      Get.put<AccountService>(_AccountService()).webSession.value =
          Future.value();
      Get.put<MainController>(_Shell());
      await tester.pumpWidget(app());
      await tester.pump();
      final parent = platform.controllers.single;
      final policy = await parent.events.shouldOverrideUrlLoading!(
        parent.facade,
        NavigationAction(
          request: URLRequest(url: WebUri(MallDestination.cart.url)),
          isForMainFrame: true,
        ),
      );
      expect(policy, NavigationActionPolicy.CANCEL);
      await tester.pumpAndSettle();
      expect(parent.loads, isEmpty);
      expect(platform.controllers, hasLength(2));
      expect(
        platform
            .controllers
            .last
            .events
            .initialUrlRequest!
            .url!
            .uriValue
            .queryParameters['page'],
        'mall_cart',
      );
      expect(find.text('分类'), findsNothing);
      Get.back();
      await tester.pumpAndSettle();
      expect(parent.disposed, isFalse);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'a secondary product retains one WebView without homepage tools',
    (tester) async {
      final url = Uri.parse(
        'https://mall.bilibili.com/neul-next/detailuniversal/detail.html?page=detailuniversal_detail&itemsId=10120458',
      );
      await tester.pumpWidget(app(initialUrl: url));
      await tester.pump();
      final controller = platform.controllers.single;
      expect(controller.events.initialUrlRequest!.url!.uriValue, url);
      expect(find.text('商品详情'), findsOneWidget);
      expect(find.text('分类'), findsNothing);
      expect(find.text('购物车'), findsNothing);
      expect(find.byTooltip('票务工具'), findsNothing);
      controller.events.onUpdateVisitedHistory!(
        controller.facade,
        WebUri(
          url
              .replace(queryParameters: {...url.queryParameters, 'skuId': '1'})
              .toString(),
        ),
        false,
      );
      await tester.pump();
      expect(platform.controllers, hasLength(1));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'mall settings do not change ordinary WebView behavior or share injection',
    (tester) async {
      await tester.pumpWidget(app());
      await tester.pump();
      final mall = platform.controllers.single;
      expect(mall.events.initialSettings!.forceDark, ForceDark.OFF);
      expect(mall.events.initialSettings!.algorithmicDarkeningAllowed, isFalse);
      // Verify the existing constructor contract; the plugin deprecates this field.
      // ignore: deprecated_member_use
      expect(mall.events.initialSettings!.clearCache, isFalse);
      expect(mall.events.shouldInterceptRequest, isNull);
      expect(mall.events.initialUserScripts!.single.forMainFrameOnly, isTrue);
      expect(mall.handlers, ['piliMallPageFamily', 'piliMallScroll']);
      await tester.pumpWidget(
        const GetMaterialApp(
          home: WebviewPage(url: 'https://www.bilibili.com/'),
        ),
      );
      await tester.pump();
      final ordinary = platform.controllers.last;
      expect(ordinary.events.initialSettings!.forceDark, ForceDark.AUTO);
      // ignore: deprecated_member_use
      expect(ordinary.events.initialSettings!.clearCache, isTrue);
      expect(ordinary.events.initialUserScripts, isNull);
      expect(ordinary.events.shouldInterceptRequest, isNotNull);
      expect(ordinary.handlers, ['finishButtonClicked', 'infoBarClicked']);
    },
  );

  testWidgets(
    'settled native themes reach the existing page without reload or duplicate view',
    (tester) async {
      final schemes = [
        for (final brightness in Brightness.values)
          for (final seed in [const Color(0xff6750a4), const Color(0xff006c4c)])
            for (final soft in [false, true])
              (brightness: brightness, seed: seed, soft: soft),
      ];
      await tester.pumpWidget(app());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      final controller = platform.controllers.single;
      for (final sample in schemes) {
        final raw = ColorScheme.fromSeed(
          seedColor: sample.seed,
          brightness: sample.brightness,
        );
        final scheme = sample.soft ? SoftDynamicColors.apply(raw) : raw;
        final theme = ThemeData(colorScheme: scheme);
        controller.sources.clear();
        Get.changeTheme(theme);
        await tester.pumpAndSettle(const Duration(milliseconds: 16));
        await tester.pump(const Duration(milliseconds: 120));
        final source = controller.sources.last;
        final encoded = source.substring(
          source.indexOf(' = ') + 3,
          source.indexOf('; window.'),
        );
        final config = jsonDecode(encoded) as Map<String, dynamic>;
        final variables = config['theme'] as Map<String, dynamic>;
        expect(variables['color-scheme'], sample.brightness.name);
        String hex(Color color) =>
            '#${(color.toARGB32() & 0xffffff).toRadixString(16).padLeft(6, '0')}ff';
        expect(variables['surface'], hex(theme.scaffoldBackgroundColor));
        expect(variables['card'], hex(scheme.surfaceContainerLow));
        expect(variables['primary'], hex(scheme.primary));
        expect(variables['on-primary'], hex(scheme.onPrimary));
        expect(variables['primary-container'], hex(scheme.primaryContainer));
        expect(
          variables['on-primary-container'],
          hex(scheme.onPrimaryContainer),
        );
        expect(variables['on-surface'], hex(scheme.onSurface));
        expect(
          variables['font-size'],
          Theme.of(tester.element(find.byType(MallWebView)))
              .textTheme
              .bodyMedium!
              .fontSize,
        );
        expect(config.containsKey('homeStyle'), isFalse);
        expect(
          controller.events.initialUserScripts!.single.source,
          contains('/* home style fixture */'),
        );
        expect(
          controller.sources.length,
          1,
          reason: 'AnimatedTheme must not inject every frame',
        );
        final first = scheme.onSurface.computeLuminance();
        final second = scheme.surfaceContainerLow.computeLuminance();
        expect(
          (first > second
              ? (first + .05) / (second + .05)
              : (second + .05) / (first + .05)),
          greaterThanOrEqualTo(4.5),
        );
        final searchText = scheme.onSurfaceVariant.computeLuminance();
        final searchFill = scheme.surfaceContainerHigh.computeLuminance();
        expect(
          (searchText > searchFill
              ? (searchText + .05) / (searchFill + .05)
              : (searchFill + .05) / (searchText + .05)),
          greaterThanOrEqualTo(4.5),
        );
      }
      expect(platform.controllers.length, 1);
      expect(controller.loads, isEmpty);
      expect(controller.reloads, 0);
      expect(controller.disposed, isFalse);
    },
  );

  testWidgets(
    'web typography and card overrides follow the native theme without reload',
    (tester) async {
      await tester.pumpWidget(
        app(
          theme: ThemeData(
            cardTheme: const CardThemeData(color: Color(0xff080808)),
          ),
          textScale: 1.3,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      final controller = platform.controllers.single;
      final source = controller.sources.last;
      final config = jsonDecode(
        source.substring(
          source.indexOf(' = ') + 3,
          source.indexOf('; window.'),
        ),
      ) as Map<String, dynamic>;
      final variables = config['theme'] as Map<String, dynamic>;
      expect(variables['font-size'], closeTo(18.2, .001));
      expect(variables['label-size'], closeTo(15.6, .001));
      expect(variables['card'], '#080808ff');
      expect(find.text('商城账户'), findsOneWidget);
      expect(controller.reloads, 0);
    },
  );

  testWidgets(
    'ticket tools open independent official pages with the native toolbar',
    (tester) async {
      Get.put<AccountService>(_AccountService()).webSession.value =
          Future.value();
      Get.put<MainController>(_Shell());
      await tester.pumpWidget(app());
      await tester.pump();
      final parent = platform.controllers.single;
      await tester.tap(find.byTooltip('票务工具'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(MallTicketDestination.movie.label));
      await tester.pumpAndSettle();
      expect(parent.loads, isEmpty);
      expect(platform.controllers, hasLength(2));
      expect(
        platform.controllers.last.events.initialUrlRequest!.url!.uriValue,
        Uri.parse(MallTicketDestination.movie.url),
      );
      expect(find.text(MallPageKind.ticketMovie.label), findsOneWidget);
      expect(find.byTooltip('票务工具'), findsOneWidget);
      Get.back<void>();
      await tester.pumpAndSettle();
      expect(parent.disposed, isFalse);
    },
  );

  testWidgets(
    'ticket activity opens as a native secondary page and event links open event details',
    (tester) async {
      Get.put<AccountService>(_AccountService()).webSession.value =
          Future.value();
      Get.put<MainController>(_Shell());
      await tester.pumpWidget(app());
      await tester.pump();
      final home = platform.controllers.single;
      await tester.tap(find.byTooltip('票务工具'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(MallTicketDestination.activity.label).last);
      await tester.pumpAndSettle();

      expect(home.loads, isEmpty);
      expect(platform.controllers, hasLength(2));
      final activity = platform.controllers.last;
      expect(
        activity.events.initialUrlRequest!.url!.uriValue,
        Uri.parse(MallTicketDestination.activity.url),
      );
      expect(find.text('漫展演出'), findsOneWidget);

      final detail = Uri.parse(
        'https://show.bilibili.com/platform/detail.html?id=113289',
      );
      final policy = await activity.events.shouldOverrideUrlLoading!(
        activity.facade,
        NavigationAction(
          request: URLRequest(url: WebUri.uri(detail)),
          isForMainFrame: true,
        ),
      );
      expect(policy, NavigationActionPolicy.CANCEL);
      await tester.pumpAndSettle();
      expect(platform.controllers, hasLength(3));
      expect(
        platform.controllers.last.events.initialUrlRequest!.url!.uriValue,
        detail,
      );
      expect(find.text('活动详情'), findsOneWidget);

      Get.back<void>();
      await tester.pumpAndSettle();
      expect(activity.disposed, isFalse);
      expect(find.text('漫展演出'), findsOneWidget);

      await tester.tap(find.byTooltip('票务工具'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(MallTicketDestination.collection.label));
      await tester.pumpAndSettle();
      expect(
        platform.controllers.last.events.initialUrlRequest!.url!.uriValue,
        Uri.parse(MallTicketDestination.collection.url),
      );
      expect(find.text(MallPageKind.ticketCollection.label), findsOneWidget);
      Get.back<void>();
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('票务工具'));
      await tester.pumpAndSettle();
      expect(find.text('订单中心'), findsNothing);
      await tester.tapAt(const Offset(10, 200));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('电子票'));
      await tester.pumpAndSettle();
      expect(
        platform.controllers.last.events.initialUrlRequest!.url!.uriValue,
        MallNavigation.ticketOrders,
      );
      expect(find.text(MallPageKind.ticketOrder.label), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'ticket login return reuses its existing secondary page',
    (tester) async {
      final url = Uri.parse(MallTicketDestination.collection.url);
      await tester.pumpWidget(app(initialUrl: url));
      await tester.pump();
      final controller = platform.controllers.single;
      controller.events.onLoadStart!(
        controller.facade,
        WebUri('https://passport.bilibili.com/h5-app/passport/login'),
      );
      final policy = await controller.events.shouldOverrideUrlLoading!(
        controller.facade,
        NavigationAction(
          request: URLRequest(url: WebUri.uri(url)),
          isForMainFrame: true,
        ),
      );
      expect(policy, NavigationActionPolicy.ALLOW);
      expect(platform.controllers, hasLength(1));
      expect(controller.loads, isEmpty);
    },
  );

  testWidgets(
    'back consumes keyboard then popup then history, root yields to shell',
    (tester) async {
      final keyboardCalls = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.textInput, (call) async {
            keyboardCalls.add(call.method);
            return null;
          });
      await tester.pumpWidget(app(keyboard: 250));
      await tester.pump();
      final controller = platform.controllers.single..back = true;
      expect(await key.currentState!.goBack(), isTrue);
      expect(controller.calls, ['blur', 'clearFocus']);
      expect(keyboardCalls, contains('TextInput.hide'));
      await tester.pumpWidget(app());
      await tester.pump();
      controller.calls.clear();
      controller.popup = true;
      expect(await key.currentState!.goBack(), isTrue);
      expect(controller.calls, ['popup']);
      controller.popup = false;
      expect(await key.currentState!.goBack(), isTrue);
      expect(controller.calls.last, 'goBack');
      controller.back = false;
      expect(await key.currentState!.goBack(), isFalse);
    },
  );

  testWidgets(
    'back skips the no-referrer marker without losing the previous page',
    (tester) async {
      const url = 'https://mall.bilibili.com/orderlist.html?hashstatus=3';
      await tester.pumpWidget(app(initialUrl: Uri.parse(url)));
      await tester.pump();
      final controller = platform.controllers.single
        ..back = true
        ..history = WebHistory(
          currentIndex: 2,
          list: [
            WebHistoryItem(
              url: WebUri(
                'https://mall.bilibili.com/orderlist.html?hashstatus=0',
              ),
            ),
            WebHistoryItem(url: WebUri(url)),
            WebHistoryItem(url: WebUri('$url#noReffer=true')),
          ],
        );
      expect(await key.currentState!.goBack(), isTrue);
      expect(controller.calls.last, 'goBackOrForward:-2');
    },
  );

  testWidgets(
    'an initial document redirect does not trap back in the same secondary page',
    (tester) async {
      final entry = WebUri(
        'https://mall.bilibili.com/neul/index.html?page=aftersale_aftersaleList',
      );
      final landing = WebUri('https://mall.bilibili.com/neul-next/index.html');
      await tester.pumpWidget(app(initialUrl: entry.uriValue));
      await tester.pump();
      final controller = platform.controllers.single
        ..back = true
        ..history = WebHistory(
          currentIndex: 0,
          list: [WebHistoryItem(url: entry)],
        );
      controller.events.onLoadStop!(controller.facade, entry);
      await tester.pump();
      controller
        ..aftersaleTemplate = true
        ..history = WebHistory(
          currentIndex: 1,
          list: [
            WebHistoryItem(url: entry),
            WebHistoryItem(url: landing),
          ],
        );
      controller.events.onLoadStart!(controller.facade, landing);
      await tester.pump();
      controller.events.onLoadStop!(controller.facade, landing);
      await tester.pump();
      expect(await key.currentState!.goBack(), isFalse);
      expect(controller.calls, isNot(contains('goBack')));
    },
  );

  testWidgets(
    'main document errors are visible, subresources and obsolete loads are ignored',
    (tester) async {
      await tester.pumpWidget(app());
      await tester.pump();
      final controller = platform.controllers.single;
      final error = WebResourceError(
        type: WebResourceErrorType.HOST_LOOKUP,
        description: 'offline',
      );
      controller.events.onReceivedError!(
        controller.facade,
        WebResourceRequest(
          url: WebUri('https://i0.hdslb.com/image.jpg'),
          isForMainFrame: false,
        ),
        error,
      );
      await tester.pump();
      expect(find.text('重新加载'), findsNothing);
      controller.events.onReceivedError!(
        controller.facade,
        WebResourceRequest(
          url: WebUri(MallDestination.home.url),
          isForMainFrame: true,
        ),
        error,
      );
      await tester.pump();
      expect(find.text('重新加载'), findsOneWidget);
      expect(controller.reloads, 0);
      await tester.tap(find.text('重新加载'));
      await tester.pump();
      expect(controller.reloads, 0);
      expect(controller.loads, [Uri.parse(MallPage.homeUrl)]);
      expect(find.text('重新加载'), findsNothing);
      controller.events.onUpdateVisitedHistory!(
        controller.facade,
        WebUri('https://mall.bilibili.com/?view=changed'),
        false,
      );
      controller.events.onReceivedError!(
        controller.facade,
        WebResourceRequest(
          url: WebUri(MallDestination.home.url),
          isForMainFrame: true,
        ),
        error,
      );
      await tester.pump();
      expect(find.text('重新加载'), findsNothing);
    },
  );

  testWidgets(
    'renderer exit removes dead view and recreates only after explicit retry',
    (tester) async {
      await tester.pumpWidget(app());
      await tester.pump();
      final controller = platform.controllers.single;
      controller.events.onRenderProcessGone!(
        controller.facade,
        RenderProcessGoneDetail(didCrash: true),
      );
      await tester.pump();
      expect(controller.disposed, isTrue);
      expect(find.text('网页渲染进程已退出，请重新加载'), findsOneWidget);
      expect(platform.controllers.length, 1);
      controller.events.onReceivedError!(
        controller.facade,
        WebResourceRequest(
          url: WebUri(MallDestination.home.url),
          isForMainFrame: true,
        ),
        WebResourceError(
          type: WebResourceErrorType.HOST_LOOKUP,
          description: 'late event',
        ),
      );
      controller.events.onLoadStart!(
        controller.facade,
        WebUri(MallDestination.home.url),
      );
      await tester.pump();
      expect(find.text('网页渲染进程已退出，请重新加载'), findsOneWidget);
      final retry = tester
          .widget<FilledButton>(find.byType(FilledButton))
          .onPressed!;
      retry();
      retry();
      await tester.pump();
      await tester.pump();
      expect(platform.controllers.length, 2);
      expect(
        platform.controllers.last.events.initialUrlRequest!.url.toString(),
        MallDestination.home.url,
      );
    },
  );

  testWidgets(
    'new-window transport ID is adopted; closing returns to retained parent',
    (tester) async {
      await tester.pumpWidget(app());
      await tester.pump();
      final parent = platform.controllers.single;
      final accepted = await parent.events.onCreateWindow!(
        parent.facade,
        CreateWindowAction(
          windowId: 42,
          request: URLRequest(url: WebUri('about:blank')),
          isForMainFrame: true,
        ),
      );
      expect(accepted, isTrue);
      await tester.pump();
      await tester.pump();
      expect(platform.controllers.length, 2);
      final child = platform.controllers.last
        ..back = true
        ..history = WebHistory(
          currentIndex: 1,
          list: [
            WebHistoryItem(url: WebUri('about:blank')),
            WebHistoryItem(
              url: WebUri('https://mall.bilibili.com/unknown.html'),
            ),
          ],
        );
      expect(child.events.windowId, 42);
      expect(child.events.initialUrlRequest, isNull);
      expect(await key.currentState!.goBack(), isTrue);
      await tester.pump();
      expect(child.disposed, isTrue);
      expect(parent.disposed, isFalse);
      expect(platform.controllers.length, 2);
    },
  );

  testWidgets(
    'the verified account ticket shortcut opens the official order picker',
    (tester) async {
      Get.put<AccountService>(_AccountService()).webSession.value =
          Future.value();
      Get.put<MainController>(_Shell());
      await tester.pumpWidget(
        app(initialUrl: Uri.parse(MallDestination.account.url)),
      );
      await tester.pump();
      final controller = platform.controllers.single
        ..accountAppShortcut = 'ticket';
      final result = controller.events.shouldOverrideUrlLoading!(
        controller.facade,
        NavigationAction(
          request: URLRequest(
            url: WebUri('bilibili://mall/test-ticket-shortcut'),
          ),
          isForMainFrame: true,
        ),
      );
      await tester.pumpAndSettle();
      expect(await result, NavigationActionPolicy.CANCEL);
      expect(
        platform.controllers.last.events.initialUrlRequest!.url!.uriValue,
        MallNavigation.ticketOrders,
      );
      expect(find.byIcon(Icons.help_outline), findsNothing);
      expect(controller.loads, isEmpty);
      expect(controller.disposed, isFalse);
      await tester.tap(find.byTooltip('票务工具'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('在哔哩哔哩打开电子票'));
      await tester.pumpAndSettle();
      expect(find.text('知道了'), findsOneWidget);
      await tester.tap(find.text('知道了'));
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'the receiving shortcut opens the official filtered order list inside the app',
    (tester) async {
      Get.put<AccountService>(_AccountService()).webSession.value =
          Future.value();
      Get.put<MainController>(_Shell());
      await tester.pumpWidget(
        app(initialUrl: Uri.parse(MallDestination.account.url)),
      );
      await tester.pump();
      final parent = platform.controllers.single
        ..accountAppShortcut = 'receiving';
      final result = await parent.events.shouldOverrideUrlLoading!(
        parent.facade,
        NavigationAction(
          request: URLRequest(
            url: WebUri('bilibili://mall/test-receiving-shortcut'),
          ),
          isForMainFrame: true,
        ),
      );
      await tester.pumpAndSettle();
      expect(result, NavigationActionPolicy.CANCEL);
      expect(platform.controllers, hasLength(2));
      expect(
        platform
            .controllers
            .last
            .events
            .initialUrlRequest!
            .url!
            .queryParameters['hashstatus'],
        '3',
      );
      expect(find.text('打开外部链接'), findsNothing);
      Get.back<void>();
      await tester.pumpAndSettle();
      expect(parent.disposed, isFalse);
    },
  );

  testWidgets(
    'redirect mapping is main-frame only and preserves official cart arguments',
    (tester) async {
      await tester.pumpWidget(
        app(initialUrl: Uri.parse(MallDestination.cart.url)),
      );
      await tester.pump();
      final controller = platform.controllers.single;
      final target = WebUri('https://mall.bilibili.com/cart.html?noTitleBar=1');
      expect(
        await controller.events.shouldOverrideUrlLoading!(
          controller.facade,
          NavigationAction(
            request: URLRequest(url: target),
            isForMainFrame: false,
          ),
        ),
        NavigationActionPolicy.ALLOW,
      );
      expect(controller.loads, isEmpty);
      expect(
        await controller.events.shouldOverrideUrlLoading!(
          controller.facade,
          NavigationAction(
            request: URLRequest(url: target),
            isForMainFrame: true,
          ),
        ),
        NavigationActionPolicy.CANCEL,
      );
      expect(controller.loads.single.queryParameters['page'], 'mall_cart');
      expect(controller.loads.single.queryParameters['noTitleBar'], '1');
    },
  );

  testWidgets(
    'external navigation requires a user decision and never loads into mall',
    (tester) async {
      await tester.pumpWidget(app());
      await tester.pump();
      final controller = platform.controllers.single;
      final action = controller.events.shouldOverrideUrlLoading!(
        controller.facade,
        NavigationAction(
          request: URLRequest(url: WebUri('https://example.org/')),
          isForMainFrame: true,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('打开外部链接'), findsOneWidget);
      expect(find.byType(WeekoDialog), findsOneWidget);
      final duplicate = await controller.events.shouldOverrideUrlLoading!(
        controller.facade,
        NavigationAction(
          request: URLRequest(url: WebUri('https://example.org/')),
          isForMainFrame: true,
        ),
      );
      expect(duplicate, NavigationActionPolicy.CANCEL);
      expect(find.text('打开外部链接'), findsOneWidget);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(await action, NavigationActionPolicy.CANCEL);
      expect(controller.loads, isEmpty);
      expect(platform.controllers.length, 1);
    },
  );

  testWidgets(
    'official expired-login redirect uses existing native login and retains cancelled page',
    (tester) async {
      await tester.pumpWidget(app());
      await tester.pump();
      final controller = platform.controllers.single;
      for (final path in ['/login', '/h5-app/passport/login']) {
        final action = controller.events.shouldOverrideUrlLoading!(
          controller.facade,
          NavigationAction(
            request: URLRequest(
              url: WebUri(
                'https://passport.bilibili.com$path?gourl=https%3A%2F%2Fmall.bilibili.com',
              ),
            ),
            isForMainFrame: true,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('原生登录验证页'), findsOneWidget);
        Get.back();
        await tester.pumpAndSettle();
        expect(await action, NavigationActionPolicy.CANCEL);
        expect(controller.disposed, isFalse);
        expect(controller.loads, isEmpty);
      }
    },
  );

  testWidgets(
    'account sync refreshes the existing page after cookie writes and retains it on failure',
    (tester) async {
      final account = Get.put<AccountService>(_AccountService());
      Get.put<MainController>(_Shell());
      account.webSession.value = Future.value();
      await tester.pumpWidget(const GetMaterialApp(home: MallPage()));
      await tester.pumpAndSettle();
      final original = platform.controllers.single;
      original.events.onLoadStop!(
        original.facade,
        WebUri(MallPage.homeUrl),
      );
      final pending = Completer<void>();
      account.webSession.value = pending.future;
      await tester.pump();
      expect(original.disposed, isFalse);
      expect(original.reloads, 0);
      expect(platform.controllers.length, 1);
      pending.complete();
      await tester.pumpAndSettle();
      expect(platform.controllers.length, 1);
      expect(original.reloads, 1);
      final failed = Completer<void>();
      account.webSession.value = failed.future;
      await tester.pump();
      failed.completeError(
        PlatformException(
          code: 'cookie_sync_failed',
          details: {'SESSDATA': 'secret-test-value'},
        ),
      );
      await tester.pumpAndSettle();
      expect(original.disposed, isFalse);
      expect(find.text('商城登录态同步失败'), findsOneWidget);
      expect(find.textContaining('secret-test-value'), findsNothing);
      expect(platform.controllers.length, 1);
    },
  );

  for (final loadStart in [false, true]) {
    testWidgets(
      'first login interception ends loading (loadStart: $loadStart)',
      (tester) async {
        await tester.pumpWidget(app());
        await tester.pump();
        final controller = platform.controllers.single;
        final login = WebUri('https://passport.bilibili.com/login');
        if (loadStart) {
          controller.events.onLoadStart!(controller.facade, login);
        } else {
          unawaited(
            controller.events.shouldOverrideUrlLoading!(
              controller.facade,
              NavigationAction(
                request: URLRequest(url: login),
                isForMainFrame: true,
              ),
            ),
          );
        }
        await tester.pumpAndSettle();
        expect(find.text('原生登录验证页'), findsOneWidget);
        Get.back();
        await tester.pumpAndSettle();
        expect(find.text('重新加载'), findsOneWidget);
        expect(
          tester
              .widget<MallToolbarBottom>(find.byType(MallToolbarBottom))
              .load!
              .progress,
          isNull,
        );
        await key.currentState!.refreshSession(accountChanged: true);
        await tester.pumpAndSettle();
        expect(controller.loads, [Uri.parse(MallPage.homeUrl)]);
        expect(controller.reloads, 0);
        expect(find.text('重新加载'), findsNothing);
      },
    );
  }

  testWidgets(
    'adapter failure does not stop painting; a later login interception clears progress',
    (tester) async {
      await tester.pumpWidget(app());
      await tester.pump();
      final controller = platform.controllers.single
        ..adaptationFailure = PlatformException(code: 'js_unavailable');
      final home = WebUri(MallPage.homeUrl);
      controller.events.onPageCommitVisible!(controller.facade, home);
      await tester.pumpAndSettle();
      final load = tester
          .widget<MallToolbarBottom>(find.byType(MallToolbarBottom))
          .load!;
      expect(load.hasPainted, isTrue);
      controller.events.onLoadStop!(controller.facade, home);
      await tester.pumpAndSettle();
      expect(load.progress, isNull);
      controller.events.onLoadStart!(controller.facade, home);
      final policy = controller.events.shouldOverrideUrlLoading!(
        controller.facade,
        NavigationAction(
          request: URLRequest(url: WebUri('bilibili://login')),
          isForMainFrame: true,
        ),
      );
      await tester.pumpAndSettle();
      Get.back();
      await tester.pumpAndSettle();
      expect(await policy, NavigationActionPolicy.CANCEL);
      expect(load.progress, isNull);
      expect(find.text('重新加载'), findsNothing);
      await key.currentState!.refreshSession(accountChanged: true);
      expect(controller.reloads, 1);
    },
  );

  testWidgets(
    'main-frame errors match through fragments and include flagged official redirects',
    (tester) async {
      final initial = Uri.parse(
        'https://mall.bilibili.com/addresslist.html#edit',
      );
      await tester.pumpWidget(app(initialUrl: initial));
      await tester.pump();
      final controller = platform.controllers.single;
      controller.events.onLoadStart!(controller.facade, WebUri.uri(initial));
      void httpError(WebUri uri, {bool redirect = false}) =>
          controller.events.onReceivedHttpError!(
            controller.facade,
            WebResourceRequest(
              url: uri,
              isForMainFrame: true,
              isRedirect: redirect,
            ),
            WebResourceResponse(statusCode: 503),
          );

      httpError(WebUri('https://example.org/unrelated'), redirect: true);
      httpError(WebUri('https://mall.bilibili.com/obsolete'));
      await tester.pump();
      expect(find.text('重新加载'), findsNothing);
      httpError(WebUri.uri(initial.removeFragment()));
      await tester.pump();
      expect(find.text('网页服务返回 503，请稍后重试'), findsOneWidget);
      await tester.tap(find.byTooltip('刷新商城'));
      await tester.pump();
      expect(controller.loads, [initial]);
      httpError(
        WebUri('https://show.bilibili.com/platform/home.html'),
        redirect: true,
      );
      await tester.pump();
      expect(find.text('重新加载'), findsOneWidget);
    },
  );

  testWidgets(
    'inactive windows are ignored and a dead blank transport closes even during back',
    (tester) async {
      await tester.pumpWidget(app());
      await tester.pump();
      final parent = platform.controllers.single;
      Future<bool?> create(_Controller source, String url) =>
          source.events.onCreateWindow!(
            source.facade,
            CreateWindowAction(
              windowId: 17,
              request: URLRequest(url: WebUri(url)),
              isForMainFrame: true,
            ),
          );
      expect(await create(parent, 'about:blank'), isTrue);
      await tester.pumpAndSettle();
      expect(await create(parent, MallPage.homeUrl), isFalse);
      expect(parent.loads, isEmpty);

      final child = platform.controllers.last;
      final pending = child.pendingBack = Completer<bool>();
      final back = key.currentState!.goBack();
      await tester.pump();
      expect(child.calls, ['popup', 'canGoBack']);
      child.events.onRenderProcessGone!(
        child.facade,
        RenderProcessGoneDetail(didCrash: true),
      );
      pending.complete(true);
      expect(await back, isTrue);
      expect(child.calls, ['popup', 'canGoBack']);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('刷新商城'));
      await tester.pumpAndSettle();
      expect(find.text('重新加载'), findsNothing);
      expect(parent.disposed, isFalse);
      expect(child.disposed, isTrue);
      expect(platform.controllers, hasLength(2));
    },
  );

  testWidgets('guest to signed-in reloads an already rendered product', (
    tester,
  ) async {
    final original = Accounts.main;
    final index = AccountType.main.index;
    Accounts.accountMode[index] = AnonymousAccount();
    addTearDown(() => Accounts.accountMode[index] = original);
    final account = Get.put<AccountService>(_AccountService());
    Get.put<MainController>(_Shell());
    account.webSession.value = Future.value();
    final product = Uri.parse(
      'https://mall.bilibili.com/detail.html?itemsId=1',
    );
    await tester.pumpWidget(
      GetMaterialApp(home: MallPage(initialUrl: product)),
    );
    await tester.pumpAndSettle();
    final browser = platform.controllers.single;
    browser.events.onLoadStop!(browser.facade, WebUri.uri(product));
    await tester.pumpAndSettle();
    Accounts.accountMode[index] = LoginAccount(
      BiliCookieJar.fromJson({'DedeUserID': '42'}),
      null,
      null,
    );
    account.webSession.value = Future.value();
    await tester.pumpAndSettle();
    expect(browser.reloads, 1);
    expect(browser.disposed, isFalse);
  });

  testWidgets(
    'retry rewrites web cookies without global logout or login side effects',
    (tester) async {
      final account = Get.put<AccountService>(_AccountService());
      Get.put<MainController>(_Shell());
      final failed = Completer<void>();
      account.webSession.value = failed.future;
      await tester.pumpWidget(const GetMaterialApp(home: MallPage()));
      failed.completeError(PlatformException(code: 'cookie_sync_failed'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('重试同步'));
      await tester.pumpAndSettle();
      expect(account.webSession.value, isNot(same(failed.future)));
      if (!Platform.isLinux) {
        expect(platform.cookies.deleted, contains('mall.bilibili.com'));
      }
      expect(find.text('商城登录态同步失败'), findsNothing);
      expect(platform.controllers, hasLength(1));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'browser fallback uses an official initial page or the mall home',
    (tester) async {
      const channel = MethodChannel('plugins.flutter.io/url_launcher');
      final launches = <String>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      void clearHandler() => messenger.setMockMethodCallHandler(channel, null);
      messenger.setMockMethodCallHandler(channel, (call) async {
        launches.add((call.arguments as Map)['url'] as String);
        return true;
      });
      addTearDown(clearHandler);
      final address = Uri.parse('https://mall.bilibili.com/addresslist.html');
      for (final fallback in [
        address,
        Uri.parse('https://example.org'),
        null,
      ]) {
        await tester.pumpWidget(
          MaterialApp(
            home: MallBrowserFallback(
              uri: Uri.parse('about:blank'),
              fallbackUrl: fallback,
              message: '商城登录态同步失败',
            ),
          ),
        );
        await tester.tap(find.text('在系统浏览器打开'));
        await tester.pumpAndSettle();
      }
      expect(launches, [
        address.toString(),
        MallPage.homeUrl,
        MallPage.homeUrl,
      ]);
    },
  );
}
