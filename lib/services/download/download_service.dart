import 'dart:async';
import 'dart:convert' show jsonDecode, jsonEncode;
import 'dart:io' show Directory, File, Platform;
import 'dart:math' as math;

import 'package:PiliPlus/grpc/dm.dart';
import 'package:PiliPlus/http/download.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/sponsor_block.dart';
import 'package:PiliPlus/http/video.dart';
import 'package:PiliPlus/models/common/video/base_quality.dart';
import 'package:PiliPlus/models_new/download/bili_download_entry_info.dart';
import 'package:PiliPlus/models_new/download/bili_download_media_file_info.dart';
import 'package:PiliPlus/models_new/pgc/pgc_info_model/episode.dart' as pgc;
import 'package:PiliPlus/models_new/pgc/pgc_info_model/result.dart';
import 'package:PiliPlus/models_new/video/video_detail/data.dart';
import 'package:PiliPlus/models_new/video/video_detail/episode.dart' as ugc;
import 'package:PiliPlus/models_new/video/video_detail/page.dart';
import 'package:PiliPlus/models_new/video/video_play_info/subtitle.dart';
import 'package:PiliPlus/mx/config/config_bus.dart';
import 'package:PiliPlus/mx/download/download_progress.dart';
import 'package:PiliPlus/mx/download/download_rate_limiter.dart';
import 'package:PiliPlus/mx/download/task_pool.dart';
import 'package:PiliPlus/services/download/download_manager.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/cache_manager.dart';
import 'package:PiliPlus/utils/connectivity_utils.dart';
import 'package:PiliPlus/utils/danmaku_utils.dart';
import 'package:PiliPlus/utils/extension/file_ext.dart';
import 'package:PiliPlus/utils/extension/string_ext.dart';
import 'package:PiliPlus/utils/id_utils.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/subtitle_utils.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart'
    show kDebugMode, debugPrint, VoidCallback;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:path/path.dart' as path;
import 'package:synchronized/synchronized.dart';

// ref https://github.com/10miaomiao/bilimiao2/blob/master/bilimiao-download/src/main/java/cn/a10miaomiao/bilimiao/download/DownloadService.kt

class DownloadService extends GetxService {
  static const _entryFile = 'entry.json';
  static const _indexFile = 'index.json';
  static const _maxDanmakuConcurrency = 4;

  final _entryChanges = Lock();
  final _metadataWrites = Lock();
  final _rateLimiter = DownloadRateLimiter();
  final _notification = MxDownloadProgress();
  late final _pool = DownloadTaskPool(
    Pref.downloadConcurrency,
    onChanged: _poolChanged,
    onError: (cid, error, stack) => Utils.reportError(error, stack),
  );
  StreamSubscription<bool>? _wifiSubscription;
  bool _hasWifi = false;
  int _wifiRevision = 0;

  bool isScheduled(int cid) => _pool.contains(cid);

  final flagNotifier = SetNotifier();
  final waitDownloadQueue = RxList<BiliDownloadEntryInfo>();
  final downloadList = <BiliDownloadEntryInfo>[];

  late Future<void> waitForInitialization;

  var cachePlayInfo = Pref.cachePlayInfo;
  void toggleCachePlayInfo() {
    cachePlayInfo = !cachePlayInfo;
    GStorage.setting.put(SettingBoxKey.cachePlayInfo, cachePlayInfo);
  }

  @override
  void onInit() {
    super.onInit();
    initDownloadList();
    MxConfigBus.instance.revision(.downloads).addListener(_applyPreferences);
    _applyPreferences();
    if (PlatformUtils.isMobile) {
      _wifiSubscription = ConnectivityUtils.wifiChanges.listen(
        _onWifi,
        onError: Utils.reportError,
      );
      _readWifi();
    }
  }

  Future<void> _readWifi() async {
    final revision = _wifiRevision;
    try {
      final connected = await ConnectivityUtils.connectedToWifi;
      if (!isClosed && revision == _wifiRevision) _onWifi(connected);
    } on Exception catch (error, stack) {
      Utils.reportError(error, stack);
    }
  }

  void _onWifi(bool connected) {
    ++_wifiRevision;
    _hasWifi = connected;
    _applyPreferences();
  }

