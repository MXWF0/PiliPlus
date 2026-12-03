import 'dart:async';

import 'package:PiliPlus/mx/config/config_bus.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:media_kit/media_kit.dart';

class LiveCatchUp {
  LiveCatchUp({required this.player, required this.isActive}) {
    MxConfigBus.instance.revision(.player).addListener(update);
  }

  final NativePlayer? Function() player;
  final bool Function() isActive;
  Timer? _timer;
  double _rate = 1;

  static double chooseRate(double? buffered, double current) {
    if (buffered == null || !buffered.isFinite || buffered <= 1.5) return 1;
    if (buffered >= 9) return 1.25;
    if (buffered >= 6) return 1.2;
    if (buffered >= 4 || current > 1) return 1.1;
    return 1;
  }

  void update() {
    if (!Pref.autoLiveCatchUp || !isActive()) {
      reset();
      return;
    }
    _timer ??= Timer.periodic(const Duration(seconds: 1), (_) {
      if (!isActive()) {
        reset();
        return;
      }
      if (player() case final native?) {
        final seconds = double.tryParse(
          native.getProperty('demuxer-cache-duration'),
        );
        _set(chooseRate(seconds, _rate));
      }
    });
  }

  void _set(double rate) {
    if (rate == _rate) return;
    _rate = rate;
    player()?.setProperty('speed', '$rate');
  }

  void reset() {
    _timer?.cancel();
    _timer = null;
    _set(1);
  }

  void dispose() {
    MxConfigBus.instance.revision(.player).removeListener(update);
    reset();
  }
}
