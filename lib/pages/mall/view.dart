import 'dart:async';

import 'package:PiliPlus/main.dart' show webViewEnvironment;
import 'package:PiliPlus/models/common/nav_bar_config.dart';
import 'package:PiliPlus/mx/mall/browser_fallback.dart';
import 'package:PiliPlus/mx/mall/loading_surface.dart';
import 'package:PiliPlus/mx/mall/scroll_navigation.dart';
import 'package:PiliPlus/pages/main/controller.dart';
import 'package:PiliPlus/pages/mall/navigation.dart';
import 'package:PiliPlus/pages/mall/webview.dart';
import 'package:PiliPlus/services/account_service.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/login_utils.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class MallPage extends StatefulWidget {
  const MallPage({super.key, this.initialUrl, this.depth = 0});
  final Uri? initialUrl;
  final int depth;

  static const homeUrl = 'https://mall.bilibili.com/';

  @override
  State<MallPage> createState() => _MallPageState();
}

class _MallPageState extends State<MallPage>
    with AutomaticKeepAliveClientMixin {
  final _mainController = Get.find<MainController>();
  final _webKey = GlobalKey<MallWebViewState>();
  static List<String>? _loadedScripts;
  static final _scripts = Future.wait([
    rootBundle.loadString('assets/mall/adapter.js'),
    Future.wait([
      rootBundle.loadString('assets/mall/home.css'),
      rootBundle.loadString('assets/mall/core.css'),
      rootBundle.loadString('assets/mall/detail.css'),
      rootBundle.loadString('assets/mall/secondary.css'),
    ]).then((styles) => styles.join('\n')),
  ]).then((scripts) => _loadedScripts = scripts);
  late Future<List<String>> _ready;
  StreamSubscription<Future<void>?>? _accountListener;
  late final _supported = mallWebViewAvailable(
    hasWindowsRuntime: webViewEnvironment != null,
  );
  late final _navigation = MallScrollNavigation(_mainController);
  bool _readyOnce = false;
  bool _syncFailed = false;
  bool _handlingBack = false;
  Future<void>? _session;
  late int _sessionAccount;

  bool get _root => widget.initialUrl == null;

  Future<List<String>> _prepare(Future<void> session) async {
    if (_loadedScripts case final cached?) {
      await session;
      return cached;
    }
    final (scripts, _) = await (_scripts, session).wait;
    return scripts;
  }

  Future<void> _sync(Future<void> ready) async {
    _session = ready;
    if (!_readyOnce) {
      final preparation = _prepare(ready);
      setState(() {
        _ready = preparation;
      });
      return;
    }
    try {
      await ready;
    } catch (_) {
      if (mounted && identical(_session, ready)) {
        setState(() => _syncFailed = true);
      }
      return;
    }
    if (!mounted || !identical(_session, ready)) return;
    if (_syncFailed) setState(() => _syncFailed = false);
    final account = Accounts.main.mid;
    final accountChanged = account != _sessionAccount;
    _sessionAccount = account;
    await _webKey.currentState?.refreshSession(accountChanged: accountChanged);
  }

  void _onPageScroll(double delta, bool ended, bool atTop) {
    final index = _mainController.selectedIndex.value;
    if (index < _mainController.navigationBars.length &&
        _mainController.navigationBars[index] == NavigationBarType.mall) {
      _navigation.update(delta, ended, atTop);
    } else {
      _navigation.reset();
    }
  }

  Future<void> _handleBack() async {
    if (_handlingBack) return;
    _handlingBack = true;
    try {
      if (!await _goBack() && mounted) Navigator.of(context).pop();
    } finally {
      _handlingBack = false;
    }
  }

  @override
  void initState() {
    super.initState();
    if (!_supported) return;
    _sessionAccount = Accounts.main.mid;
    final accountService = Get.find<AccountService>();
    _ready = _prepare(
      accountService.webSession.value ?? LoginUtils.setWebCookie(),
    );
    if (_root) _mainController.mallGoBack = _goBack;
    _accountListener = accountService.webSession.listen((ready) {
      if (ready != null) unawaited(_sync(ready));
    });
  }

  Future<bool> _goBack() async => await _webKey.currentState?.goBack() == true;

  @override
  void dispose() {
    _accountListener?.cancel();
    if (_root && _supported) _mainController.mallGoBack = null;
    super.dispose();
  }

  @override
  bool get wantKeepAlive => true;

  void _retrySession() {
    Get.find<AccountService>().webSession.value = LoginUtils.setWebCookie(
      Accounts.main,
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final fallbackUrl = widget.initialUrl ?? Uri.parse(MallPage.homeUrl);
    final onBack = _root ? _mainController.onMallBack : _handleBack;
    final page = !_supported
        ? MallBrowserFallback(
            uri: fallbackUrl,
            onBack: onBack,
            message: '此设备的内置浏览器无法打开会员购，可以在系统浏览器继续浏览。',
          )
        : FutureBuilder<List<String>>(
            future: _ready,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                final kind = MallNavigation.pageKind(fallbackUrl);
                return Scaffold(
                  primary: false,
                  appBar: AppBar(
                    primary: false,
                    toolbarHeight: _root ? mallRootToolbarHeight : null,
                    leading: BackButton(onPressed: onBack),
                    title: Text(kind?.label ?? '会员购'),
                    bottom: MallToolbarBottom(
                      rootPage: _root,
                      selected: MallDestination.fromUri(fallbackUrl),
                    ),
                  ),
                  body: MallLoadingSurface(kind: kind, home: _root),
                );
              }
              if (snapshot.hasError) {
                return MallBrowserFallback(
                  uri: fallbackUrl,
                  message: '商城登录态同步失败',
                  onBack: onBack,
                  onRetry: _retrySession,
                );
              }
              _readyOnce = true;
              return Stack(
                fit: StackFit.expand,
                children: [
                  Offstage(
                    offstage: _syncFailed,
                    child: Obx(() {
                      final selected = _mainController.selectedIndex.value;
                      final tabs = _mainController.navigationBars;
                      return MallWebView(
                        key: _webKey,
                        initialUrl: widget.initialUrl,
                        depth: widget.depth,
                        isSelected:
                            !_syncFailed &&
                            (!_root ||
                                tabs.isEmpty ||
                                tabs[selected] == NavigationBarType.mall),
                        bottomVisibility: _root
                            ? _mainController.bottomNavVisibility
                            : null,
                        onPageScroll: _root ? _onPageScroll : null,
                        onScrollInactive: _navigation.reset,
                        onRootBack: onBack,
                        adapterSource: snapshot.data![0],
                        homeStyleSource: snapshot.data![1],
                        bottomOverlayInset: _root
                            ? _mainController.bottomNavHeight.value
                            : 0,
                      );
                    }),
                  ),
                  if (_syncFailed)
                    Positioned.fill(
                      child: MallBrowserFallback(
                        uri: _webKey.currentState?.currentUrl ?? fallbackUrl,
                        fallbackUrl: fallbackUrl,
                        message: '商城登录态同步失败',
                        onBack: onBack,
                        onRetry: _retrySession,
                      ),
                    ),
                ],
              );
            },
          );
    if (_root) return page;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_handleBack());
      },
      child: Material(child: SafeArea(child: page)),
    );
  }
}