  void _applyPreferences() {
    final allowed =
        !PlatformUtils.isMobile || !Pref.downloadWifiOnly || _hasWifi;
    if (!allowed && _pool.allowed && _pool.scheduled.isNotEmpty) {
      SmartDialog.showToast('仅 Wi-Fi 下载已暂停，连接 Wi-Fi 后自动继续');
    }
    _pool
      ..allowed = allowed
      ..limit = Pref.downloadConcurrency;
    _rateLimiter.bytesPerSecond = Pref.downloadRateLimit * 1024 * 1024;
  }

  void _poolChanged() {
    for (final entry in waitDownloadQueue) {
      if (_pool.contains(entry.cid) && !_pool.allowed) {
        entry.status = .waitWifi;
      } else if (entry.status == DownloadStatus.waitWifi) {
        entry.status = _pool.contains(entry.cid) ? .wait : .pause;
      }
    }
    waitDownloadQueue.refresh();
    _updateNotification();
  }

  void _updateNotification() {
    final active = waitDownloadQueue.where(
      (entry) =>
          _pool.allowed &&
          _pool.isRunning(entry.cid) &&
          _pool.contains(entry.cid),
    );
    var downloaded = 0;
    var total = 0;
    for (final entry in active) {
      total += entry.totalBytes;
      downloaded += entry.downloadedBytes;
    }
    _notification.update(
      active.length,
      total == 0 ? null : (100 * downloaded ~/ total).clamp(0, 100),
    );
  }

  @override
  void onClose() {
    MxConfigBus.instance.revision(.downloads).removeListener(_applyPreferences);
    _wifiSubscription?.cancel();
    for (final cid in _pool.scheduled.toList()) {
      _pool.remove(cid);
    }
    _notification
      ..update(0, null)
      ..dispose();
    super.onClose();
  }

  void initDownloadList() {
    waitForInitialization = _entryChanges.synchronized(_readDownloadList);
  }

  Future<void> _readDownloadList() async {
    downloadList.clear();
    waitDownloadQueue.removeWhere((entry) => !_pool.contains(entry.cid));
    final downloadDir = Directory(await _getDownloadPath());
    await for (final dir in downloadDir.list()) {
      if (dir is Directory) {
        downloadList.addAll(await _readDownloadDirectory(dir));
      }
    }
    downloadList.sort((a, b) => b.timeUpdateStamp.compareTo(a.timeUpdateStamp));
  }

  @pragma('vm:notify-debugger-on-exception')
  Future<List<BiliDownloadEntryInfo>> _readDownloadDirectory(
    Directory pageDir,
  ) async {
    final result = <BiliDownloadEntryInfo>[];

    if (!pageDir.existsSync()) {
      return result;
    }

    await for (final entryDir in pageDir.list()) {
      if (entryDir is Directory) {
        final entryDirPath = entryDir.path;
        final entryFile = File(path.join(entryDirPath, _entryFile));
        if (entryFile.existsSync()) {
          try {
            final entryJson = await entryFile.readAsString();
            final entry =
                BiliDownloadEntryInfo.fromJson(
                    jsonDecode(entryJson),
                    entryDirPath,
                  )
                  ..pageDirPath = pageDir.path
                  ..entryDirPath = entryDirPath;
            if (entry.isCompleted) {
              result.add(entry);
            } else if (!waitDownloadQueue.any(
              (item) => item.cid == entry.cid,
            )) {
              waitDownloadQueue.add(entry..status = DownloadStatus.wait);
            }
          } catch (_) {
            if (kDebugMode) rethrow;
          }
        }
      }
    }

    return result;
  }

