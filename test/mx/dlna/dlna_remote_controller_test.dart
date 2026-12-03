import 'dart:async';

import 'package:PiliPlus/mx/dlna/dlna_remote_controller.dart';
import 'package:PiliPlus/mx/dlna/dlna_remote_panel.dart';
import 'package:dlna_dart/dlna.dart';
import 'package:dlna_dart/xmlParser.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Renderer extends DLNADevice {
  _Renderer() : super(DeviceInfo('http://192.168.0.2', '', '客厅电视', []));

  Future<String>? pendingPosition;
  Future<String>? pendingSeek;
  bool rejectOpen = false;
  bool failStatus = false;
  int calls = 0;
  String? lastSeek;
  bool rejectSeek = false;
  bool paused = false;

  @override
  Future<String> setUrl(
    String url, {
    String? title,
    PlayType type = VideoMime.any,
  }) async => rejectOpen ? '<Envelope><Fault/></Envelope>' : '';

  @override
  Future<String> play() async => '';

  @override
  Future<String> position() {
    calls++;
    if (failStatus) return Future.value('');
    return pendingPosition ??
        Future.value(
          '<Response><RelTime>00:00:04</RelTime><TrackDuration>00:02:00</TrackDuration></Response>',
        );
  }

  @override
  Future<String> getTransportInfo() async => failStatus
      ? ''
      : '<CurrentTransportState>${paused ? 'PAUSED_PLAYBACK' : 'PLAYING'}</CurrentTransportState>';

  @override
  Future<String> getVolume() async =>
      failStatus ? '' : '<CurrentVolume>38</CurrentVolume>';

  @override
  Future<String> getMute() async => '<CurrentMute>0</CurrentMute>';

  @override
  Future<String> seek(String sk) async {
    lastSeek = sk;
    if (pendingSeek case final pending?) return pending;
    return rejectSeek ? '<Envelope><Fault/></Envelope>' : '';
  }

  @override
  Future<String> pause() async {
    paused = true;
    return '';
  }
}

const _request = DlnaCastRequest(
  media: (url: 'https://example.com/v', title: '样片'),
);

