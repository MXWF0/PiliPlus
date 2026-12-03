import 'dart:io';

import 'package:PiliPlus/http/browser_ua.dart';
import 'package:PiliPlus/http/constants.dart';
import 'package:PiliPlus/models_new/live/live_room_play_info/stream.dart'
    as live;
import 'package:dio/dio.dart';

typedef LiveFragment = ({
  int sequence,
  Uri url,
  double seconds,
  bool keyframe,
  bool discontinuity,
});

class LiveFragmentPlaylist {
  const LiveFragmentPlaylist(this.initialization, this.fragments);

  final Uri initialization;
  final List<LiveFragment> fragments;

  factory LiveFragmentPlaylist.parse(Uri playlist, String text) {
    if (!text.startsWith('#EXTM3U')) {
      throw const FormatException('不是有效的直播播放列表');
    }
    Uri? initialization;
    final fragments = <LiveFragment>[];
    var sequence = 0;
    double? duration;
    var keyframe = true;
    var discontinuity = false;
    for (final rawLine in text.split('\n')) {
      final line = rawLine.trim();
      if (line.startsWith('#EXT-X-MEDIA-SEQUENCE:')) {
        sequence = int.parse(line.split(':').last);
      } else if (line.startsWith('#EXT-X-MAP:')) {
        final path = _initUri.firstMatch(line)?.group(1);
        if (path == null || line.contains('BYTERANGE=')) {
          throw const FormatException('直播初始化分片不受支持');
        }
        initialization ??= playlist.resolve(path);
        if (initialization != playlist.resolve(path)) break;
      } else if (line.startsWith('#EXT-BILI-AUX:')) {
        keyframe = line.split('|').elementAtOrNull(1) == 'K';
      } else if (line.startsWith('#EXTINF:')) {
        duration = double.parse(line.substring(8).split(',').first);
      } else if (line == '#EXT-X-DISCONTINUITY') {
        discontinuity = true;
      } else if (line.startsWith('#EXT-X-BYTERANGE:') ||
          (line.startsWith('#EXT-X-KEY:') &&
              line != '#EXT-X-KEY:METHOD=NONE')) {
        throw const FormatException('直播分片格式不支持录制');
      } else if (line.isNotEmpty && !line.startsWith('#') && duration != null) {
        if (!duration.isFinite || duration <= 0) {
          throw const FormatException('直播分片时长无效');
        }
        fragments.add((
          sequence: sequence++,
          url: playlist.resolve(line),
          seconds: duration,
          keyframe: keyframe,
          discontinuity: discontinuity,
        ));
        duration = null;
        keyframe = true;
        discontinuity = false;
      }
    }
    if (initialization == null) {
      throw const FormatException('此线路没有 fMP4 初始化分片');
    }
    return LiveFragmentPlaylist(initialization, fragments);
  }

  static final _initUri = RegExp(r'URI="([^"]+)"');
}

class LiveFragmentRecording {
  LiveFragmentRecording(this.file, Uri playlist) {
    completion = _capture(playlist);
  }

  final File file;
  late final Future<bool> completion;
  final _cancel = CancelToken();
  static final _cdn = Dio(
    BaseOptions(
      headers: {'User-Agent': BrowserUa.pc, 'Referer': HttpString.liveUrl},
      connectTimeout: const Duration(seconds: 6),
      receiveTimeout: const Duration(seconds: 6),
    ),
  );

  static Uri? source(List<live.Stream> streams) {
    for (final stream in streams) {
      for (final format in stream.format) {
        if (format.formatName != 'fmp4') continue;
        for (final codec in format.codec) {
          if (codec.urlInfo case [final route, ...]) {
            return Uri.parse(route.host + codec.baseUrl + route.extra);
          }
        }
      }
    }
    return null;
  }

  void stop() => _cancel.cancel('Live recording stopped');

  Future<List<int>> _bytes(Uri url) async => (await _cdn.getUri<List<int>>(
    url,
    options: Options(responseType: ResponseType.bytes),
    cancelToken: _cancel,
  )).data!;

  Future<bool> _capture(Uri url) async {
    final output = await file.open(mode: FileMode.write);
    int? next;
    Uri? initialization;
    var recorded = 0.0;
    try {
      while (!_cancel.isCancelled && recorded < 30) {
        final response = await _cdn.getUri<String>(
          url,
          options: Options(responseType: ResponseType.plain),
          cancelToken: _cancel,
        );
        final playlist = LiveFragmentPlaylist.parse(
          response.realUri,
          response.data!,
        );
        next ??= playlist.fragments
            .where((fragment) => fragment.keyframe)
            .lastOrNull
            ?.sequence;
        if (next != null) {
          if (initialization == null) {
            initialization = playlist.initialization;
            await output.writeFrom(await _bytes(initialization));
          } else if (playlist.initialization.path != initialization.path) {
            break;
          }
          for (final fragment in playlist.fragments) {
            if (fragment.sequence < next!) continue;
            if (fragment.sequence != next ||
                (recorded > 0 && fragment.discontinuity) ||
                recorded + fragment.seconds > 30) {
              return recorded > 0;
            }
            await output.writeFrom(await _bytes(fragment.url));
            recorded += fragment.seconds;
            next = fragment.sequence + 1;
          }
        }
        await Future.any([
          Future<void>.delayed(const Duration(milliseconds: 650)),
          _cancel.whenCancel,
        ]);
      }
    } on DioException catch (error) {
      if (!CancelToken.isCancel(error)) rethrow;
    } finally {
      await output.close();
    }
    return recorded > 0;
  }
}
