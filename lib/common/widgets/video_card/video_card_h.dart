import 'dart:io' show Platform;

import 'package:PiliPlus/common/widgets/motion/cover_motion.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/mx/player/tap_playback_prefetch.dart';
import 'package:PiliPlus/utils/id_utils.dart';
import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/badge.dart';
import 'package:PiliPlus/common/widgets/image/image_save.dart';
import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/common/widgets/progress_bar/video_progress_indicator.dart';
import 'package:PiliPlus/common/widgets/stat/stat.dart';
import 'package:PiliPlus/common/widgets/video_popup_menu.dart';
import 'package:PiliPlus/http/search.dart';
import 'package:PiliPlus/models/horizontal_video_model.dart';
import 'package:PiliPlus/models_new/video/video_detail/dimension.dart';
import 'package:PiliPlus/utils/date_utils.dart';
import 'package:PiliPlus/utils/duration_utils.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

// 视频卡片 - 水平布局
class VideoCardH extends StatefulWidget {
  const VideoCardH({
    super.key,
    required this.videoItem,
    this.onTap,
    this.onViewLater,
    this.onRemove,
    this.coverMotion = true,
    this.isHomeFeed = false,
    this.extraArguments,
  });
  final HorizontalVideoModel videoItem;
  final VoidCallback? onTap;
  final ValueChanged<int>? onViewLater;
  final VoidCallback? onRemove;
  final bool coverMotion;
  final bool isHomeFeed;
  final Map<String, Object?>? extraArguments;

  @override
  State<VideoCardH> createState() => _VideoCardHState();
}

class _VideoCardHState extends State<VideoCardH> {
  HorizontalVideoModel get videoItem => widget.videoItem;
  VoidCallback? get onTap => widget.onTap;
  VoidCallback? get onRemove => widget.onRemove;
  Object _coverTag = Object();
  ImageProvider? _coverImage;
  bool _opening = false;
  bool get _candidate =>
      widget.coverMotion &&
      Pref.coverPageTransition &&
      onTap == null &&
      videoItem.isLive != true &&
      videoItem.isPugv != true &&
      videoItem.redirectUrl?.isNotEmpty != true;

