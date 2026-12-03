import 'dart:async';

import 'package:PiliPlus/mx/player/screen_awake.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
// Public test hook for the platform implementation.
// ignore: depend_on_referenced_packages
import 'package:wakelock_plus_platform_interface/wakelock_plus_platform_interface.dart';

class _Wake extends WakelockPlusPlatformInterface {
  final calls = <bool>[];
  Completer<void>? pendingEnable;
  bool failRelease = false;

  @override
  Future<void> toggle({required bool enable}) async {
    calls.add(enable);
    if (enable) await pendingEnable?.future;
    if (!enable && failRelease) throw PlatformException(code: 'release_failed');
  }
}

void main() {
  test(
    'references of the same type and queued toggles roll back on failure',
    () async {
      final previous = wakelockPlusPlatformInstance;
      final platform = _Wake()..pendingEnable = Completer<void>();
      wakelockPlusPlatformInstance = platform;
      addTearDown(() => wakelockPlusPlatformInstance = previous);

      final first = Object(), second = Object(), ticket = Object();
      final enabled = ScreenAwake.player.set(true, owner: first);
      final another = ScreenAwake.player.set(true, owner: second);
      final highlight = ScreenAwake.ticket.set(true, owner: ticket);
      await Future<void>.delayed(Duration.zero);
      expect(platform.calls, [true]);
      platform.pendingEnable!.complete();
      await Future.wait([enabled, another, highlight]);
      await ScreenAwake.player.set(true, owner: second);
      await ScreenAwake.player.set(false, owner: first);
      await ScreenAwake.ticket.set(false, owner: ticket);
      expect(platform.calls, [true]);

      platform.failRelease = true;
      await expectLater(
        ScreenAwake.player.set(false, owner: second),
        throwsA(isA<PlatformException>()),
      );
      platform.failRelease = false;
      await ScreenAwake.player.set(false, owner: second);
      expect(platform.calls, [true, false, false]);
    },
  );
}