void main() {
  testWidgets(
    'source change recovers initial connection and resumes backed-off polling',
    (tester) async {
      tester.binding.handleAppLifecycleStateChanged(.resumed);
      final device = _Renderer()..rejectOpen = true;
      final remote = DlnaRemoteController(
        device,
        DlnaCastRequest(
          media: _request.media,
          resolve: (_, _) async =>
              (url: 'https://example.com/next', title: '下一集'),
        ),
      );
      addTearDown(remote.dispose);
      await remote.connect();
      expect(device.calls, 0);
      expect(remote.error, '无法开始投屏');
      device
        ..rejectOpen = false
        ..failStatus = true;
      await remote.changeSource(episode: 2);
      expect(device.calls, 1);
      expect(remote.error, '暂时无法读取设备状态');
      await tester.pump(const Duration(seconds: 1));
      expect(device.calls, 1);
      await tester.pump(const Duration(seconds: 1));
      expect(device.calls, 2);
      device.failStatus = false;
      await tester.pump(const Duration(seconds: 3));
      expect(device.calls, 2);
      await tester.pump(const Duration(seconds: 1));
      expect(device.calls, 3);
      expect(remote.error, isNull);
    },
  );

  test(
    'busy commands preserve an in-flight draft and ignore unresolved sources',
    () async {
      final device = _Renderer();
      final remote = DlnaRemoteController(device, _request);
      addTearDown(remote.dispose);
      await remote.poll();
      await remote.changeSource(quality: 80);
      expect(remote.quality, isNull);
      final seek = Completer<String>();
      device.pendingSeek = seek.future;
      final first = remote.seek(const Duration(seconds: 30));
      await remote.seek(const Duration(seconds: 60));
      await remote.setVolume(90);
      expect(remote.shownPosition.inSeconds, 30);
      expect(remote.shownVolume, 38);
      seek.complete('');
      await first;
      expect(remote.position.inSeconds, 30);
    },
  );
  test('reads prefixed SOAP fields and tolerates malformed optional responses', () {
    final snapshot = DlnaStatusXml.read(
      position:
          '<s:Envelope xmlns:s="urn:soap"><s:Body>'
          '<x:Result xmlns:x="urn:transport"><x:RelTime>01:12:04.25</x:RelTime>'
          '<TrackDuration>01:45:01</TrackDuration></x:Result></s:Body></s:Envelope>',
      transport:
          '<CurrentTransportState> TRANSITIONING </CurrentTransportState>',
      volume: '<CurrentVolume>140</CurrentVolume>',
      mute: '<CurrentMute>true</CurrentMute>',
    );
    expect(
      snapshot.position,
      const Duration(hours: 1, minutes: 12, seconds: 4, milliseconds: 250),
    );
    expect(
      snapshot.duration,
      const Duration(hours: 1, minutes: 45, seconds: 1),
    );
    expect(snapshot.transport, 'TRANSITIONING');
    expect(snapshot.volume, 100);
    expect(snapshot.muted, isTrue);
    expect(
      DlnaStatusXml.read(
        position: '<Response><RelTime>NOT_IMPLEMENTED</RelTime></Response>',
        mute: '<CurrentMute>',
        volume:
            '<!DOCTYPE x [<!ENTITY w "45">]><CurrentVolume>&w;</CurrentVolume>',
      ),
      (
        position: null,
        duration: null,
        transport: null,
        volume: null,
        muted: null,
      ),
    );
    expect(DlnaStatusXml.parseTime('00:61:00'), isNull);
  });

  test(
    'poll paused while dragging and an in-flight response cannot undo a seek',
    () async {
      final device = _Renderer();
      final remote = DlnaRemoteController(device, _request);
      addTearDown(remote.dispose);
      await remote.poll();
      expect(remote.position.inSeconds, 4);
      final pending = Completer<String>();
      device.pendingPosition = pending.future;
      final inFlight = remote.poll();
      remote.previewSeek(const Duration(seconds: 40));
      await remote.poll();
      expect(device.calls, 2);
      expect(remote.shownPosition.inSeconds, 40);
      await remote.seek(const Duration(seconds: 40));
      pending.complete('<RelTime>00:00:06</RelTime>');
      await inFlight;
      expect(device.lastSeek, '00:00:40');
      expect(remote.position.inSeconds, 40);
      device.rejectSeek = true;
      await remote.seek(const Duration(seconds: 63));
      expect(remote.error, '电视未能调整进度');
      expect(remote.shownPosition.inSeconds, 40);
    },
  );

  testWidgets('background polling stops without pausing the receiver', (
    tester,
  ) async {
    final binding = tester.binding;
    final device = _Renderer();
    final remote = DlnaRemoteController(device, _request);
    addTearDown(remote.dispose);
    binding.handleAppLifecycleStateChanged(.resumed);
    await remote.connect();
    expect(device.calls, 1);

    final pending = Completer<String>();
    device.pendingPosition = pending.future;
    final inFlight = remote.poll();
    binding
      ..handleAppLifecycleStateChanged(.inactive)
      ..handleAppLifecycleStateChanged(.hidden)
      ..handleAppLifecycleStateChanged(.paused);
    pending.complete('<RelTime>00:00:15</RelTime>');
    await inFlight;
    await tester.pump(const Duration(seconds: 10));
    expect(device.calls, 2);
    expect(remote.position.inSeconds, 4);
    expect(device.paused, isFalse);

    device.pendingPosition = null;
    binding
      ..handleAppLifecycleStateChanged(.hidden)
      ..handleAppLifecycleStateChanged(.inactive)
      ..handleAppLifecycleStateChanged(.resumed);
    await tester.pump();
    expect(device.calls, 3);
    await tester.pump(const Duration(seconds: 1));
    expect(device.calls, 4);
  });

  testWidgets('remote shows live state and the pause action updates it', (
    tester,
  ) async {
    final device = _Renderer();
    final remote = DlnaRemoteController(
      device,
      DlnaCastRequest(media: _request.media, live: true),
    );
    await remote.poll();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: DlnaRemotePanel(remote: remote)),
      ),
    );
    expect(find.text('直播遥控'), findsOneWidget);
    expect(find.text('播放进度'), findsNothing);
    expect(find.textContaining('播放中'), findsOneWidget);
    await tester.tap(find.byTooltip('暂停'));
    await tester.pumpAndSettle();
    expect(find.textContaining('已暂停'), findsOneWidget);
    expect(device.calls, 0);
    await tester.pumpWidget(const SizedBox.shrink());
    remote.dispose();
  });
}