  @override
  void didUpdateWidget(VideoCardH oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.videoItem != videoItem) {
      _coverTag = Object();
      _coverImage = null;
    }
  }

  Future<void> _open() async {
    if (!_candidate) {
      return pushVideoH(videoItem, extraArguments: widget.extraArguments);
    }
    if (_opening) return;
    _opening = true;
    final item = videoItem;
    try {
      await pushVideoH(
        item,
        extraArguments: widget.extraArguments,
        openVideo: (cid, dimension, prefetch) async {
          if (!mounted ||
              !identical(item, videoItem) ||
              !ModalRoute.of(context)!.isCurrent) {
            return;
          }
          final width = dimension?.width;
          final height = dimension?.height;
          final portraitAspectRatio = CoverTransitionData.portraitAspectRatio(
            width,
            height,
          );
          final motion =
              _candidate &&
                  (dimension?.isVertical != true ||
                      portraitAspectRatio != null) &&
                  _coverImage != null &&
                  !MediaQuery.disableAnimationsOf(context) &&
                  (PlPlayerController.instance?.videoController == null ||
                      Platform.isAndroid)
              ? CoverTransitionData(
                  tag: _coverTag,
                  image: _coverImage!,
                  radius: Style.mdRadius,
                  contentAspectRatio: portraitAspectRatio,
                )
              : null;
          await PageUtils.toVideoPage(
            bvid: item.bvid,
            aid: item.aid,
            prefetch: prefetch,
            cid: cid,
            cover: item.cover,
            title: item.title,
            dimension: dimension,
            coverTransition: motion,
            extraArguments: widget.extraArguments,
          );
        },
      );
    } finally {
      _opening = false;
    }
  }

  void onLongPress() => imageSaveDialog(
    bvid: videoItem.bvid,
    title: videoItem.title,
    cover: videoItem.cover,
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      type: .transparency,
      child: Stack(
        clipBehavior: .none,
        children: [
          InkWell(
            onLongPress: onLongPress,
            onSecondaryTap: PlatformUtils.isMobile ? null : onLongPress,
            onTap: onTap ?? _open,
            child: Padding(
              padding: const .symmetric(
                horizontal: Style.safeSpace,
                vertical: 5,
              ),
              child: Row(
                crossAxisAlignment: .start,
                children: [
                  AspectRatio(
                    aspectRatio: Style.aspectRatio,
                    child: LayoutBuilder(
                      builder: (context, boxConstraints) {
                        final double maxWidth = boxConstraints.maxWidth;
                        final double maxHeight = boxConstraints.maxHeight;

                        final progress = videoItem.progress;

                        return Stack(
                          clipBehavior: .none,
                          children: [
                            HeroMode(
                              enabled:
                                  _candidate &&
                                  !MediaQuery.disableAnimationsOf(context),
                              child: Hero(
                                tag: _coverTag,
                                curve: CoverTransitionData.motionCurve,
                                reverseCurve: CoverTransitionData.motionCurve,
                                flightShuttleBuilder:
                                    CoverTransitionData.flight,
                                child: NetworkImgLayer(
                                  src: videoItem.cover,
                                  width: maxWidth,
                                  height: maxHeight,
                                  onImageReady: _candidate
                                      ? (image) => _coverImage = image
                                      : null,
                                  getPlaceHolderImage: _candidate
                                      ? () => _coverImage
                                      : null,
                                ),
                              ),
                            ),
                            if (videoItem.badge case final badge?)
                              PBadge(
                                text: badge,
                                top: 6.0,
                                right: 6.0,
                                type: switch (badge) {
                                  '充电专属' => .error,
                                  _ => .primary,
                                },
                              ),
                            if (progress != null && progress != 0) ...[
                              PBadge(
                                text: progress == -1
                                    ? '已看完'
                                    : '${DurationUtils.formatDuration(progress)}/${DurationUtils.formatDuration(videoItem.duration)}',
                                right: 6,
                                bottom: 8,
                                type: .gray,
                              ),
                              Positioned(
                                left: 0,
                                bottom: 0,
                                right: 0,
                                child: VideoProgressIndicator(
                                  color: theme.colorScheme.primary,
                                  backgroundColor:
                                      theme.colorScheme.secondaryContainer,
                                  progress: progress == -1
                                      ? 1
                                      : progress / videoItem.duration,
                                ),
                              ),
                            ] else if (videoItem.duration > 0)
                              PBadge(
                                text: DurationUtils.formatDuration(
                                  videoItem.duration,
                                ),
                                right: 6.0,
                                bottom: 6.0,
                                type: .gray,
                              ),
                          ],
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  content(theme),
                ],
              ),
            ),
          ),
          Positioned(
            bottom: 0,
            right: 12,
            width: 29,
            height: 29,
            child: VideoPopupMenu(
              iconSize: 17,
              videoItem: videoItem,
              onRemove: onRemove,
              isHomeFeed: widget.isHomeFeed,
            ),
          ),
        ],
      ),
    );
  }

  Widget content(ThemeData theme) {
    String pubdate = DateFormatUtils.dateFormat(videoItem.pubdate!);
    if (pubdate != '') pubdate += '  ';
    final mid = videoItem.owner.mid;
    final author = Text(
      "$pubdate${videoItem.owner.name}",
      maxLines: 1,
      style: TextStyle(
        fontSize: 12,
        height: 1,
        color: theme.colorScheme.outline,
        overflow: .ellipsis,
      ),
    );
    return Expanded(
      child: Column(
        crossAxisAlignment: .start,
        children: [
          if (videoItem.titleList?.isNotEmpty == true)
            Expanded(
              child: Text.rich(
                overflow: .ellipsis,
                maxLines: 2,
                TextSpan(
                  children: videoItem.titleList!
                      .map(
                        (e) => TextSpan(
                          text: e.text,
                          style: TextStyle(
                            fontSize: theme.textTheme.bodyMedium!.fontSize,
                            height: 1.42,
                            letterSpacing: 0.3,
                            color: e.isEm
                                ? theme.colorScheme.primary
                                : theme.colorScheme.onSurface,
                          ),
                        ),
                      )
                      .toList(),
                ),
              ),
            )
          else
            Expanded(
              child: Text(
                videoItem.title,
                textAlign: .start,
                style: TextStyle(
                  fontSize: theme.textTheme.bodyMedium!.fontSize,
                  height: 1.42,
                  letterSpacing: 0.3,
                ),
                maxLines: 2,
                overflow: .ellipsis,
              ),
            ),
          if (widget.isHomeFeed && mid != null && mid > 0)
            InkWell(
              onTap: () => Get.toNamed('/member?mid=$mid'),
              child: author,
            )
          else
            author,
          if (videoItem.isLive != true) ...[
            const SizedBox(height: 3),
            Row(
              spacing: 8,
              children: [
                StatWidget(
                  type: .play,
                  value: videoItem.stat.view,
                ),
                StatWidget(
                  type: .danmaku,
                  value: videoItem.stat.danmu,
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

Future<void> pushVideoH(
  HorizontalVideoModel videoItem, {
  Map<String, Object?>? extraArguments,
  Future<void> Function(
    int cid,
    Dimension? dimension,
    TapPlaybackPrefetch? prefetch,
  )?
  openVideo,
}) async {
  if (videoItem.isPugv ?? false) {
    PageUtils.viewPugv(seasonId: videoItem.seasonId);
    return;
  }

  if (videoItem.isLive ?? false) {
    if (videoItem.roomId case final roomId?) {
      PageUtils.toLiveRoom(roomId);
    }
    return;
  }

  if (videoItem.redirectUrl?.isNotEmpty == true &&
      PageUtils.viewPgcFromUri(videoItem.redirectUrl!)) {
    return;
  }

  int? cid = videoItem.cid;
  Dimension? dimension = videoItem.dimension;
  TapPlaybackPrefetch? prefetch;
  if (cid == null) {
    prefetch = TapPlaybackPrefetch.beforeCid(
      videoItem.bvid ?? IdUtils.av2bv(videoItem.aid!),
    );
    if (await SearchHttp.ab2cWithDimension(
          aid: videoItem.aid,
          bvid: videoItem.bvid,
        )
        case final res?) {
      cid = res.cid;
      dimension = res.dimension;
    }
  }
  if (cid != null) {
    if (openVideo != null) return openVideo(cid, dimension, prefetch);
    await PageUtils.toVideoPage(
      bvid: videoItem.bvid,
      aid: videoItem.aid,
      prefetch: prefetch,
      cid: cid,
      cover: videoItem.cover,
      title: videoItem.title,
      dimension: dimension,
      extraArguments: extraArguments,
    );
  }
}
