import 'package:wakelock_plus/wakelock_plus.dart';

enum ScreenAwake {
  player,
  ticket;

  static final _owners = <ScreenAwake>{};

  Future<void> set(bool enabled) async {
    final acquired = enabled && _owners.add(this);
    if (!enabled) _owners.remove(this);
    try {
      await WakelockPlus.toggle(enable: _owners.isNotEmpty);
    } on Object {
      if (acquired) _owners.remove(this);
      rethrow;
    }
  }
}