  Future<bool> downloadVideo({
    required Part page,
    VideoDetailData? videoDetail,
    ugc.EpisodeItem? videoArc,
    required VideoQuality videoQuality,
    AudioQuality? audioQuality,
    SeasonInfo? seasonInfo,
    bool background = false,
  }) {
    final cid = page.cid!;
    if (downloadList.indexWhere((e) => e.cid == cid) != -1) {
      return Future.value(true);
    }
    if (waitDownloadQueue.indexWhere((e) => e.cid == cid) != -1) {
      return Future.value(true);
    }
    final pageData = PageInfo(
      cid: cid,
      page: page.page!,
      from: page.from,
      part: page.part,
      vid: page.vid,
      hasAlias: false,
      tid: 0,
      width: 0,
      height: 0,
      rotate: 0,
      downloadTitle: '视频已缓存完成',
      downloadSubtitle: videoDetail?.title ?? videoArc!.title,
    );
    final currentTime = DateTime.now().millisecondsSinceEpoch;
    final entry = BiliDownloadEntryInfo(
      mediaType: 2,
      hasDashAudio: false,
      isCompleted: false,
      totalBytes: 0,
      downloadedBytes: 0,
      title: videoDetail?.title ?? videoArc!.title!,
      typeTag: videoQuality.code.toString(),
      cover: (videoDetail?.pic ?? videoArc!.cover!).http2https,
      preferedVideoQuality: videoQuality.code,
      preferedAudioQuality: audioQuality?.code,
      qualityPithyDescription: videoQuality.desc,
      guessedTotalBytes: 0,
      totalTimeMilli: (page.duration ?? 0) * 1000,
      danmakuCount:
          videoDetail?.stat?.danmaku ?? videoArc?.arc?.stat?.danmaku ?? 0,
      timeUpdateStamp: currentTime,
      timeCreateStamp: currentTime,
      canPlayInAdvance: true,
      interruptTransformTempFile: false,
      avid: videoDetail?.aid ?? videoArc!.aid!,
      spid: 0,
      seasonId: null,
      ep: null,
      source: null,
      bvid: videoDetail?.bvid ?? videoArc!.bvid!,
      ownerId: videoDetail?.owner?.mid ?? videoArc?.arc?.author?.mid,
      ownerName: videoDetail?.owner?.name ?? videoArc?.arc?.author?.name,
      pageData: pageData,
      seasonInfo: seasonInfo,
    );
    return _createDownload(entry, background: background);
  }

  Future<bool> downloadBangumi({
    required int index,
    required PgcInfoModel pgcItem,
    required pgc.EpisodeItem episode,
    required VideoQuality quality,
    AudioQuality? audioQuality,
    bool background = false,
  }) {
    final cid = episode.cid!;
    if (downloadList.indexWhere((e) => e.cid == cid) != -1) {
      return Future.value(true);
    }
    if (waitDownloadQueue.indexWhere((e) => e.cid == cid) != -1) {
      return Future.value(true);
    }
    final currentTime = DateTime.now().millisecondsSinceEpoch;
    final source = SourceInfo(
      avId: episode.aid!,
      cid: cid,
    );
    final ep = EpInfo(
      avId: source.avId,
      page: index,
      danmaku: source.cid,
      cover: episode.cover!,
      episodeId: episode.id!,
      index: episode.title!,
      indexTitle: episode.longTitle ?? '',
      showTitle: episode.showTitle,
      from: episode.from ?? 'bangumi',
      seasonType: pgcItem.type ?? (episode.from == 'pugv' ? -1 : 0),
      width: 0,
      height: 0,
      rotate: 0,
      link: episode.link ?? '',
      bvid: episode.bvid ?? IdUtils.av2bv(source.avId),
      sortIndex: index,
    );
    final entry = BiliDownloadEntryInfo(
      mediaType: 2,
      hasDashAudio: false,
      isCompleted: false,
      totalBytes: 0,
      downloadedBytes: 0,
      title: pgcItem.seasonTitle ?? pgcItem.title ?? '',
      typeTag: quality.code.toString(),
      cover: episode.cover!,
      preferedVideoQuality: quality.code,
      preferedAudioQuality: audioQuality?.code,
      qualityPithyDescription: quality.desc,
      guessedTotalBytes: 0,
      totalTimeMilli:
          (episode.duration ?? 0) *
          (episode.from == 'pugv' ? 1000 : 1), // pgc millisec,, pugv sec
      danmakuCount: pgcItem.stat?.danmaku ?? 0,
      timeUpdateStamp: currentTime,
      timeCreateStamp: currentTime,
      canPlayInAdvance: true,
      interruptTransformTempFile: false,
      spid: 0,
      seasonId: pgcItem.seasonId!.toString(),
      bvid: episode.bvid ?? IdUtils.av2bv(source.avId),
      avid: source.avId,
      ep: ep,
      source: source,
      ownerId: pgcItem.upInfo?.mid,
      ownerName: pgcItem.upInfo?.uname,
      pageData: null,
    );
    return _createDownload(entry, background: background);
  }

