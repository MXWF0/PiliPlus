import 'package:synchronized/synchronized.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

enum ScreenAwake {
  player,
  ticket;

  static final _owners = <(ScreenAwake, Object)>{};
  static final _lock = Lock();

  Future<void> set(bool enabled, {required Object owner}) =>
      _lock.synchronized(() async {
        final reference = (this, owner);
        if (_owners.contains(reference) == enabled) return;
        // Only the first acquire and the last release change platform state.
        if (enabled ? _owners.isEmpty : _owners.length == 1) {
          await WakelockPlus.toggle(enable: enabled);
        }
        enabled ? _owners.add(reference) : _owners.remove(reference);
      });
}
