import 'dart:async';
import 'dart:developer' as developer;
import 'dart:io';

import 'package:PiliPlus/http/browser_ua.dart';
import 'package:PiliPlus/http/constants.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/video.dart';
import 'package:PiliPlus/models/common/video/base_quality.dart';
import 'package:PiliPlus/models/common/video/video_decode_type.dart';
import 'package:PiliPlus/models/common/video/video_type.dart';
import 'package:PiliPlus/models/video/play/url.dart';
import 'package:PiliPlus/models_new/video/video_detail/data.dart';
import 'package:PiliPlus/mx/player/tap_playback_prefetch.dart';
import 'package:PiliPlus/utils/video_utils.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

typedef EpisodePlayRequest = ({
  Object account,
  String bvid,
  int cid,
  int? epId,
  int? seasonId,
  VideoType videoType,
  bool tryLook,
  bool voiceBalance,
});

extension EpisodePlayUrl on EpisodePlayRequest {
  Future<LoadingState<PlayUrlModel>> fetch({
    required int quality,
    String? language,
    CancelToken? cancelToken,
  }) => VideoHttp.videoUrl(
    cid: cid,
    bvid: bvid,
    qn: quality,
    epid: epId,
    seasonId: seasonId,
    videoType: videoType,
    tryLook: tryLook,
    voiceBalance: voiceBalance,
    language: language,
    cancelToken: cancelToken,
  );
}

typedef NextEpisodeHit = ({
  Future<PlayUrlModel?> play,
  Future<VideoDetailData?>? detail,
});

class NextEpisodePrefetch {
  NextEpisodePrefetch({
    Future<LoadingState<PlayUrlModel>> Function(
      EpisodePlayRequest,
      CancelToken,
    )?
    load,
    Future<LoadingState<VideoDetailData>> Function(String, CancelToken)?
    loadDetail,
    Duration Function()? elapsed,
    this._accountChanges,
    this._configChanges,
    this._enabled,
  }) : _load = load ?? _fetch,
       _loadDetail =
           loadDetail ??
           ((bvid, cancel) => VideoHttp.videoIntro(
             bvid: bvid,
             cancelToken: cancel,
           )) {
    final timer = Stopwatch()..start();
    _elapsed = elapsed ?? (() => timer.elapsed);
    _accountChanges?.addListener(clear);
    _configChanges?.addListener(_onConfigChanged);
  }

  static const window = Duration(seconds: 20);
  static const _freshness = Duration(seconds: 60);
  static const _trace = bool.fromEnvironment('pili.next.prefetch.trace');
  static Future<File?>? _traceFile;
  static final _cdn = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 2),
      receiveTimeout: const Duration(seconds: 2),
      followRedirects: false,
      headers: {
        'user-agent': BrowserUa.pc,
        'referer': HttpString.baseUrl,
      },
    ),
  );

  final Future<LoadingState<PlayUrlModel>> Function(
    EpisodePlayRequest,
    CancelToken,
  )
  _load;
  final Future<LoadingState<VideoDetailData>> Function(String, CancelToken)
  _loadDetail;
  final Listenable? _accountChanges;
  final Listenable? _configChanges;
  final bool Function()? _enabled;
  late final Duration Function() _elapsed;
  int _generation = 0;
  bool _taken = false;
  ({
    EpisodePlayRequest request,
    Duration started,
    CancelToken cancel,
    NextEpisodeHit hit,
  })?
  _pending;

  static bool inWindow(Duration position, Duration duration) {
    final remaining = duration - position;
    return position > Duration.zero &&
        remaining > Duration.zero &&
        remaining <= window;
  }

  void start(
    EpisodePlayRequest request, {
    bool withDetail = false,
    required Future<void> Function(PlayUrlModel, CancelToken) warm,
  }) {
    if (_pending?.request == request) return;
    clear();
    final generation = _generation;
    final cancel = CancelToken();
    _record('start cid=${request.cid}');
    _pending = (
      request: request,
      started: _elapsed(),
      cancel: cancel,
      hit: (
        play: _loadAndWarm(request, cancel, warm),
        detail: withDetail
            ? loadPlaybackPrefetch(() => _loadDetail(request.bvid, cancel))
                  .then(
                    (result) =>
                        generation == _generation ? result.dataOrNull : null,
                  )
            : null,
      ),
    );
  }

  NextEpisodeHit? take(EpisodePlayRequest request) {
    final pending = _pending;
    if (pending == null) return null;
    if (pending.request != request ||
        _elapsed() - pending.started > _freshness) {
      clear();
      return null;
    }
    if (_taken) return null;
    _taken = true;
    final generation = _generation;
    return (
      play: pending.hit.play.then((response) {
        if (generation != _generation) return null;
        final state = response == null ? 'fallback' : 'reuse';
        _record('$state cid=${request.cid}');
        return response;
      }),
      detail: pending.hit.detail?.then(
        (response) => generation == _generation ? response : null,
      ),
    );
  }

  void clear() {
    _generation++;
    _taken = false;
    _pending?.cancel.cancel('Next episode changed');
    _pending = null;
  }

  void _onConfigChanged() {
    if (_enabled?.call() == false) clear();
  }

  void dispose() {
    _accountChanges?.removeListener(clear);
    _configChanges?.removeListener(_onConfigChanged);
    clear();
  }

  Future<PlayUrlModel?> _loadAndWarm(
    EpisodePlayRequest request,
    CancelToken cancel,
    Future<void> Function(PlayUrlModel, CancelToken) warm,
  ) async {
    final result = await loadPlaybackPrefetch(() => _load(request, cancel));
    if (result case Success(:final response) when !cancel.isCancelled) {
      unawaited(
        Future<void>.sync(() => warm(response, cancel)).onError(
          (error, stack) => developer.log(
            'Next episode CDN warmup failed',
            error: error,
            stackTrace: stack,
          ),
        ),
      );
      return response;
    }
    return null;
  }

  static Future<LoadingState<PlayUrlModel>> _fetch(
    EpisodePlayRequest request,
    CancelToken cancel,
  ) => request.fetch(
    quality: VideoQuality.hdrVivid.code,
    cancelToken: cancel,
  );

  static Future<void> warmConnection(
    PlayUrlModel response,
    CancelToken cancel, {
    required int quality,
    required List<VideoDecodeFormatType> codecs,
  }) async {
    final video = response.dash?.video;
    final urls =
        video != null && video.isNotEmpty && response.supportFormats != null
        ? VideoUtils.findTargetVideo(
            video,
            quality,
            response.acceptQuality,
            response.supportFormats!,
            codecs,
          ).$4.playUrls
        : response.durl?.firstOrNull?.playUrls;
    if (urls == null) return;
    final url = VideoUtils.playbackUrls(urls).firstOrNull;
    if (url == null) return;
    try {
      await _cdn.head<void>(url, cancelToken: cancel);
      _record('CDN HEAD completed');
    } on DioException catch (error) {
      if (CancelToken.isCancel(error)) return;
      final message = 'CDN HEAD: ${error.type.name}';
      developer.log(message);
      _record(message);
    }
  }

  static void _record(String event) {
    if (!_trace) return;
    final line =
        '${DateTime.now().toIso8601String()} PiliNextPrefetch $event\n';
    debugPrint(line.trimRight());
    _traceFile ??= getExternalStorageDirectory().then(
      (directory) => directory == null
          ? null
          : File('${directory.path}/next-prefetch-trace.log'),
    );
    unawaited(
      _traceFile!.then((file) async {
        await file?.writeAsString(line, mode: FileMode.append);
      }),
    );
  }
}
