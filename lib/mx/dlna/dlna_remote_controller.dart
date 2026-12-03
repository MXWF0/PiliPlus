import 'dart:async';

import 'package:dlna_dart/dlna.dart';
import 'package:dlna_dart/xmlParser.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart'
    show AppLifecycleListener, AppLifecycleState, WidgetsBinding;
import 'package:xml/xml.dart';

typedef DlnaMedia = ({String url, String title});
typedef DlnaOption = ({int id, String label});

class DlnaCastRequest {
  const DlnaCastRequest({
    required this.media,
    this.live = false,
    this.episode,
    this.quality,
    this.episodes = const [],
    this.qualities = const [],
    this.resolve,
  });

  final DlnaMedia media;
  final bool live;
  final int? episode;
  final int? quality;
  final List<DlnaOption> episodes;
  final List<DlnaOption> qualities;
  final Future<DlnaMedia?> Function(int?, int?)? resolve;
}

typedef DlnaRemoteSnapshot = ({
  Duration? position,
  Duration? duration,
  String? transport,
  int? volume,
  bool? muted,
});

abstract final class DlnaStatusXml {
  static final _time = RegExp(
    r'^(\d{1,6}):([0-5]\d):([0-5]\d)(?:\.(\d{1,3}))?$',
  );

  static Duration? parseTime(String? text) {
    final match = text == null ? null : _time.firstMatch(text);
    if (match == null) return null;
    return Duration(
      hours: int.parse(match[1]!),
      minutes: int.parse(match[2]!),
      seconds: int.parse(match[3]!),
      milliseconds: int.parse((match[4] ?? '').padRight(3, '0')),
    );
  }

  static String seekTime(Duration position) {
    String field(int value) => value.toString().padLeft(2, '0');
    return '${field(position.inHours)}:'
        '${field(position.inMinutes % 60)}:${field(position.inSeconds % 60)}';
  }

  static XmlDocument? _document(String? xml) {
    if (xml == null ||
        xml.trim().isEmpty ||
        xml.length > 128 * 1024 ||
        xml.contains('<!DOCTYPE')) {
      return null;
    }
    try {
      return XmlDocument.parse(xml);
    } on XmlException {
      return null;
    }
  }

  static DlnaRemoteSnapshot read({
    String? position,
    String? transport,
    String? volume,
    String? mute,
  }) {
    String? readField(XmlDocument? document, String name) => document
        ?.descendants
        .whereType<XmlElement>()
        .where((element) => element.name.local == name)
        .firstOrNull
        ?.innerText
        .trim();
    final positionDoc = _document(position);
    final volumeValue = int.tryParse(
      readField(_document(volume), 'CurrentVolume') ?? '',
    );
    return (
      position: parseTime(readField(positionDoc, 'RelTime')),
      duration: parseTime(readField(positionDoc, 'TrackDuration')),
      transport: readField(_document(transport), 'CurrentTransportState'),
      volume: volumeValue?.clamp(0, 100),
      muted: switch (readField(_document(mute), 'CurrentMute')?.toLowerCase()) {
        '1' || 'true' => true,
        '0' || 'false' => false,
        _ => null,
      },
    );
  }

  static void checkCommand(String xml) {
    if (xml.trim().isEmpty) return;
    final document = _document(xml);
    if (document == null ||
        document.descendants.whereType<XmlElement>().any(
          (node) => node.name.local == 'Fault',
        )) {
      throw const FormatException('投屏设备返回了无效响应或 SOAP Fault');
    }
  }
}

class DlnaRemoteController extends ChangeNotifier {
  DlnaRemoteController(this.device, this.request)
    : media = request.media,
      episode = request.episode,
      quality = request.quality;

  final DLNADevice device;
  final DlnaCastRequest request;
  DlnaMedia media;
  int? episode;
  int? quality;
  Duration position = Duration.zero;
  Duration duration = Duration.zero;
  String? transport;
  String? error;
  int? volume;
  int? initialVolume;
  bool? muted;
  Duration? _seekDraft;
  int? _volumeDraft;
  Timer? _timer;
  AppLifecycleListener? _lifecycle;
  bool busy = false;
  bool _polling = false;
  bool _disposed = false;
  int _revision = 0;
  int _pollFailures = 0;
  int _pollCooldownTicks = 0;

  bool get canSeek => !request.live && duration > Duration.zero;
  bool get playing => transport == 'PLAYING';
  Duration get shownPosition => _seekDraft ?? position;
  int? get shownVolume => _volumeDraft ?? volume;

  Future<void> connect() async {
    final started = await _command('无法开始投屏', () => _open(media));
    if (started) await _startPolling();
  }

  Future<void> _startPolling() async {
    if (!_disposed && _lifecycle == null) {
      _lifecycle = AppLifecycleListener(onStateChange: _syncPolling);
      await _syncPolling(WidgetsBinding.instance.lifecycleState);
    }
  }

