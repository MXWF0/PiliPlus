import 'dart:async';

import 'package:PiliPlus/mx/player/playback_failover.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('hardware fallback runs once per media session', (tester) async {
    final actions = <PlaybackRecovery>[];
    final failover =
        PlaybackFailoverController(
            allowSoftware: () => true,
            allowLines: () => true,
            onRecovery: (action) async => actions.add(action),
          )
          ..reset('first', 2)
          ..setActive(true)
          ..error('Hardware decoder initialization failed');
    await tester.pump();
    failover
      ..reset('first', 2)
      ..setActive(true)
      ..error('Could not open codec');
    await tester.pump();
    expect(actions, [PlaybackRecovery.software]);
    failover
      ..reset('second', 2)
      ..setActive(true)
      ..error('Could not open codec');
    await tester.pump();
    expect(actions, [PlaybackRecovery.software, PlaybackRecovery.software]);
  });

  testWidgets(
    'pause and seek cancel the timeout; unchanged buffering restarts it',
    (
      tester,
    ) async {
      final actions = <PlaybackRecovery>[];
      final failover =
          PlaybackFailoverController(
              allowSoftware: () => true,
              allowLines: () => true,
              onRecovery: (action) async => actions.add(action),
            )
            ..reset(1, 2)
            ..setActive(true)
            ..bufferingChanged(true);
      await tester.pump(const Duration(seconds: 9));
      failover.setActive(false);
      await tester.pump(const Duration(seconds: 2));
      failover
        ..setActive(true)
        ..setSeeking(true)
        ..bufferingChanged(true)
        ..error('HTTP error 403 Forbidden');
      await tester.pump(const Duration(seconds: 20));
      expect(actions, isEmpty);
      failover.setSeeking(false);
      await tester.pump(const Duration(seconds: 9));
      expect(actions, isEmpty);
      await tester.pump(const Duration(seconds: 1));
      expect(actions, [PlaybackRecovery.nextLine]);
      failover.setActive(false);
    },
  );

  testWidgets('a resumed seek can supply the current native buffering state', (
    tester,
  ) async {
    final actions = <PlaybackRecovery>[];
    final failover =
        PlaybackFailoverController(
            allowSoftware: () => true,
            allowLines: () => true,
            onRecovery: (action) async => actions.add(action),
          )
          ..reset(1, 2)
          ..setActive(true)
          ..setSeeking(true)
          ..setSeeking(false, buffering: true);
    await tester.pump(const Duration(seconds: 10));
    expect(actions, [PlaybackRecovery.nextLine]);
    failover.setActive(false);
  });

  testWidgets(
    'codec failure during a line reload is retried once in software',
    (
      tester,
    ) async {
      final actions = <PlaybackRecovery>[];
      final lineReload = Completer<void>();
      final failover =
          PlaybackFailoverController(
              allowSoftware: () => true,
              allowLines: () => true,
              onRecovery: (action) async {
                actions.add(action);
                if (action == .nextLine) await lineReload.future;
              },
            )
            ..reset(1, 2)
            ..setActive(true)
            ..error('connection timed out')
            ..error('Could not open codec')
            ..error('Hardware decoder initialization failed');
      expect(actions, [PlaybackRecovery.nextLine]);
      lineReload.complete();
      await tester.pump();
      failover.error('Could not open codec');
      expect(actions, [PlaybackRecovery.nextLine, PlaybackRecovery.software]);
    },
  );

  testWidgets(
    'an opening error with codec fallback disabled still handles its network error',
    (
      tester,
    ) async {
      final actions = <PlaybackRecovery>[];
      final failover =
          PlaybackFailoverController(
              allowSoftware: () => true,
              allowLines: () => true,
              onRecovery: (action) async => actions.add(action),
            )
            ..reset(1, 2)
            ..setActive(true);
      const openingError = ('Could not open codec: HTTP error 403', false);
      final (event, allowCodecError) = openingError;
      expect(
        PlaybackFailoverController.handles(
          event,
          allowCodecError: allowCodecError,
        ),
        isTrue,
      );
      failover.error(event, allowCodecError: allowCodecError);
      await tester.pump();
      expect(actions, [PlaybackRecovery.nextLine]);
      expect(failover.software, isFalse);
    },
  );

  testWidgets('network errors are coalesced and exhausted is emitted once', (
    tester,
  ) async {
    var elapsed = Duration.zero;
    final actions = <PlaybackRecovery>[];
    final failover =
        PlaybackFailoverController(
            elapsed: () => elapsed,
            allowSoftware: () => true,
            allowLines: () => true,
            onRecovery: (action) async => actions.add(action),
          )
          ..reset(1, 2)
          ..setActive(true)
          ..error('Failed to open https://cdn.example/v');
    await tester.pump();
    failover
      ..error('HTTP error 403 Forbidden')
      ..error('tcp: ffurl_read returned 1');
    await tester.pump(const Duration(seconds: 7));
    expect(actions, [PlaybackRecovery.nextLine]);
    elapsed += const Duration(seconds: 8);
    await tester.pump(const Duration(seconds: 1));
    failover.error('HTTP error 403 Forbidden');
    expect(actions, [PlaybackRecovery.nextLine, PlaybackRecovery.exhausted]);
  });
}