  Future<bool> _createDownload(
    BiliDownloadEntryInfo entry, {
    required bool background,
  }) => _entryChanges.synchronized(() async {
    if (waitDownloadQueue.any((item) => item.cid == entry.cid) ||
        downloadList.any((item) => item.cid == entry.cid)) {
      return true;
    }
    try {
      final entryDir = await _getDownloadEntryDir(entry);
      entry
        ..pageDirPath = entryDir.parent.path
        ..entryDirPath = entryDir.path
        ..status = DownloadStatus.wait;
      await _updateBiliDownloadEntryJson(entry);
      waitDownloadQueue.add(entry);
      queueDownload(entry, requestPermission: !background);
      return true;
    } on Exception catch (error, stack) {
      Utils.reportError(error, stack);
      if (!background) SmartDialog.showToast('无法创建缓存任务，请检查存储空间');
      return false;
    }
  });

  Future<Directory> _getDownloadEntryDir(BiliDownloadEntryInfo entry) async {
    late final String dirName;
    late final String pageDirName;
    if (entry.ep case final ep?) {
      dirName = 's_${entry.seasonId}';
      pageDirName = ep.episodeId.toString();
    } else if (entry.pageData case final page?) {
      dirName = entry.avid.toString();
      pageDirName = 'c_${page.cid}';
    }
    final pageDir = Directory(
      path.join(await _getDownloadPath(), dirName, pageDirName),
    );
    if (!pageDir.existsSync()) {
      await pageDir.create(recursive: true);
    }
    return pageDir;
  }

  static Future<String> _getDownloadPath() async {
    final dir = Directory(
      Platform.isAndroid ? await PathUtils.androidDownloadPath : downloadPath,
    );
    if (!dir.existsSync()) {
      await dir.create(recursive: true);
    }
    return dir.path;
  }

  void queueDownload(
    BiliDownloadEntryInfo entry, {
    bool requestPermission = true,
  }) {
    if (entry.isCompleted || _pool.contains(entry.cid)) return;
    entry.status = _pool.allowed ? .wait : .waitWifi;
    if (requestPermission) _notification.requestPermission();
    _pool.enqueue(entry.cid, (token) => _startDownload(entry, token));
    if (!_pool.allowed) SmartDialog.showToast('连接 Wi-Fi 后开始缓存');
  }

  Future<bool> downloadDanmaku({
    required BiliDownloadEntryInfo entry,
    bool isUpdate = false,
    CancelToken? token,
  }) async {
    final cid = entry.pageData?.cid ?? entry.source?.cid;
    if (cid == null) return false;
    final danmakuFile = File(
      path.join(entry.entryDirPath, PathUtils.danmakuName),
    );
    if (isUpdate || !danmakuFile.existsSync()) {
      try {
        if (token?.isCancelled == true) return false;
        final seg = math.max(
          1,
          (entry.totalTimeMilli / DmUtils.segLength).ceil(),
        );

        final danmaku = (await DmGrpc.dmSegMobile(
          cid: cid,
          segmentIndex: 1,
          cancelToken: token,
        )).data;
        for (var start = 2; start <= seg; start += _maxDanmakuConcurrency) {
          if (token?.isCancelled == true) return false;
          final end = start + _maxDanmakuConcurrency - 1;
          final responses = await Future.wait([
            for (var index = start; index <= seg && index <= end; index++)
              DmGrpc.dmSegMobile(
                cid: cid,
                segmentIndex: index,
                cancelToken: token,
              ),
          ]);
          for (final response in responses) {
            danmaku.elems.addAll(response.data.elems);
          }
          responses.clear();
        }
        if (token?.isCancelled == true) return false;
        await danmakuFile.writeAsBytes(danmaku.writeToBuffer());

        return true;
      } catch (error, stack) {
        if (token?.isCancelled != true) Utils.reportError(error, stack);
        return false;
      }
    }
    return true;
  }

  Future<bool> _downloadCover({
    required BiliDownloadEntryInfo entry,
    required CancelToken token,
  }) async {
    try {
      final filePath = path.join(entry.entryDirPath, PathUtils.coverName);
      if (File(filePath).existsSync()) {
        return true;
      }
      final file = (await CacheManager.manager.getFileFromCache(
        entry.cover,
      ))?.file;
      if (token.isCancelled) return false;
      if (file != null) {
        await file.copy(filePath);
      } else {
        await Request.dio.download(entry.cover, filePath, cancelToken: token);
      }
      return true;
    } catch (error, stack) {
      if (!token.isCancelled) Utils.reportError(error, stack);
      return false;
    }
  }

  Future<bool> updateSegments(BiliDownloadEntryInfo entry) {
    if (entry.pageData != null) {
      return updateUgcSegments(entry);
    } else {
      return updatePgcSegmentsAndVolume(entry);
    }
  }

