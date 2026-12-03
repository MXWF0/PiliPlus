import 'package:PiliPlus/mx/design/mx_floating_island.dart';
import 'package:PiliPlus/mx/design/mx_popover_menu.dart';
import 'package:PiliPlus/mx/player/screen_awake.dart';
import 'package:PiliPlus/utils/share_utils.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:flutter/services.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:material_ui/material_ui.dart';
import 'package:screen_brightness_platform_interface/screen_brightness_platform_interface.dart';

enum _LinkAction { share, copy }

class MallLinkMenu extends StatelessWidget {
  const MallLinkMenu({
    super.key,
    required this.uri,
    this.inIsland = false,
  });

  final Uri uri;
  final bool inIsland;

  void _open(BuildContext context) {
    showMxPopoverMenu<_LinkAction>(
      context: context,
      anchor: mxAnchorFromContext(context),
      minWidth: 168,
      maxWidth: 220,
      items: const [
        MxMenuOption(
          value: _LinkAction.share,
          label: '分享链接',
          leading: Icon(Icons.share_outlined, size: 18),
        ),
        MxMenuOption(
          value: _LinkAction.copy,
          label: '复制链接',
          leading: Icon(Icons.link_rounded, size: 18),
        ),
      ],
    ).then((action) {
      if (action == null) return;
      switch (action) {
        case _LinkAction.share:
          ShareUtils.shareText(uri.toString());
        case _LinkAction.copy:
          Utils.copyText(uri.toString());
      }
    });
  }

  @override
  Widget build(BuildContext context) => Builder(
    builder: (btnContext) => inIsland
        ? MxIslandAction(
            tooltip: '分享或复制链接',
            icon: const Icon(Icons.share_outlined),
            onPressed: () => _open(btnContext),
          )
        : IconButton(
            tooltip: '分享或复制链接',
            icon: const Icon(Icons.share_outlined),
            onPressed: () => _open(btnContext),
          ),
  );
}

class MallTicketBrightnessButton extends StatefulWidget {
  const MallTicketBrightnessButton({
    super.key,
    this.onHighlight,
    this.inIsland = false,
  });

  final ValueChanged<bool>? onHighlight;
  final bool inIsland;

  @override
  State<MallTicketBrightnessButton> createState() =>
      _MallTicketBrightnessButtonState();
}

class _MallTicketBrightnessButtonState extends State<MallTicketBrightnessButton>
    with WidgetsBindingObserver {
  // Serialize the application-level override across page replacements.
  static Future<void> _brightness = Future.value();
  bool _highlighted = false;
  bool _brightnessApplied = false;
  bool _keepsScreenOn = false;
  double? _previousBrightness;
  int _token = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  void _apply(bool enabled) {
    final platform = ScreenBrightnessPlatform.instance;
    final token = ++_token;
    _brightness = _brightness
        .catchError((Object error) {
          debugPrint('Mall ticket brightness queue: ${error.runtimeType}');
        })
        .then((_) async {
          try {
            if (enabled) {
              if (!_brightnessApplied) {
                _previousBrightness =
                    await platform.hasApplicationScreenBrightnessChanged
                    ? await platform.application
                    : null;
                await platform.setApplicationScreenBrightness(1);
                _brightnessApplied = true;
              }
              if (!_keepsScreenOn) {
                await ScreenAwake.ticket.set(true, owner: this);
                _keepsScreenOn = true;
              }
            } else {
              await _restore(platform);
            }
          } on Object catch (error) {
            debugPrint('Mall ticket brightness: ${error.runtimeType}');
            if (enabled) {
              try {
                await _restore(platform);
              } on Object catch (restoreError) {
                debugPrint('Mall ticket rollback: ${restoreError.runtimeType}');
              }
            }
            if (!mounted || token != _token) return;
            if (enabled) setState(() => _highlighted = false);
            SmartDialog.showToast(
              !enabled
                  ? '无法完全恢复票码高亮设置'
                  : error is MissingPluginException
                  ? '此设备不支持高亮票码'
                  : '无法高亮票码',
            );
            return;
          }
          if (enabled && mounted && token == _token) {
            widget.onHighlight?.call(true);
            SmartDialog.showToast('已开启高亮票码（亮度最大 · 屏幕常亮）');
          }
        });
  }

  Future<void> _restore(ScreenBrightnessPlatform platform) async {
    try {
      if (_brightnessApplied) {
        final previous = _previousBrightness;
        if (previous == null) {
          await platform.resetApplicationScreenBrightness();
        } else {
          await platform.setApplicationScreenBrightness(previous);
        }
        _brightnessApplied = false;
        _previousBrightness = null;
      }
    } finally {
      if (_keepsScreenOn) {
        await ScreenAwake.ticket.set(false, owner: this);
        _keepsScreenOn = false;
      }
    }
  }

  void _setHighlighted(bool enabled) {
    setState(() => _highlighted = enabled);
    if (!enabled) widget.onHighlight?.call(false);
    _apply(enabled);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == .hidden || state == .paused || state == .detached) {
      if (_highlighted) {
        _setHighlighted(false);
      } else if (_brightnessApplied || _keepsScreenOn) {
        _apply(false);
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (_highlighted) {
      widget.onHighlight?.call(false);
    }
    if (_highlighted || _brightnessApplied || _keepsScreenOn) {
      _apply(false);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = _highlighted ? ColorScheme.of(context).primary : null;
    final icon = Icon(
      _highlighted ? Icons.brightness_high : Icons.brightness_high_outlined,
    );
    return Semantics(
      toggled: _highlighted,
      child: widget.inIsland
          ? MxIslandAction(
              tooltip: _highlighted ? '关闭票码高亮' : '高亮票码',
              onPressed: () => _setHighlighted(!_highlighted),
              foregroundColor: color,
              icon: icon,
            )
          : IconButton(
              tooltip: _highlighted ? '关闭票码高亮' : '高亮票码',
              onPressed: () => _setHighlighted(!_highlighted),
              color: color,
              icon: icon,
            ),
    );
  }
}
