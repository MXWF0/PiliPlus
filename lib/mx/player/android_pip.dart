import 'dart:async';

import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/services/service_locator.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

class AndroidPipVideoBounds extends SingleChildRenderObjectWidget {
  const AndroidPipVideoBounds({super.key, required super.child});

  static const _channel = MethodChannel('com.example.piliplus/pip');

  static void installActions() {
    _channel.setMethodCallHandler((call) async {
      if (call.method != 'action') throw MissingPluginException(call.method);
      final player = PlPlayerController.instance;
      if (player == null || player.videoPlayerController == null) return;
      switch (call.arguments) {
        case 'rewind':
          final milliseconds = player.positionInMilliseconds - 10000;
          await player.seekTo(
            Duration(milliseconds: milliseconds < 0 ? 0 : milliseconds),
          );
        case 'toggle':
          if (player.playerStatus.isPlaying) {
            await player.pause();
          } else {
            await player.play();
          }
        case 'next':
          await videoPlayerServiceHandler?.skipToNext();
        case 'danmaku':
          final enabled = player.enableShowDanmakuAdaptive;
          enabled.value = !enabled.value;
          if (!player.tempPlayerConf) {
            await GStorage.setting.put(
              player.isLive
                  ? SettingBoxKey.enableShowLiveDanmaku
                  : SettingBoxKey.enableShowDanmaku,
              enabled.value,
            );
          }
        case 'refresh':
          await videoPlayerServiceHandler?.customAction('ACTION_REFRESH');
      }
    });
  }

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _PipVideoBounds(View.of(context).devicePixelRatio);

  @override
  void updateRenderObject(BuildContext context, RenderProxyBox renderObject) {
    (renderObject as _PipVideoBounds).pixelRatio =
        View.of(context).devicePixelRatio;
  }
}

class _PipVideoBounds extends RenderProxyBox {
  _PipVideoBounds(this.pixelRatio);

  double pixelRatio;
  Rect? _sent;
  Rect? _pending;

  @override
  void paint(PaintingContext context, Offset offset) {
    super.paint(context, offset);
    final rect = MatrixUtils.transformRect(getTransformTo(null), paintBounds);
    if (rect.isEmpty || !rect.isFinite || rect == _sent || rect == _pending) {
      return;
    }
    if (_pending == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final rect = _pending!;
        _pending = null;
        if (!attached) return;
        _sent = rect;
        unawaited(
          AndroidPipVideoBounds._channel.invokeMethod<void>('source', [
            (rect.left * pixelRatio).round(),
            (rect.top * pixelRatio).round(),
            (rect.right * pixelRatio).round(),
            (rect.bottom * pixelRatio).round(),
          ]),
        );
      });
    }
    _pending = rect;
  }
}