  Future<bool> updateUgcSegments(
    BiliDownloadEntryInfo entry, {
    CancelToken? token,
  }) async {
    final res = await SponsorBlock.getSkipSegments(
      bvid: entry.bvid,
      cid: entry.pageData!.cid,
      cancelToken: token,
    );
    if (token?.isCancelled == true) return false;
    if (res case Success(:final response)) {
      if (response.isNotEmpty) {
        entry.segments = response;
        await _updateBiliDownloadEntryJson(entry);
      }
      return true;
    }
    return false;
  }

  Future<bool> updatePgcSegmentsAndVolume(BiliDownloadEntryInfo entry) async {
    final ep = entry.ep;
    if (ep == null) return false;
    final res = await VideoHttp.videoUrl(
      avid: entry.avid,
      bvid: entry.bvid,
      cid: entry.cid,
      seasonId: entry.seasonId,
      epid: ep.episodeId,
      qn: entry.preferedVideoQuality,
      tryLook: false,
      videoType: switch (ep.from) {
        'pugv' => .pugv,
        _ => .pgc,
      },
      voiceBalance: true,
    );
    if (res case Success(:final response)) {
      bool needsUpdate = false;

      final clipInfoList = response.clipInfoList;
      if (clipInfoList != null && clipInfoList.isNotEmpty) {
        entry.segments = clipInfoList;
        needsUpdate = true;
      }

      final volume = response.volume;
      if (volume != null) {
        entry.volume = volume;
        needsUpdate = true;
      }

      if (needsUpdate) {
        await _updateBiliDownloadEntryJson(entry);
      }
      return true;
    }
    return false;
  }

  Future<bool> updatePlayInfo(
    BiliDownloadEntryInfo entry, {
    CancelToken? token,
  }) async {
    try {
      final pageData = entry.pageData;
      if (pageData == null) return true;
      final res = await VideoHttp.playInfo(
        bvid: entry.bvid,
        cid: pageData.cid,
        cancelToken: token,
      );
      if (token?.isCancelled == true) return false;
      if (res case Success(:final response)) {
        bool needsUpdate = false;

        final viewPoints = response.viewPoints;
        if (viewPoints != null && viewPoints.isNotEmpty) {
          entry.viewPoints = viewPoints;
          needsUpdate = true;
        }

        final subtitles =
            response.subtitle?.subtitles ??
            (!Accounts.main.isLogin
                ? DmGrpc.dmViewToSubtitle(
                    (await DmGrpc.dmView(
                      entry.avid,
                      pageData.cid,
                      cancelToken: token,
                    )).dataOrNull,
                  )
                : null);
        if (token?.isCancelled == true) return false;

        if (subtitles != null && subtitles.isNotEmpty) {
          entry.subtitles = subtitles
              .map((e) => e.toLocal(entry.entryDirPath))
              .toList();
          needsUpdate = true;
          await Future.wait(
            subtitles.map((sub) => _downloadSubtitle(entry, sub, token)),
          );
        }

        if (needsUpdate) {
          await _updateBiliDownloadEntryJson(entry);
        }

        return true;
      }
      return false;
    } catch (e, s) {
      if (kDebugMode) debugPrint('$e\n\n$s');
      return false;
    }
  }

  Future<void> _downloadSubtitle(
    BiliDownloadEntryInfo entry,
    Subtitle sub,
    CancelToken? token,
  ) async {
    try {
      final bytes = await SubtitleUtils.getSubtitle(
        sub.subtitleUrl!,
        cancelToken: token,
      );
      if (bytes == null || token?.isCancelled == true) return;
      final file = File(sub.toPath(entry.entryDirPath));
      if (!file.existsSync()) await file.create(recursive: true);
      await file.writeAsBytes(bytes);
    } catch (e, s) {
      if (kDebugMode) debugPrint('$e\n\n$s');
    }
  }

  Future<bool> updateVolume(BiliDownloadEntryInfo entry) {
    if (entry.pageData != null) {
      return updateUgcVolume(entry);
    } else {
      return updatePgcSegmentsAndVolume(entry);
    }
  }

  Future<bool> updateUgcVolume(BiliDownloadEntryInfo entry) async {
    assert(entry.ep == null);
    final res = await VideoHttp.videoUrl(
      avid: entry.avid,
      bvid: entry.bvid,
      cid: entry.cid,
      qn: entry.preferedVideoQuality,
      tryLook: false,
      videoType: .ugc,
      voiceBalance: true,
    );
    if (res case Success(:final response)) {
      final volume = response.volume;
      if (volume != null) {
        entry.volume = volume;
        await _updateBiliDownloadEntryJson(entry);
      }
      return true;
    }
    return false;
  }

