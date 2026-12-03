import 'dart:async' show Timer, unawaited;
import 'dart:collection';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/advanced_materials.dart';
import 'package:PiliPlus/http/browser_ua.dart';
import 'package:PiliPlus/main.dart' show webViewEnvironment;
import 'package:PiliPlus/mx/design/mx_floating_island.dart';
import 'package:PiliPlus/mx/design/mx_popover_menu.dart';
import 'package:PiliPlus/mx/design/weeko_style.dart';
import 'package:PiliPlus/mx/mall/loading_surface.dart';
import 'package:PiliPlus/mx/mall/toolbar_actions.dart';
import 'package:PiliPlus/mx/navigation/bili_video_link.dart';
import 'package:PiliPlus/pages/mall/navigation.dart';
import 'package:PiliPlus/pages/mall/view.dart';
import 'package:PiliPlus/utils/app_scheme.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, ValueListenable, defaultTargetPlatform;
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:synchronized/synchronized.dart';
import 'package:uuid/uuid.dart';

class MallWebView extends StatefulWidget {
  const MallWebView({
    super.key,
    required this.onRootBack,
    required this.adapterSource,
    required this.homeStyleSource,
    required this.bottomOverlayInset,
    this.initialUrl,
    this.depth = 0,
    this.isSelected = true,
    this.bottomVisibility,
    this.onPageScroll,
    this.onScrollInactive,
  });
  final VoidCallback onRootBack;
  final String adapterSource;
  final String homeStyleSource;
  final double bottomOverlayInset;
  final Uri? initialUrl;
  final int depth;
  final bool isSelected;
  final ValueListenable<double?>? bottomVisibility;
  final void Function(double delta, bool ended, bool atTop)? onPageScroll;
  final VoidCallback? onScrollInactive;

  @override
  State<MallWebView> createState() => MallWebViewState();
}

class _MallFrame {
  _MallFrame({required this.current, this.windowId});
  final key = UniqueKey();
  final int? windowId;
  final bridgeToken = const Uuid().v4();
  Uri current;
  InAppWebViewController? controller;
  final load = MallDocumentLoad();
  Uri? documentUri;
  String? failure;
  bool rendererGone = false;
  int? firstDocumentIndex;
  (double, double, bool)? lastGeometry;
  String? lastThemeKey;
  (Uri, String?, String?)? lastShell;
  Uri? highlightedTicket;
  String? lastHighlightedTicket;
  MallPageKind? landingKind;
  bool refreshPending = false;
  bool accountChanged = false;
  bool androidResumed = true;
}

class MallWebViewState extends State<MallWebView> with WidgetsBindingObserver {
  late final _frames = [
    _MallFrame(
      current: widget.initialUrl ?? Uri.parse(MallDestination.home.url),
    ),
  ];
  static DateTime? _lastStaticCacheTrim;
  bool _openingPage = false;
  _MallFrame? _backFrame;
  bool _opensSecondary(_MallFrame frame, Uri target) {
    if (widget.depth >= MallNavigation.maxSecondaryDepth ||
        identical(_backFrame, frame)) {
      return false;
    }
    final current = frame.windowId != null
        ? _frames.first.current
        : widget.initialUrl ?? frame.current;
    return MallNavigation.opensSecondary(current, target);
  }

  _MallFrame get _active => _frames.last;
  Uri get currentUrl => _active.current;
  bool _usesController(_MallFrame frame, InAppWebViewController controller) =>
      mounted && identical(frame.controller?.platform, controller.platform);
  MallPageKind? _pageKind(_MallFrame frame) =>
      MallNavigation.pageKind(frame.current) ?? frame.landingKind;
  double _viewportWidth = 0;
  bool _externalPrompt = false;
  bool _loginPrompt = false;
  Map<String, Object> _webTheme = const {};
  String _themeKey = '';
  Timer? _themeUpdate;
  int? _geometryUpdate;
  bool _keyboardVisible = false;
  bool _routeCurrent = true;
  bool _foreground = true;
  final _viewActivity = Lock();

  bool get _isActive => widget.isSelected && _routeCurrent && _foreground;

  bool get _isAftersaleRoute =>
      widget.initialUrl != null &&
      MallNavigation.pageKind(widget.initialUrl!) == MallPageKind.aftersale;

  double get _bottomInset => _keyboardVisible
      ? 0
      : widget.bottomOverlayInset * (widget.bottomVisibility?.value ?? 1);

  late final _adapter =
      'window.__piliMallStyle = ${jsonEncode(widget.homeStyleSource)};\n'
      '${widget.adapterSource}';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final current =
        (ModalRoute.isCurrentOf(context) ?? true) &&
        TickerMode.valuesOf(context).enabled;
    if (current != _routeCurrent) {
      _routeCurrent = current;
      _activityChanged();
    }
    final keyboardVisible = MediaQuery.viewInsetsOf(context).bottom > 0;
    if (keyboardVisible != _keyboardVisible) {
      _keyboardVisible = keyboardVisible;
      widget.onScrollInactive?.call();
      _updateGeometry();
    }
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final glass = AdvancedMaterials.tint(scheme);
    final advanced = theme.extension<SurfaceMaterialTheme>()?.enabled == true;
    final body = theme.textTheme.bodyMedium!;
    final label = theme.textTheme.labelMedium!;
    final scaler = MediaQuery.textScalerOf(context);
    String cssColor(Color color) {
      final argb = color.toARGB32();
      return '#${(argb & 0xffffff).toRadixString(16).padLeft(6, '0')}${(argb >> 24).toRadixString(16).padLeft(2, '0')}';
    }

