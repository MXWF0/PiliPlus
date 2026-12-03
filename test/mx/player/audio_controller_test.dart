import 'dart:async';
import 'dart:typed_data';

import 'package:PiliPlus/pages/audio/controller.dart';
import 'package:PiliPlus/plugin/pl_player/models/play_status.dart';
import 'package:PiliPlus/services/audio_handler.dart';
import 'package:PiliPlus/services/service_locator.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:media_kit/media_kit.dart';

class _Audio extends AudioController {
  _Audio(Future<Player> Function(PlayerConfiguration) createPlayer)
    : super(createPlayer: createPlayer);

  Future<void> switchTo(String url) => openMedia(url);
}

class _Events extends Fake implements PlayerStream {
  final bufferingEvents = StreamController<bool>.broadcast();

  @override
  Stream<bool> get buffering => bufferingEvents.stream;
  @override
  Stream<bool> get playing => const Stream.empty();
  @override
  Stream<bool> get completed => const Stream.empty();
  @override
  Stream<Duration> get position => const Stream.empty();
  @override
  Stream<Duration> get duration => const Stream.empty();
}

class _Player extends Fake implements Player {
  final opened = <String>[];
  int playCalls = 0;

  @override
  final _Events stream = _Events();
  @override
  final state = PlayerState();
  @override
  Future<void> setVolume(double volume, {bool synchronized = true}) async {}
  @override
  void setMediaHeader({
    String? userAgent,
    String? referer,
    Map<String, String>? headers,
  }) {}
  @override
  Future<void> open(
    Playable playable, {
    bool play = true,
    bool synchronized = true,
  }) async {
    opened.add((playable as Media).uri);
  }

  @override
  Future<void> play({bool synchronized = true}) async {
    playCalls++;
  }
}

class _MediaState extends Fake implements VideoPlayerServiceHandler {
  final buffering = <bool>[];

  @override
  void onUpdateState(
    PlayerStatus status,
    bool isBuffering,
    bool isLive, {
    required Duration position,
    required double speed,
    String? debugLabel,
  }) {
    buffering.add(isBuffering);
  }
}

void main() {
  setUpAll(() async {
    GStorage.setting = await Hive.openBox('audio-player', bytes: Uint8List(0));
  });
  tearDownAll(Hive.close);

  test('switching during initialization waits for one player and opens the latest track', () async {
    final pending = Completer<Player>();
    final player = _Player();
    addTearDown(player.stream.bufferingEvents.close);
    var creates = 0;
    final audio = _Audio((_) {
      creates++;
      return pending.future;
    });
    final oldHandler = videoPlayerServiceHandler;
    final handler = _MediaState();
    videoPlayerServiceHandler = handler;
    addTearDown(() => videoPlayerServiceHandler = oldHandler);

    final first = audio.switchTo('https://example.com/first');
    final second = audio.switchTo('https://example.com/second');
    expect(creates, 1);
    expect(player.opened, isEmpty);
    pending.complete(player);
    await Future.wait([first, second]);
    expect(player.opened, ['https://example.com/second']);
    expect(player.playCalls, 1);
    player.state.buffering = true;
    player.stream.bufferingEvents.add(true);
    await Future<void>.delayed(Duration.zero);
    expect(handler.buffering, [true]);
  });
}