  Future<bool> updateSeasonInfo(
    BiliDownloadEntryInfo entry, {
    bool refresh = false,
  }) {
    if (entry.pageData != null) {
      return updateUgcSeasonInfo(entry, refresh: refresh);
    } else {
      return Future.syncValue(true);
    }
  }

  void refreshIfUpdated(bool isSuccess) {
    if (isSuccess) flagNotifier.refresh();
  }

  Future<bool> updateUgcSeasonInfo(
    BiliDownloadEntryInfo entry, {
    bool refresh = false,
  }) async {
    assert(entry.ep == null);
    try {
      final bvid = entry.bvid;
      final res = await VideoHttp.videoIntro(bvid: bvid);
      if (res case Success(:final response)) {
        if (response.hasSeason) {
          int indexInSeason = 0;
          for (final section in response.ugcSeason!.sections!) {
            for (final episode in section.episodes!) {
              if (episode.bvid == bvid) {
                entry.seasonInfo = response.seasonInfo(indexInSeason);
                await _updateBiliDownloadEntryJson(entry);
                if (refresh) flagNotifier.refresh();
                return true;
              }
              indexInSeason++;
            }
          }
        }
        return true;
      }
    } catch (_) {
      if (kDebugMode) rethrow;
    }
    return false;
  }

  Future<void> _startDownload(
    BiliDownloadEntryInfo entry,
    CancelToken token,
  ) async {
    if (entry.isCompleted) return;
    var failure = DownloadStatus.failDanmaku;
    try {
      _setStatus(entry, .getDanmaku);
      if (!await downloadDanmaku(entry: entry, token: token)) {
        if (!token.isCancelled) _setStatus(entry, .failDanmaku);
        return;
      }
      if (token.isCancelled) return;

      _setStatus(entry, .getPlayUrl);
      failure = .failPlayUrl;
      final media = await DownloadHttp.getVideoUrl(
        entry: entry,
        ep: entry.ep,
        source: entry.source,
        pageData: entry.pageData,
        cancelToken: token,
      );
      if (token.isCancelled) return;

      final videoDir = Directory(path.join(entry.entryDirPath, entry.typeTag));
      await videoDir.create(recursive: true);
      await Future.wait([
        File(path.join(videoDir.path, _indexFile))
            .writeAsString(jsonEncode(media.toJson())),
        _downloadCover(entry: entry, token: token),
        if (cachePlayInfo) updatePlayInfo(entry, token: token),
        if (entry.pageData != null && Pref.enableSponsorBlock)
          updateUgcSegments(entry, token: token),
      ]);
      if (token.isCancelled) return;
      final (tracks, width, height) = switch (media) {
        Type1(
          :final segmentList,
          :final quality,
          :final format,
          :final videoCodecId,
        ) =>
          (
            [
              (
                segmentList.first.url,
                segmentList.first.backupUrls,
                PathUtils.videoNameType1,
                'mp4:$quality:$format:$videoCodecId:${segmentList.first.order}:${segmentList.first.bytes}',
              ),
            ],
            null,
            null,
          ),
        Type2(:final video, :final audio) => (
          [
            (
              video.first.baseUrl,
              video.first.backupUrl ?? const <String>[],
              PathUtils.videoNameType2,
              'video:${video.first.id}:${video.first.codecid}:${video.first.bandwidth}',
            ),
            if (audio != null && audio.isNotEmpty)
              (
                audio.first.baseUrl,
                audio.first.backupUrl ?? const <String>[],
                PathUtils.audioNameType2,
                'audio:${audio.first.id}:${audio.first.codecid}:${audio.first.bandwidth}',
              ),
          ],
          video.first.width,
          video.first.height,
        ),
        None() => throw const FormatException('缺少可下载媒体'),
      };
      if (width != null && height != null) {
        entry.pageData
          ?..width = width
          ..height = height;
        entry.ep
          ?..width = width
          ..height = height;
      }
      await _updateBiliDownloadEntryJson(entry);
      if (token.isCancelled) return;

      final received = List<int>.filled(tracks.length, 0);
      final sizes = List<int>.filled(tracks.length, 0);
      final transferToken = CancelToken();
      final cancellation = token.whenCancel.asStream().listen(
        transferToken.cancel,
      );
      _setStatus(entry, .downloading);
      failure = .failDownload;
      Future<void> transferTrack(int index) async {
        final (url, backup, name, trackId) = tracks[index];
        try {
          await DownloadManager.transfer(
            url: url,
            backupUrls: backup,
            path: path.join(videoDir.path, name),
            trackId: '${entry.cid}:$trackId',
            token: transferToken,
            limiter: _rateLimiter,
            onReceiveProgress: (bytes, total) {
              if (token.isCancelled || transferToken.isCancelled) return;
              received[index] = bytes;
              sizes[index] = total;
              entry
                ..downloadedBytes = received.reduce((a, b) => a + b)
                ..totalBytes = sizes.reduce((a, b) => a + b);
              waitDownloadQueue.refresh();
              _updateNotification();
            },
          );
          if (index == 0 &&
              tracks.length > 1 &&
              (sizes[1] == 0 || received[1] < sizes[1]) &&
              !transferToken.isCancelled) {
            _setStatus(entry, .audioDownloading);
          }
        } catch (_) {
          if (!transferToken.isCancelled) {
            failure = index == 0 ? .failDownload : .failDownloadAudio;
            transferToken.cancel('Another track failed');
          }
          rethrow;
        }
      }

      try {
        await Future.wait([
          transferTrack(0),
          if (tracks.length > 1) transferTrack(1),
        ]);
      } finally {
        await cancellation.cancel();
      }
      if (token.isCancelled) return;
      entry.isCompleted = true;
      try {
        await _updateBiliDownloadEntryJson(entry);
      } catch (_) {
        entry.isCompleted = false;
        rethrow;
      }
      entry.status = .completed;
      waitDownloadQueue.remove(entry);
      downloadList.insert(0, entry);
      flagNotifier.refresh();
    } catch (error, stack) {
      if (!token.isCancelled) {
        _setStatus(entry, failure);
        Utils.reportError(error, stack);
      }
    } finally {
      if (token.isCancelled && !entry.isCompleted) {
        _setStatus(
          entry,
          _pool.contains(entry.cid)
              ? (_pool.allowed ? .wait : .waitWifi)
              : .pause,
        );
        await _updateBiliDownloadEntryJson(entry);
      }
    }
  }