  Future<void> _syncPolling(AppLifecycleState? state) async {
    if (state == .hidden || state == .paused || state == .detached) {
      if (_timer case final timer?) {
        timer.cancel();
        _timer = null;
        ++_revision;
      }
      return;
    }
    if (_timer != null) return;
    _pollCooldownTicks = 0;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_pollCooldownTicks > 0) {
        _pollCooldownTicks--;
      } else {
        poll();
      }
    });
    await poll();
  }

  Future<void> _open(DlnaMedia source) async {
    final type = switch (Uri.parse(source.url).path.toLowerCase()) {
      final path when path.endsWith('.m3u8') => VideoMime.hls,
      final path when path.endsWith('.flv') => VideoMime.flv,
      _ => VideoMime.any,
    };
    DlnaStatusXml.checkCommand(
      await device.setUrl(source.url, title: source.title, type: type),
    );
    if (_disposed) return;
    DlnaStatusXml.checkCommand(await device.play());
    if (_disposed) return;
    position = duration = Duration.zero;
    transport = 'PLAYING';
  }

  Future<void> changeSource({int? episode, int? quality}) async {
    final resolve = request.resolve;
    if (resolve == null) return;
    final nextEpisode = episode ?? this.episode;
    final nextQuality = quality ?? this.quality;
    final started = await _command('无法切换投屏内容', () async {
      final next = await resolve(nextEpisode, nextQuality);
      if (_disposed) return;
      if (next == null) throw const FormatException('服务端没有可投屏地址');
      await _open(next);
      if (_disposed) return;
      media = next;
      this.episode = nextEpisode;
      this.quality = nextQuality;
    });
    if (started) await _startPolling();
  }

  Future<void> poll() async {
    if (_disposed ||
        (_lifecycle != null && _timer == null) ||
        _polling ||
        busy ||
        _seekDraft != null ||
        _volumeDraft != null) {
      return;
    }
    _polling = true;
    final revision = _revision;
    try {
      final results = await Future.wait([
        if (request.live) Future<String?>.value() else _query(device.position),
        _query(device.getTransportInfo),
        _query(device.getVolume),
        _query(device.getMute),
      ]);
      if (_disposed || revision != _revision) return;
      final next = DlnaStatusXml.read(
        position: results[0],
        transport: results[1],
        volume: results[2],
        mute: results[3],
      );
      if (next.transport == null &&
          next.position == null &&
          next.volume == null) {
        error ??= '暂时无法读取设备状态';
        if (_pollFailures < 3) _pollFailures++;
        _pollCooldownTicks = (1 << _pollFailures) - 1;
      } else {
        error = null;
        _pollFailures = _pollCooldownTicks = 0;
        duration = next.duration ?? duration;
        position = next.position ?? position;
        transport = next.transport ?? transport;
        volume = next.volume ?? volume;
        initialVolume ??= next.volume;
        muted = next.muted ?? muted;
      }
      notifyListeners();
    } finally {
      _polling = false;
    }
  }

  Future<String?> _query(Future<String> Function() request) async {
    try {
      return await request();
    } on Exception catch (error) {
      if (kDebugMode) debugPrint('DLNA status: ${error.runtimeType}');
      return null;
    }
  }

  Future<bool> _command(String message, Future<void> Function() action) async {
    if (_disposed || busy) return false;
    busy = true;
    ++_revision;
    error = null;
    notifyListeners();
    try {
      await action();
      return !_disposed;
    } on Exception catch (failure) {
      if (kDebugMode) debugPrint('DLNA command: ${failure.runtimeType}');
      error = message;
      return false;
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  void previewSeek(Duration next) {
    if (_disposed || busy) return;
    ++_revision;
    _seekDraft = next;
    notifyListeners();
  }

  Future<void> seek(Duration next) async {
    if (_disposed || busy) return;
    final target = Duration(
      milliseconds: next.inMilliseconds.clamp(0, duration.inMilliseconds),
    );
    _seekDraft = target;
    await _command('电视未能调整进度', () async {
      DlnaStatusXml.checkCommand(
        await device.seek(DlnaStatusXml.seekTime(target)),
      );
      if (!_disposed) position = target;
    });
    _seekDraft = null;
    if (!_disposed) notifyListeners();
  }

  void previewVolume(int next) {
    if (_disposed || busy) return;
    ++_revision;
    _volumeDraft = next;
    notifyListeners();
  }

  Future<void> setVolume(int next) async {
    if (_disposed || busy) return;
    _volumeDraft = next;
    await _command('电视未能调整音量', () async {
      DlnaStatusXml.checkCommand(await device.volume(next));
      if (!_disposed) volume = next;
    });
    _volumeDraft = null;
    if (!_disposed) notifyListeners();
  }

  Future<void> toggleMute() => _command('电视未能切换静音', () async {
    final next = muted != true;
    DlnaStatusXml.checkCommand(await device.mute(next));
    if (!_disposed) muted = next;
  });

  Future<void> playPause() => _command('电视未能切换播放状态', () async {
    final pause = playing;
    DlnaStatusXml.checkCommand(await (pause ? device.pause() : device.play()));
    if (!_disposed) transport = pause ? 'PAUSED_PLAYBACK' : 'PLAYING';
  });

  Future<void> stop() => _command('电视未能停止播放', () async {
    DlnaStatusXml.checkCommand(await device.stop());
    if (!_disposed) {
      transport = 'STOPPED';
      position = Duration.zero;
    }
  });

  @override
  void dispose() {
    _disposed = true;
    _lifecycle?.dispose();
    _timer?.cancel();
    super.dispose();
  }
}
