import 'dart:async';
import 'dart:developer' as developer;

import 'package:PiliPlus/mx/config/config_bus.dart';
import 'package:PiliPlus/mx/display/display_options.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';

abstract final class AndroidDisplay {
  static const _channel = MethodChannel('com.example.piliplus/display');

  static Future<Map<String, dynamic>> capabilities() async =>
      (await _channel.invokeMapMethod<String, dynamic>('capabilities'))!;

  static Future<void> _send(String method, Object? value) async {
    try {
      await _channel.invokeMethod<void>(method, value);
    } on PlatformException catch (error, stack) {
      developer.log('Android display $method', error: error, stackTrace: stack);
    }
  }

  static void rate(int? value) => unawaited(_send('rate', value));
  static void colorMode(String mode) => unawaited(_send('colorMode', mode));
}

class AndroidPlaybackDisplay {
  AndroidPlaybackDisplay({
    required this.readPlayer,
    required this.canMatch,
  }) {
    MxConfigBus.instance.revision(.player).addListener(_applyPreferences);
  }

  final NativePlayer? Function() readPlayer;
  final bool Function() canMatch;
  Timer? _idle;
  int? _rate;

  static int? videoRate(double? fps) => switch (fps) {
    final fps? when fps.isFinite && fps > 0 =>
      fps < 27
          ? 24
          : fps < 45
          ? 30
          : 60,
    _ => null,
  };

  void interaction() {
    _idle?.cancel();
    _hint(null);
    if (!Pref.adaptiveVideoRefresh || !canMatch()) return;
    _idle = Timer(const Duration(seconds: 3), () {
      if (!canMatch()) return;
      final fps = readPlayer()?.getProperty('container-fps');
      _hint(videoRate(double.tryParse(fps ?? '')));
    });
  }

  void _hint(int? rate) {
    if (rate == _rate) return;
    _rate = rate;
    AndroidDisplay.rate(rate);
  }

  void _applyPreferences() {
    interaction();
    if (readPlayer() case final player?) {
      applyColor(player);
    }
  }

  static void applyColor(NativePlayer player, {bool decoded = true}) {
    final preset = Pref.hdrPreset;
    player
      ..setProperty('target-colorspace-hint', preset.colorHint)
      ..setProperty('tone-mapping', preset.toneMapping);
    if (decoded) updateWindowColor(player);
  }

  static void updateWindowColor(NativePlayer player) {
    final preset = Pref.hdrPreset;
    final primaries = player.getProperty('video-params/primaries');
    final gamma = player.getProperty('video-params/gamma');
    final hdr = gamma == 'pq' || gamma == 'hlg';
    AndroidDisplay.colorMode(switch ((preset, hdr, primaries)) {
      (HdrPreset.soft, _, _) => 'default',
      (_, true, _) => 'hdr',
      (_, _, 'bt.2020' || 'display-p3') => 'wide',
      _ => 'default',
    });
  }

  void dispose() {
    _idle?.cancel();
    _hint(null);
    MxConfigBus.instance.revision(.player).removeListener(_applyPreferences);
    AndroidDisplay.colorMode('default');
  }
}
