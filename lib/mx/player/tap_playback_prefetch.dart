import 'dart:io' show Platform;

import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/video.dart';
import 'package:PiliPlus/models/common/video/base_quality.dart';
import 'package:PiliPlus/models/common/video/video_type.dart';
import 'package:PiliPlus/models/video/play/url.dart';
import 'package:PiliPlus/models_new/video/video_detail/data.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/storage_pref.dart';

/// Capture failures while a speculative request may have no consumer.
Future<LoadingState<T>> loadPlaybackPrefetch<T>(
  Future<LoadingState<T>> Function() load,
) async {
  try {
    return await load();
  } catch (error, stack) {
    return Error('$error\n\n$stack');
  }
}

/// Request ownership follows a single navigation, including its CID lookup.
class TapPlaybackPrefetch {
  TapPlaybackPrefetch(this.bvid);

  static const argument = 'tapPlaybackPrefetch';
  final String bvid;
  int? _cid;
  Future<LoadingState<VideoDetailData>>? _detail;
  Future<LoadingState<PlayUrlModel>>? _play;

  static TapPlaybackPrefetch? beforeCid(String bvid) {
    if (!Platform.isAndroid) return null;
    return TapPlaybackPrefetch(bvid)
      ..startDetail(() => VideoHttp.videoIntro(bvid: bvid));
  }

  void startRoute(int cid, VideoType type, int? epId, int? seasonId) {
    final player = PlPlayerController.instance;
    final loggedIn = Accounts.video.isLogin;
    startPlay(
      cid,
      () => VideoHttp.videoUrl(
        cid: cid,
        bvid: bvid,
        qn: VideoQuality.hdrVivid.code,
        epid: epId,
        seasonId: seasonId,
        videoType: type == VideoType.pgc && !loggedIn ? VideoType.ugc : type,
        tryLook: player?.tryLook ?? (!loggedIn && Pref.p1080),
        voiceBalance:
            player?.enableAudioNormalization ??
            (Pref.audioNormalization != '0'),
      ),
    );
    if (type == VideoType.ugc) {
      startDetail(() => VideoHttp.videoIntro(bvid: bvid));
    }
  }

  void startDetail(Future<LoadingState<VideoDetailData>> Function() load) {
    _detail ??= loadPlaybackPrefetch(load);
  }

  void startPlay(int cid, Future<LoadingState<PlayUrlModel>> Function() load) {
    if (_cid != null) return;
    _cid = cid;
    _play = loadPlaybackPrefetch(load);
  }

  Future<LoadingState<VideoDetailData>>? takeDetail(String bvid) {
    if (bvid != this.bvid) return null;
    final result = _detail;
    _detail = null;
    return result;
  }

  Future<LoadingState<PlayUrlModel>>? takePlay(String bvid, int cid) {
    if (bvid != this.bvid || cid != _cid) return null;
    final result = _play;
    _play = null;
    return result;
  }

  static int? qualityForOpen(PlayUrlModel response, int preference) {
    final video = response.dash?.video;
    if (video == null || video.isEmpty || preference >= video.first.id) {
      return null;
    }
    if (video.any((item) => item.id <= preference)) return null;
    final advertised = response.supportFormats;
    if (advertised == null) return null;
    var target = -1;
    for (final format in advertised) {
      final id = format.quality;
      if (id != null && id <= preference && id > target) target = id;
    }
    return target == -1 ? null : target;
  }
}