    final variables = <String, Object>{
      'color-scheme': scheme.brightness.name,
      'surface': cssColor(theme.scaffoldBackgroundColor),
      'card': cssColor(theme.cardTheme.color ?? scheme.surfaceContainerLow),
      'search': cssColor(scheme.surfaceContainerHigh),
      'on-surface': cssColor(scheme.onSurface),
      'on-surface-variant': cssColor(scheme.onSurfaceVariant),
      'outline': cssColor(scheme.outlineVariant.withValues(alpha: .45)),
      'primary': cssColor(scheme.primary),
      'on-primary': cssColor(scheme.onPrimary),
      'primary-container': cssColor(scheme.primaryContainer),
      'on-primary-container': cssColor(scheme.onPrimaryContainer),
      'font-family':
          '${jsonEncode(body.fontFamily ?? 'Roboto')}, system-ui, sans-serif',
      'font-size': scaler.scale(body.fontSize!),
      'label-size': scaler.scale(label.fontSize!),
      'font-weight': body.fontWeight!.value,
      'line-height': body.height!,
      'radius': Style.imgRadius.x,
      'space': Style.cardSpace,
      'gutter': Style.safeSpace,
      'glass': advanced
          ? cssColor(
              glass.withValues(
                alpha: AdvancedMaterials.toolbarOpacity(scheme.brightness),
              ),
            )
          : 'var(--pp-card)',
      'glass-filter': advanced ? 'blur(calc(var(--pp-unit) * 5))' : 'none',
    };
    final key = jsonEncode(variables);
    if (_themeKey == key) return;
    _themeKey = key;
    _webTheme = variables;
    // AnimatedTheme publishes intermediate colors every frame. Send the settled
    // values once; this is an event debounce, not a polling timer.
    _themeUpdate?.cancel();
    _themeUpdate = Timer(const Duration(milliseconds: 100), () {
      for (final frame in _frames) {
        _adapt(frame);
      }
    });
  }

  @override
  void initState() {
    super.initState();
    widget.bottomVisibility?.addListener(_updateGeometry);
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    widget.bottomVisibility?.removeListener(_updateGeometry);
    if (_geometryUpdate case final id?) {
      WidgetsBinding.instance.cancelFrameCallbackWithId(id);
    }
    _themeUpdate?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    for (final frame in _frames) {
      frame.controller = null;
      frame.load.dispose();
    }
    super.dispose();
  }

  void _updateGeometry() {
    // Coalesce animation notifications without rebuilding the platform view.
    _geometryUpdate ??= WidgetsBinding.instance.scheduleFrameCallback((_) {
      _geometryUpdate = null;
      if (_isActive) _adapt(_active);
    });
  }

  Future<void> _adapt(_MallFrame frame, {bool force = false}) async {
    final controller = frame.controller;
    if (const {
          'mall.bilibili.com',
          'show.bilibili.com',
        }.contains(frame.current.host) &&
        controller != null) {
      final enabled =
          _isActive &&
          !_keyboardVisible &&
          frame == _active &&
          widget.onPageScroll != null;
      final geometry = (_viewportWidth, _bottomInset, enabled);
      final kind = _pageKind(frame);
      final themeKey = _themeKey;
      final family = frame == _active ? MallNavigation.webFamily(kind) : null;
      final shell = (
        frame.current,
        family,
        family == null ? null : kind!.label,
      );
      final highlightedTicket = _isActive && frame == _active
          ? frame.highlightedTicket?.toString() ?? ''
          : '';
      final config = <String, Object>{
        if (force || geometry != frame.lastGeometry) ...{
          'width': geometry.$1,
          'bottom': geometry.$2,
          'scrollEnabled': enabled,
        },
        if (force || themeKey != frame.lastThemeKey) 'theme': _webTheme,
        if (force || highlightedTicket != frame.lastHighlightedTicket)
          'ticketHighlight': highlightedTicket,
        if (force || shell != frame.lastShell)
          'shell': {
            'href': shell.$1.toString(),
            'family': shell.$2,
            'title': shell.$3,
          },
      };
      if (config.isEmpty) return;
      frame
        ..lastGeometry = geometry
        ..lastThemeKey = themeKey
        ..lastShell = shell
        ..lastHighlightedTicket = highlightedTicket;
      try {
        await controller.evaluateJavascript(
          source:
              '(() => { const next = ${jsonEncode(config)}; window.__piliMallConfig = {...window.__piliMallConfig, ...next}; window.__piliMallAdapter?.update(next); })();',
        );
      } on PlatformException catch (error) {
        debugPrint('Mall page adaptation: ${error.code}');
        if (_usesController(frame, controller) &&
            frame.lastGeometry == geometry &&
            frame.lastThemeKey == themeKey &&
            frame.lastShell == shell &&
            frame.lastHighlightedTicket == highlightedTicket) {
          frame
            ..lastGeometry = null
            ..lastThemeKey = null
            ..lastShell = null
            ..lastHighlightedTicket = null;
        }
      }
    }
  }

  @override
  void didUpdateWidget(covariant MallWebView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.bottomVisibility != widget.bottomVisibility) {
      oldWidget.bottomVisibility?.removeListener(_updateGeometry);
      widget.bottomVisibility?.addListener(_updateGeometry);
    }
    if (oldWidget.bottomOverlayInset != widget.bottomOverlayInset ||
        oldWidget.bottomVisibility != widget.bottomVisibility) {
      _updateGeometry();
    }
    if (oldWidget.isSelected != widget.isSelected) _activityChanged();
  }

  void _activityChanged() {
    widget.onScrollInactive?.call();
    _adapt(_active);
    if (_isActive) _refreshActiveSession();
    _syncAndroidViewActivity();
  }

  void _syncAndroidViewActivity() {
    if (defaultTargetPlatform == TargetPlatform.android) {
      unawaited(
        _viewActivity.synchronized(() async {
          for (final frame in _frames.toList()) {
            final controller = frame.controller;
            if (!mounted || controller == null) continue;
            final resume = _isActive && frame == _active;
            if (frame.androidResumed == resume) continue;
            try {
              if (resume) {
                await controller.resume();
              } else {
                await controller.pause();
              }
              if (_usesController(frame, controller)) {
                frame.androidResumed = resume;
              }
            } on PlatformException catch (error) {
              debugPrint('Mall WebView activity: ${error.code}');
            }
          }
        }),
      );
    }
  }

  Future<void> refreshSession({required bool accountChanged}) async {
    for (final frame in _frames) {
      frame
        ..refreshPending = true
        ..accountChanged |= accountChanged;
    }
    if (_isActive) await _refreshActiveSession();
  }

  Future<void> _refreshActiveSession() async {
    final frame = _active;
    final controller = frame.controller;
    if (!frame.refreshPending ||
        controller == null ||
        frame.load.progress != null) {
      return;
    }
    if (frame.failure != null && !frame.accountChanged) return;
    frame.refreshPending = false;
    final reload =
        frame.accountChanged ||
        MallNavigation.refreshAfterSessionChange(frame.current);
    final accountChanged = frame.accountChanged;
    frame.accountChanged = false;
    try {
      if (frame.failure != null) {
        await _retry();
      } else if (reload) {
        await controller.reload();
      } else {
        // Product selections and checkout forms are owned by the official page.
        await controller.evaluateJavascript(
          source: "window.dispatchEvent(new Event('pilimall:session'));",
        );
      }
    } on PlatformException catch (error) {
      debugPrint('Mall session refresh: ${error.code}');
      if (_usesController(frame, controller)) {
        frame
          ..refreshPending = true
          ..accountChanged |= accountChanged;
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == .inactive) return;
    final foreground = state == .resumed;
    if (foreground != _foreground) {
      _foreground = foreground;
      _activityChanged();
    }
  }

  Future<bool> goBack() async {
    final frame = _active;
    try {
      final controller = frame.controller;
      if (MediaQuery.viewInsetsOf(context).bottom > 0) {
        FocusManager.instance.primaryFocus?.unfocus();
        await controller?.evaluateJavascript(
          source: 'document.activeElement?.blur();',
        );
        if (!mounted || frame != _active || frame.controller != controller) {
          return true;
        }
        await controller?.clearFocus();
        if (!mounted || frame != _active || frame.controller != controller) {
          return true;
        }
        await SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
        return true;
      }
      if (controller != null) {
        final dismissed = await controller.evaluateJavascript(
          source: 'window.__piliMallAdapter?.dismissOverlay() ?? false;',
        );
        if (!_usesController(frame, controller) ||
            frame != _active ||
            dismissed == true) {
          return true;
        }
      }
      final canGoBack = await controller?.canGoBack();
      if (!mounted || frame != _active || frame.controller != controller) {
        return true;
      }
      if (controller != null && canGoBack == true) {
        final history = await controller.getCopyBackForwardList();
        if (!_usesController(frame, controller) || frame != _active) {
          return true;
        }
        var steps = -1;
        final entries = history?.list;
        final index = history?.currentIndex;
        if (entries != null &&
            index != null &&
            index >= 0 &&
            index < entries.length) {
          final current = entries[index].url?.uriValue ?? frame.current;
          final aftersaleLanding =
              _isAftersaleRoute &&
              current.host == 'mall.bilibili.com' &&
              current.path == '/neul-next/index.html' &&
              await controller.evaluateJavascript(
                    source: "document.documentElement.dataset.ppPage === 'aftersale'",
                  ) ==
                  true;
          final webTicketLanding =
              MallNavigation.pageKind(current) == MallPageKind.webTicket &&
              current.host == 'mall.bilibili.com' &&
              widget.initialUrl?.host == 'show.bilibili.com';
          if (!_usesController(frame, controller) || frame != _active) {
            return true;
          }
          final floor = frame.firstDocumentIndex ?? 0;
          // Official pages can add the same URL or their no-referrer marker
          // during startup. They do not represent a page the user can return to.
          var previous = index - 1;
          for (; previous >= floor; previous--) {
            final uri = entries[previous].url?.uriValue;
            if (uri == null || uri.toString() == 'about:blank') continue;
            if (uri == current ||
                (aftersaleLanding &&
                    uri.host == 'mall.bilibili.com' &&
                    uri.path == '/neul/index.html' &&
                    MallNavigation.pageKind(uri) == MallPageKind.aftersale) ||
                (webTicketLanding && uri == widget.initialUrl) ||
                ((uri.fragment == 'noReffer=true' ||
                        current.fragment == 'noReffer=true') &&
                    uri.removeFragment() == current.removeFragment())) {
              continue;
            }
            break;
          }
          steps = previous < floor ? 0 : previous - index;
        }
        if (steps != 0) {
          _backFrame = frame;
          if (steps == -1) {
            await controller.goBack();
          } else {
            await controller.goBackOrForward(steps: steps);
          }
          return true;
        }
      }
    } on PlatformException catch (error) {
      debugPrint('Mall WebView back: ${error.code}');
      if (identical(_backFrame, frame)) _backFrame = null;
      if (!mounted || frame != _active) return true;
    }
    if (_frames.length > 1) {
      _close(frame);
      return true;
    }
    return false;
  }

  void _close(_MallFrame frame) {
    if (!_frames.contains(frame)) return;
    if (_frames.length == 1) {
      widget.onRootBack();
      return;
    }
    if (identical(_backFrame, frame)) _backFrame = null;
    frame.controller = null;
    setState(() => _frames.remove(frame));
    frame.load.dispose();
    _activityChanged();
  }

  void _fail(_MallFrame frame, String message, {bool rendererGone = false}) {
    if (!mounted || !_frames.contains(frame) || frame.rendererGone) return;
    setState(() {
      frame
        ..failure = message
        ..rendererGone = rendererGone;
      if (rendererGone) {
        frame.controller = null;
        if (identical(_backFrame, frame)) _backFrame = null;
      }
    });
    frame.load.finish(painted: false);
  }

  Future<void> _retry() async {
    final frame = _active;
    if (frame.failure == null) return;
    if (frame.windowId != null && !MallNavigation.isOfficial(frame.current)) {
      _close(frame);
      return;
    }
    if (frame.rendererGone) {
      setState(
        () => _frames[_frames.length - 1] = _MallFrame(current: frame.current),
      );
      frame.load.dispose();
    } else {
      final controller = frame.controller;
      if (controller == null) return;
      setState(() => frame.failure = null);
      frame.load.start();
      await _load(frame, frame.load.hasPainted ? null : frame.current);
    }
  }

  Future<void> _load(_MallFrame frame, Uri? target) async {
    final controller = frame.controller;
    if (controller == null || !_usesController(frame, controller)) return;
    try {
      if (target == null) {
        await controller.reload();
      } else {
        await controller.loadUrl(
          urlRequest: URLRequest(url: WebUri.uri(target)),
        );
      }
    } on PlatformException catch (error) {
      debugPrint('Mall WebView load: ${error.code}');
      if (_usesController(frame, controller)) _fail(frame, '网页加载失败，请重新加载');
    }
  }

  void _finishInterceptedLoad(_MallFrame frame) {
    if (!frame.load.hasPainted) {
      _fail(frame, '网页加载已中断，请重新加载');
    } else {
      frame.load.finish(painted: false);
    }
  }

  Future<void> _intercept(_MallFrame frame, Uri target) async {
    if (!mounted || frame != _active) return;
    if (frame.windowId != null && !frame.load.hasPainted) {
      _close(frame);
      frame = _active;
    } else {
      _finishInterceptedLoad(frame);
    }
    await _allow(frame, target);
    if (mounted && frame == _active && _isActive) {
      await _refreshActiveSession();
    }
  }

  bool _trustedBridgeCall(_MallFrame frame, String token, String href) =>
      mounted &&
      frame == _active &&
      token == frame.bridgeToken &&
      MallNavigation.isAdapterOrigin(frame.current) &&
      Uri.tryParse(href)?.removeFragment() == frame.current.removeFragment();

  bool _isMainDocumentError(_MallFrame frame, WebResourceRequest request) =>
      request.isForMainFrame == true &&
      (_matchesDocument(frame, request.url) ||
          (frame.load.progress != null &&
              request.isRedirect == true &&
              MallNavigation.isOfficial(request.url.uriValue)));

  bool _matchesDocument(_MallFrame frame, WebUri? url) {
    if (!mounted ||
        !_frames.contains(frame) ||
        frame.rendererGone ||
        url == null) {
      return false;
    }
    final uri = url.uriValue;
    if (!MallNavigation.isOfficial(uri) &&
        !(frame.windowId != null && uri.toString() == 'about:blank')) {
      return false;
    }
    final document = uri.removeFragment();
    return document == frame.documentUri?.removeFragment() ||
        document == frame.current.removeFragment();
  }

  bool _isLogin(Uri uri) =>
      (MallNavigation.isOfficial(uri) &&
          uri.host == 'passport.bilibili.com' &&
          const {'/login', '/h5-app/passport/login'}.contains(uri.path)) ||
      (uri.scheme == 'bilibili' && uri.host == 'login');

  Future<bool> _allow(_MallFrame frame, Uri uri) async {
    if (await PiliScheme.openVideoLink(uri.toString())) return false;
    if (_isLogin(uri)) {
      if (_loginPrompt) return false;
      _loginPrompt = true;
      try {
        await Get.toNamed('/loginPage');
      } finally {
        _loginPrompt = false;
      }
      return false;
    }
    if (MallNavigation.isOfficial(uri)) return true;
    final sourceFrame = frame.windowId == null ? frame : _frames.first;
    if (uri.scheme == 'bilibili' &&
        MallNavigation.pageKind(sourceFrame.current) == MallPageKind.account) {
      final Object? shortcut;
      try {
        shortcut = await sourceFrame.controller?.evaluateJavascript(
          source:
              'window.__piliMallAdapter?.accountAppShortcut(${jsonEncode(uri.toString())}) ?? null;',
        );
      } on PlatformException catch (error) {
        debugPrint('Mall account shortcut: ${error.code}');
        return false;
      }
      if (!mounted || frame != _active) return false;
      if (shortcut == 'ticket') {
        if (frame != sourceFrame) _close(frame);
        _openPage(MallNavigation.ticketOrders);
        return false;
      }
      if (shortcut == 'receiving') {
        if (frame != sourceFrame) _close(frame);
        _openPage(
          MallNavigation.ticketOrders.replace(
            queryParameters: {'noTitleBar': '1', 'hashstatus': '3'},
          ),
        );
        return false;
      }
    }
    await _external(uri);
    return false;
  }

  Future<void> _external(Uri uri) async {
    if (_externalPrompt) return;
    _externalPrompt = true;
    try {
      final open = await showDialog<bool>(
        context: context,
        builder: (context) => WeekoDialog(
          title: const Text('打开外部链接'),
          content: Text(
            '此环节将使用外部应用打开 ${uri.host.isEmpty ? uri.scheme : uri.host}。',
          ),
          actions: WeekoActionRow(
            onCancel: () => Navigator.pop(context, false),
            onConfirm: () => Navigator.pop(context, true),
            confirmLabel: '打开',
          ),
        ),
      );
      if (open == true && mounted) {
        bool opened;
        try {
          opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
        } on PlatformException {
          opened = false;
        }
        if (!opened && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('无法打开外部链接，请检查对应应用是否已安装')),
          );
        }
      }
    } finally {
      _externalPrompt = false;
    }
  }

  Future<void> _ticketHelp() async {
    if (_externalPrompt) return;
    _externalPrompt = true;
    try {
      await showDialog<void>(
        context: context,
        builder: (context) {
          bool launchFailed = false;
          return StatefulBuilder(
            builder: (context, setState) => WeekoDialog(
              title: const Text('在哔哩哔哩打开电子票'),
              content: WeekoCard(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    '${launchFailed ? '无法打开哔哩哔哩，请确认已安装官方 App。\n\n' : ''}'
                    '在订单中心选择票务订单，然后打开电子票。订单未显示时，可先刷新或检查商城登录状态。若活动要求动态核销码或 NFC，请在哔哩哔哩 App 打开会员购 → 会员购中心 → 我的订单。入场方式以活动须知为准。',
                  ),
                ),
              ),
              actions: WeekoActionRow(
                onCancel: () => Navigator.pop(context),
                cancelLabel: '知道了',
                confirmLabel: '打开哔哩哔哩',
                onConfirm: Platform.isAndroid
                    ? () async {
                        bool? opened;
                        try {
                          opened = await const MethodChannel(
                            'com.example.piliplus/mall',
                          ).invokeMethod<bool>('openBilibili');
                        } on PlatformException catch (error) {
                          debugPrint('Mall ticket help: ${error.code}');
                        }
                        if (opened != true && context.mounted) {
                          setState(() => launchFailed = true);
                        }
                      }
                    : null,
              ),
            ),
          );
        },
      );
    } finally {
      _externalPrompt = false;
    }
  }

  Future<void> _open(MallDestination destination) async {
    final frame = _active;
    if (MallDestination.fromUri(frame.current) == destination) return;
    final target = Uri.parse(destination.url);
    if (MallNavigation.opensSecondary(frame.current, target)) {
      await _openPage(target);
    } else {
      await _load(frame, target);
    }
  }

  Uri _resolveNavigation(_MallFrame frame, Uri target) {
    final normalized = MallNavigation.normalize(target);
    final source = frame.windowId == null ? frame : _frames.first;
    return MallNavigation.pageKind(source.current) == MallPageKind.account
        ? MallNavigation.accountNavigation(normalized)
        : normalized;
  }

  Future<void> _openPage(Uri uri, {bool restoreParent = false}) async {
    if (_openingPage || !mounted) return;
    final frame = _active;
    final controller = frame.controller;
    if (widget.depth >= MallNavigation.maxSecondaryDepth) {
      await _load(frame, uri);
      return;
    }
    _openingPage = true;
    try {
      if (restoreParent) {
        if (controller == null) return;
        final canGoBack = await controller.canGoBack();
        if (!_usesController(frame, controller) || frame != _active) return;
        if (canGoBack) {
          _backFrame = frame;
          await controller.goBack();
          if (!_usesController(frame, controller) || frame != _active) return;
        } else {
          setState(() => frame.current = uri);
          await _adapt(frame);
          return;
        }
      }
      if (!mounted) return;
      await Get.to<void>(
        () => MallPage(initialUrl: uri, depth: widget.depth + 1),
        routeName: MallNavigation.pageKind(uri) == MallPageKind.product
            ? '/mallDetail'
            : '/mall/${MallNavigation.pageKind(uri)!.name}',
      );
    } on PlatformException catch (error) {
      debugPrint('Mall restore navigation: ${error.code}');
      if (identical(_backFrame, frame)) _backFrame = null;
    } finally {
      _openingPage = false;
    }
  }

  Widget _webView(_MallFrame frame) => InAppWebView(
    key: frame.key,
    windowId: frame.windowId,
    webViewEnvironment: webViewEnvironment,
    initialUserScripts: UnmodifiableListView([
      UserScript(
        source:
            '(() => { const piliMallBridgeToken = ${jsonEncode(frame.bridgeToken)};\n'
            '$_adapter\n})();',
        injectionTime: UserScriptInjectionTime.AT_DOCUMENT_END,
        forMainFrameOnly: true,
        allowedOriginRules: {
          for (final host in MallNavigation.adapterHosts) 'https://$host',
        },
      ),
    ]),
    initialSettings: InAppWebViewSettings(
      clearCache: false,
      transparentBackground: true,
      userAgent: BrowserUa.mob,
      useHybridComposition: false,
      useShouldOverrideUrlLoading: true,
      javaScriptEnabled: true,
      supportMultipleWindows: true,
      javaScriptCanOpenWindowsAutomatically: true,
      useOnRenderProcessGone: true,
      forceDark: ForceDark.OFF,
      algorithmicDarkeningAllowed: false,
      mixedContentMode: MixedContentMode.MIXED_CONTENT_NEVER_ALLOW,
    ),
    initialUrlRequest: frame.windowId == null
        ? URLRequest(url: WebUri.uri(frame.current))
        : null,
    onWebViewCreated: (controller) {
      controller
        ..addJavaScriptHandler(
          handlerName: 'piliMallPageFamily',
          callback: (args) {
            if (args
                case [
                  final String token,
                  final String href,
                  final String family,
                ]
                when _usesController(frame, controller) &&
                    _trustedBridgeCall(frame, token, href) &&
                    MallNavigation.isGenericLanding(frame.current)) {
              MallPageKind? kind;
              for (final candidate in MallPageKind.values) {
                if (MallNavigation.webFamily(candidate) == family) {
                  kind = candidate;
                  break;
                }
              }
              if (kind == frame.landingKind) return;
              setState(() => frame.landingKind = kind);
              _adapt(frame);
            }
          },
        )
        ..addJavaScriptHandler(
          handlerName: 'piliMallScroll',
          callback: (args) {
            if (args
                case [final String token, final String href, final Map data]
                when _usesController(frame, controller) &&
                    _trustedBridgeCall(frame, token, href) &&
                    _isActive &&
                    !_keyboardVisible &&
                    widget.onPageScroll != null) {
              final delta = data['delta'];
              if (delta is! num ||
                  !delta.isFinite ||
                  data['ended'] is! bool ||
                  data['top'] is! bool) {
                return;
              }
              widget.onPageScroll!(
                delta.toDouble(),
                data['ended'] as bool,
                data['top'] as bool,
              );
            }
          },
        );
      if (mounted && _frames.contains(frame) && !frame.rendererGone) {
        setState(() => frame.controller = controller);
        _syncAndroidViewActivity();
      }
    },
    onProgressChanged: (_, progress) {
      if (mounted && _frames.contains(frame) && !frame.rendererGone) {
        frame.load.advance(progress);
      }
    },
    onLoadStart: (controller, url) async {
      if (!_usesController(frame, controller) || url == null) {
        return;
      }
      frame
        ..lastGeometry = null
        ..lastThemeKey = null
        ..lastShell = null;
      final uri = url.uriValue;
      final normalized = _resolveNavigation(frame, uri);
      final secondary =
          frame.windowId != null && _opensSecondary(frame, normalized);
      final intercepted =
          (_isLogin(normalized) || !MallNavigation.isOfficial(normalized)) &&
          !(frame.windowId != null && uri.toString() == 'about:blank');
      if (secondary || intercepted || normalized != uri) {
        try {
          await controller.stopLoading();
        } on PlatformException catch (error) {
          debugPrint('Mall stop navigation: ${error.code}');
          if (!intercepted) return;
        }
        if (!_usesController(frame, controller)) return;
      }
      if (secondary) {
        if (_usesController(frame, controller) && frame == _active) {
          _close(frame);
          _openPage(normalized);
        }
        return;
      }
      if (intercepted) {
        await _intercept(frame, normalized);
        return;
      }
      if (normalized != uri) {
        await _load(frame, normalized);
        return;
      }
      if (mounted) {
        setState(() {
          frame
            ..current = uri
            ..documentUri = uri
            ..landingKind = null
            ..failure = null;
        });
        frame.load.start();
      }
    },
    onUpdateVisitedHistory: (controller, url, _) {
      if (!_usesController(frame, controller)) return;
      final returning = identical(_backFrame, frame);
      if (returning && url != null) _backFrame = null;
      if (url != null &&
          frame == _active &&
          !returning &&
          url.uriValue != frame.current &&
          _opensSecondary(frame, url.uriValue)) {
        // A same-document router has already committed its history entry.
        // Restore its parent before opening the one native product route.
        _openPage(url.uriValue, restoreParent: true);
        return;
      }
      if (url != null &&
          MallNavigation.isOfficial(url.uriValue) &&
          mounted &&
          !frame.rendererGone) {
        if (frame.current != url.uriValue) {
          setState(() {
            frame
              ..current = url.uriValue
              ..landingKind = null;
          });
        }
        _adapt(frame);
      }
    },
    onPageCommitVisible: (controller, url) async {
      if (!_usesController(frame, controller) ||
          !_matchesDocument(frame, url) ||
          frame.failure != null ||
          frame.load.hasPainted) {
        return;
      }
      if (url!.uriValue.toString() == 'about:blank') return;
      await _adapt(frame, force: true);
      if (_usesController(frame, controller) &&
          _matchesDocument(frame, url) &&
          frame.failure == null) {
        frame.load.commit();
      }
    },
    onLoadStop: (controller, url) async {
      if (!_usesController(frame, controller) ||
          !_matchesDocument(frame, url) ||
          frame.failure != null) {
        return;
      }
      await _adapt(frame, force: true);
      if (!_usesController(frame, controller) ||
          !_matchesDocument(frame, url) ||
          frame.failure != null) {
        return;
      }
      frame.load.finish(painted: url!.uriValue.toString() != 'about:blank');
      if (frame.firstDocumentIndex == null &&
          url.uriValue == frame.current &&
          MallNavigation.isOfficial(url.uriValue)) {
        try {
          final history = await controller.getCopyBackForwardList();
          if (!_usesController(frame, controller)) return;
          if (_matchesDocument(frame, url)) {
            frame.firstDocumentIndex ??= history?.currentIndex;
          }
        } on PlatformException catch (error) {
          debugPrint('Mall document history: ${error.code}');
          if (!_usesController(frame, controller)) return;
        }
      }
      if (mounted && frame == _active && _isActive) {
        await _refreshActiveSession();
      }
      if (Platform.isAndroid &&
          _usesController(frame, controller) &&
          identical(frame, _active) &&
          url.uriValue.host == 'mall.bilibili.com') {
        final now = DateTime.now();
        final lastTrim = _lastStaticCacheTrim;
        if (lastTrim == null || now.difference(lastTrim).inMinutes >= 15) {
          _lastStaticCacheTrim = now;
          try {
            final result = await controller.callAsyncJavaScript(
              functionBody: '''
              await new Promise(resolve => setTimeout(resolve, 1500));
              return await window.__piliMallAdapter?.trimStaticCache(64 * 1024 * 1024);
            ''',
            );
            if (result?.error case final String error) {
              debugPrint('Mall static cache trim failed: $error');
            }
          } on PlatformException catch (error) {
            debugPrint('Mall static cache trim: ${error.code}');
          }
        }
      }
    },
    onReceivedError: (controller, request, error) {
      if (_usesController(frame, controller) &&
          _isMainDocumentError(frame, request)) {
        _fail(frame, '网页加载失败（${error.type}），请检查网络后重试');
      }
    },
    onReceivedHttpError: (controller, request, response) {
      if (_usesController(frame, controller) &&
          _isMainDocumentError(frame, request)) {
        _fail(frame, '网页服务返回 ${response.statusCode}，请稍后重试');
      }
    },
    onRenderProcessGone: (_, _) =>
        _fail(frame, '网页渲染进程已退出，请重新加载', rendererGone: true),
    shouldOverrideUrlLoading: (controller, action) async {
      if (!action.isForMainFrame) return NavigationActionPolicy.ALLOW;
      if (!_usesController(frame, controller)) {
        return NavigationActionPolicy.CANCEL;
      }
      final target = action.request.url?.uriValue;
      if (target == null) {
        _fail(frame, '无法识别该网页地址');
        return NavigationActionPolicy.CANCEL;
      }
      if (frame.windowId != null && target.toString() == 'about:blank') {
        return NavigationActionPolicy.ALLOW;
      }
      final normalized = _resolveNavigation(frame, target);
      if (_isLogin(normalized) ||
          !MallNavigation.isOfficial(normalized) ||
          BiliVideoLink.isVideo(normalized)) {
        await _intercept(frame, normalized);
        return NavigationActionPolicy.CANCEL;
      }
      if ((action.request.method == null || action.request.method == 'GET') &&
          _opensSecondary(frame, normalized)) {
        if (frame.windowId != null) {
          _close(frame);
        } else {
          _finishInterceptedLoad(frame);
        }
        _openPage(normalized);
        return NavigationActionPolicy.CANCEL;
      }
      if (normalized != target) {
        await _load(frame, normalized);
        return NavigationActionPolicy.CANCEL;
      }
      return NavigationActionPolicy.ALLOW;
    },
    onCreateWindow: (controller, action) async {
      if (!_usesController(frame, controller) || frame != _active) return false;
      final target = action.request.url?.uriValue;
      final normalized = target == null
          ? null
          : _resolveNavigation(frame, target);
      if (normalized != null &&
          normalized.toString() != 'about:blank' &&
          !await _allow(frame, normalized)) {
        return false;
      }
      if (!_usesController(frame, controller) || frame != _active) return false;
      // Keep one window transport for the current native route. An additional
      // known GET can continue in that WebView without allocating a renderer.
      if (_frames.length > 1) {
        if (normalized != null &&
            MallNavigation.isOfficial(normalized) &&
            (action.request.method == null || action.request.method == 'GET')) {
          await _load(frame, normalized);
        }
        return false;
      }
      if (normalized != null &&
          (action.request.method == null || action.request.method == 'GET') &&
          _opensSecondary(frame, normalized)) {
        _openPage(normalized);
        return false;
      }
      setState(
        () => _frames.add(
          _MallFrame(
            current: normalized ?? Uri.parse('about:blank'),
            windowId: action.windowId,
          ),
        ),
      );
      return true;
    },
    onCloseWindow: (_) {
      if (mounted) _close(frame);
    },
  );

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.of(context);
    final frame = _active;
    final selected = MallDestination.fromUri(frame.current);
    final routeKind = MallNavigation.pageKind(
      widget.initialUrl ?? frame.current,
    );
    final currentKind = _pageKind(frame);
    final shareLink = MallNavigation.shareLink(frame.current);
    final rootPage = widget.initialUrl == null;
    final showTicketTools =
        rootPage ||
        const {
          MallPageKind.ticketActivity,
          MallPageKind.ticketDetail,
          MallPageKind.ticketMovie,
          MallPageKind.ticketCollection,
          MallPageKind.ticketOrder,
          MallPageKind.orderDetail,
          MallPageKind.webTicket,
          MallPageKind.receiving,
        }.contains(routeKind);
    final canHighlight = MallNavigation.supportsTicketHighlight(currentKind);
    final ticketUri = frame.current.removeFragment();
    return Scaffold(
      primary: false,
      appBar: AppBar(
        primary: false,
        toolbarHeight: rootPage ? mallRootToolbarHeight : null,
        leadingWidth: 60,
        leading: Padding(
          padding: const EdgeInsetsDirectional.only(start: 12),
          child: Center(
            child: MxBackIsland(onPressed: widget.onRootBack),
          ),
        ),
        title: Text(
          currentKind?.label ??
              (selected == MallDestination.home ? null : selected?.label) ??
              '会员购',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 12),
            child: Center(
              child: MxCapsuleIsland(
                children: [
                  if (shareLink != null)
                    MallLinkMenu(uri: shareLink, inIsland: true),
                  if (showTicketTools &&
                      currentKind != MallPageKind.ticketOrder &&
                      currentKind != MallPageKind.webTicket)
                    MxIslandAction(
                      tooltip: '电子票',
                      onPressed: () => _openPage(MallNavigation.ticketOrders),
                      icon: const Icon(Icons.confirmation_number_outlined),
                    ),
                  if (_isActive &&
                      frame.failure == null &&
                      (Theme.of(context).platform == .android ||
                          Theme.of(context).platform == .iOS) &&
                      canHighlight)
                    MallTicketBrightnessButton(
                      key: ValueKey((frame, ticketUri)),
                      inIsland: true,
                      onHighlight: (enabled) {
                        final next = enabled ? ticketUri : null;
                        if (frame.highlightedTicket == next) return;
                        frame.highlightedTicket = next;
                        if (mounted) _adapt(frame);
                      },
                    ),
                  if (showTicketTools)
                    Builder(
                      builder: (btnContext) => MxIslandAction(
                        tooltip: '票务工具',
                        onPressed: frame.controller == null
                            ? null
                            : () {
                                showMxPopoverMenu<MallTicketDestination?>(
                                  context: btnContext,
                                  anchor: mxAnchorFromContext(btnContext),
                                  minWidth: 184,
                                  maxWidth: 240,
                                  items: [
                                    for (final destination
                                        in MallTicketDestination.values)
                                      if (destination !=
                                          MallTicketDestination
                                              .electronicTicket)
                                        MxMenuOption<MallTicketDestination?>(
                                          value: destination,
                                          label: destination.label,
                                        ),
                                    if (canHighlight)
                                      MxMenuOption<MallTicketDestination?>(
                                        value: null,
                                        label: '在哔哩哔哩打开电子票',
                                        onTap: _ticketHelp,
                                      ),
                                  ],
                                ).then((destination) {
                                  if (destination == null ||
                                      !mounted ||
                                      frame != _active)
                                    return;
                                  final target = Uri.parse(destination.url);
                                  if (_opensSecondary(frame, target)) {
                                    _openPage(target);
                                  } else if (MallNavigation.pageKind(target) ==
                                          null ||
                                      MallNavigation.pageKind(frame.current) !=
                                          MallNavigation.pageKind(target)) {
                                    _load(frame, target);
                                  }
                                });
                              },
                        icon: const Icon(Icons.more_vert_outlined),
                      ),
                    ),
                  MxIslandAction(
                    tooltip: '刷新商城',
                    onPressed: frame.failure != null
                        ? _retry
                        : frame.controller == null
                        ? null
                        : () => _load(frame, null),
                    icon: const Icon(Icons.refresh),
                  ),
                ],
              ),
            ),
          ),
        ],
        bottom: MallToolbarBottom(
          rootPage: rootPage,
          selected: selected,
          onSelected: frame.controller == null ? null : _open,
          load: frame.load,
        ),
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          if (_viewportWidth != constraints.maxWidth) {
            _viewportWidth = constraints.maxWidth;
            _updateGeometry();
          }
          return ColoredBox(
            color: currentKind == MallPageKind.webTicket
                ? Colors.white
                : Theme.of(context).scaffoldBackgroundColor,
            child: Stack(
              fit: StackFit.expand,
              children: [
                IndexedStack(
                  index: _frames.length - 1,
                  children: [
                    for (final frame in _frames)
                      frame.rendererGone
                          ? const SizedBox.expand()
                          : _webView(frame),
                  ],
                ),
                if (frame.failure == null)
                  Positioned.fill(
                    child: ListenableBuilder(
                      listenable: frame.load,
                      child: MallLoadingSurface(
                        kind: currentKind,
                        home: rootPage && selected == MallDestination.home,
                      ),
                      builder: (context, skeleton) {
                        final painted = frame.load.hasPainted;
                        return IgnorePointer(
                          ignoring: painted,
                          child: AbsorbPointer(
                            child: AnimatedSwitcher(
                              duration: MediaQuery.disableAnimationsOf(context)
                                  ? Duration.zero
                                  : const Duration(milliseconds: 140),
                              child: painted
                                  ? const SizedBox.shrink()
                                  : skeleton,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                if (frame.failure != null)
                  Positioned.fill(
                    child: ColoredBox(
                      color: scheme.surface,
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.cloud_off_outlined),
                              const SizedBox(height: 12),
                              Text(frame.failure!, textAlign: TextAlign.center),
                              const SizedBox(height: 12),
                              FilledButton(
                                onPressed: _retry,
                                child: const Text('重新加载'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}