  Future<void> _updateBiliDownloadEntryJson(BiliDownloadEntryInfo entry) =>
      _metadataWrites.synchronized(() async {
        final target = path.join(entry.entryDirPath, _entryFile);
        final staging = File('$target.tmp');
        try {
          await staging.writeAsString(jsonEncode(entry.toJson()));
          await staging.rename(target);
        } finally {
          if (staging.existsSync()) await staging.delete();
        }
      });

  void _setStatus(BiliDownloadEntryInfo entry, DownloadStatus status) {
    entry.status = status;
    waitDownloadQueue.refresh();
  }

  Future<void> deleteDownload({
    required BiliDownloadEntryInfo entry,
    bool removeList = false,
    bool refresh = true,
  }) => _entryChanges.synchronized(() async {
    await _pool.remove(entry.cid);
    waitDownloadQueue.remove(entry);
    if (removeList) downloadList.remove(entry);
    await Directory(entry.entryDirPath).tryDel(recursive: true);
    if (refresh) flagNotifier.refresh();
  });

  Future<void> deletePage({
    required String pageDirPath,
    bool refresh = true,
  }) => _entryChanges.synchronized(() async {
    final entries = waitDownloadQueue
        .where((e) => e.pageDirPath == pageDirPath)
        .toList();
    await Future.wait(entries.map((entry) => _pool.remove(entry.cid)));
    waitDownloadQueue.removeWhere(entries.contains);
    await Directory(pageDirPath).tryDel(recursive: true);
    downloadList.removeWhere((e) => e.pageDirPath == pageDirPath);
    if (refresh) flagNotifier.refresh();
  });

  Future<void> pauseDownload(BiliDownloadEntryInfo entry) async {
    await _pool.remove(entry.cid);
    if (!entry.isCompleted && !_pool.contains(entry.cid)) {
      _setStatus(entry, .pause);
    }
  }
}

typedef SetNotifier = Set<VoidCallback>;

extension SetNotifierExt on SetNotifier {
  void refresh() {
    for (final i in this) {
      i();
    }
  }
}
