import 'dart:async';
import 'dart:io';

import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/badge.dart';
import 'package:PiliPlus/common/widgets/dialog/dialog.dart';
import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/common/widgets/progress_bar/video_progress_indicator.dart';
import 'package:PiliPlus/common/widgets/select_mask.dart';
import 'package:PiliPlus/models/common/badge_type.dart';
import 'package:PiliPlus/models/common/sponsor_block/segment_type.dart';
import 'package:PiliPlus/models/common/video/source_type.dart';
import 'package:PiliPlus/models_new/download/bili_download_entry_info.dart';
import 'package:PiliPlus/mx/design/weeko_style.dart';
import 'package:PiliPlus/mx/media/offline_export_menu.dart';
import 'package:PiliPlus/pages/common/multi_select/base.dart';
import 'package:PiliPlus/pages/download/downloading/view.dart';
import 'package:PiliPlus/services/download/download_service.dart';
import 'package:PiliPlus/utils/duration_utils.dart';
import 'package:PiliPlus/utils/extension/num_ext.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as path;

class DetailItem extends StatelessWidget {
  const DetailItem({
    super.key,
    required this.entry,
    this.progress,
    required this.downloadService,
    this.onDelete,
    required this.showTitle,
    //
    required this.controller,
    this.checked,
    this.onSelect,
  });

  final BiliDownloadEntryInfo entry;
  final ChangeNotifier? progress;
  final DownloadService downloadService;
  final VoidCallback? onDelete;
  final bool showTitle;
  //
  final MultiSelectBase controller;
  final bool? checked;
  final ValueChanged<BiliDownloadEntryInfo>? onSelect;

  void showSegmentsDetail(BuildContext context) => showDialog(
    context: context,
    builder: (dialogContext) => WeekoDialog(
      title: const Text('空降片段'),
      contentPadding: const .fromLTRB(16, 12, 16, 12),
      content: SingleChildScrollView(
        child: WeekoCard(
          child: Column(
            mainAxisSize: .min,
            children: [
              for (final item in entry.segments!)
                ListTile(
                  dense: true,
                  minTileHeight: WeekoStyle.minActionHeight,
                  contentPadding: WeekoStyle.rowPadding,
                  title: Text(SegmentType.values.byName(item.category).title),
                  subtitle: Text(
                    '${DurationUtils.formatDuration(item.segment.first / 1000)} 至 ${DurationUtils.formatDuration(item.segment[1] / 1000)}',
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: WeekoActionRow(
        onCancel: () => Navigator.of(dialogContext).pop(),
        cancelLabel: '关闭',
      ),
    ),
  );

  Future<void> _onUpdate(Future<bool> Function() onUpdate) async {
    final res = await onUpdate();
    if (res) {
      SmartDialog.showToast('更新成功');
    } else {
      SmartDialog.showToast('更新失败');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final outline = theme.colorScheme.outline;
    final cid = entry.source?.cid ?? entry.pageData?.cid;
    final canDel = onDelete != null;
    final enableMultiSelect = controller.enableMultiSelect.value;
    void onLongPress() => canDel && !enableMultiSelect
        ? showWeekoActionSheet(
            context,
            title: entry.showTitle,
            groups: [
              if (entry.isCompleted)
                WeekoActionGroup(
                  title: '离线导出',
                  items: offlineExportActionItems(context, entry),
                ),
              WeekoActionGroup(
                title: '信息与更新',
                items: [
                  if (entry.segments != null)
                    WeekoActionItem(
                      leading: const Icon(Icons.bolt_outlined),
                      title: '空降片段',
                      onTap: () => showSegmentsDetail(context),
                    ),
                  WeekoActionItem(
                    leading: const Icon(Icons.subtitles_outlined),
                    title: '更新弹幕',
                    onTap: () => _onUpdate(
                      () => downloadService.downloadDanmaku(
                        entry: entry,
                        isUpdate: true,
                      ),
                    ),
                  ),
                  if (entry.isCompleted) ...[
                    if (entry.ep != null)
                      WeekoActionItem(
                        leading: const Icon(Icons.tune_rounded),
                        title: '更新空降、音量均衡',
                        onTap: () => _onUpdate(
                          () =>
                              downloadService.updatePgcSegmentsAndVolume(entry),
                        ),
                      )
                    else ...[
                      WeekoActionItem(
                        leading: const Icon(Icons.video_collection_outlined),
                        title: '更新合集信息',
                        onTap: () => _onUpdate(
                          () => downloadService.updateUgcSeasonInfo(
                            entry,
                            refresh: true,
                          ),
                        ),
                      ),
                      WeekoActionItem(
                        leading: const Icon(Icons.bolt_outlined),
                        title: '更新空降片段',
                        onTap: () => _onUpdate(
                          () => downloadService.updateUgcSegments(entry),
                        ),
                      ),
                      WeekoActionItem(
                        leading: const Icon(Icons.tune_rounded),
                        title: '更新音量均衡',
                        onTap: () => _onUpdate(
                          () => downloadService.updateUgcVolume(entry),
                        ),
                      ),
                    ],
                    WeekoActionItem(
                      leading: const Icon(Icons.sync_rounded),
                      title: '更新字幕、分段信息',
                      onTap: () => _onUpdate(
                        () => downloadService.updatePlayInfo(entry),
                      ),
                    ),
                  ],
                ],
              ),
              WeekoActionGroup(
                items: [
                  WeekoActionItem(
                    leading: const Icon(Icons.delete_outline),
                    title: '删除',
                    destructive: true,
                    onTap: () => showConfirmDialog(
                      context: context,
                      title: const Text('确定删除该视频？'),
                      confirmLabel: '删除',
                      destructive: true,
                      onConfirm: onDelete,
                    ),
                  ),
                ],
              ),
            ],
          )
        : null;

    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: () async {
          if (!canDel) {
            Get.to(const DownloadingPage());
            return;
          }
          if (enableMultiSelect) {
            (onSelect ?? controller.onSelect).call(entry);
            return;
          }
          if (entry.isCompleted) {
            await PageUtils.toVideoPage(
              aid: entry.avid,
              cid: cid!,
              cover: entry.cover,
              title: entry.showTitle,
              isVertical: entry.pageData?.isVertical ?? false,
              extraArguments: {
                'sourceType': SourceType.file,
                'entry': entry,
                'dirPath': entry.entryDirPath,
              },
            );
            if (context.mounted) {
              Timer(const Duration(milliseconds: 400), () {
                if (context.mounted) {
                  // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
                  progress?.notifyListeners();
                }
              });
            }
          } else {
            if (downloadService.isScheduled(entry.cid)) {
              downloadService.pauseDownload(entry);
            } else {
              downloadService.queueDownload(entry);
            }
          }
        },
        onLongPress: onLongPress,
        onSecondaryTap: PlatformUtils.isMobile ? null : onLongPress,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: Style.safeSpace,
            vertical: 5,
          ),
          child: Row(
            spacing: 10,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  AspectRatio(
                    aspectRatio: Style.aspectRatio,
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final cover = File(
                          path.join(entry.entryDirPath, PathUtils.coverName),
                        );
                        final maxWidth = constraints.maxWidth;
                        final maxHeight = constraints.maxHeight;
                        int? cacheWidth, cacheHeight;
                        if (entry.pageData?.cacheWidth ?? false) {
                          cacheWidth = maxWidth.cacheSize(context);
                        } else {
                          cacheHeight = maxHeight.cacheSize(context);
                        }
                        return cover.existsSync()
                            ? ClipRRect(
                                borderRadius: Style.mdRadius,
                                child: Image.file(
                                  cover,
                                  width: maxWidth,
                                  height: maxHeight,
                                  fit: BoxFit.cover,
                                  cacheWidth: cacheWidth,
                                  cacheHeight: cacheHeight,
                                  colorBlendMode: NetworkImgLayer.reduce
                                      ? BlendMode.modulate
                                      : null,
                                  color: NetworkImgLayer.reduce
                                      ? NetworkImgLayer.reduceLuxColor
                                      : null,
                                ),
                              )
                            : NetworkImgLayer(
                                src: entry.cover,
                                width: maxWidth,
                                height: maxHeight,
                                cacheWidth: entry.pageData?.cacheWidth,
                              );
                      },
                    ),
                  ),
                  entry.qaBadge,
                  if (progress != null)
                    ListenableBuilder(
                      listenable: progress!,
                      builder: (_, _) {
                        final progress = GStorage.watchProgress.get(
                          cid.toString(),
                        );
                        if (progress != null) {
                          return Positioned(
                            left: 0,
                            right: 0,
                            bottom: 0,
                            child: Column(
                              crossAxisAlignment: .end,
                              children: [
                                Padding(
                                  padding: const .only(right: 6, bottom: 3),
                                  child: PBadge(
                                    isStack: false,
                                    text: progress >= entry.totalTimeMilli - 400
                                        ? '已看完'
                                        : '${DurationUtils.formatDuration(
                                                progress ~/ 1000,
                                              )}/'
                                              '${DurationUtils.formatDuration(
                                                entry.totalTimeMilli ~/ 1000,
                                              )}',
                                    type: .gray,
                                  ),
                                ),
                                VideoProgressIndicator(
                                  color: theme.colorScheme.primary,
                                  backgroundColor:
                                      theme.colorScheme.secondaryContainer,
                                  progress: progress / entry.totalTimeMilli,
                                ),
                              ],
                            ),
                          );
                        }
                        return PBadge(
                          text: DurationUtils.formatDuration(
                            entry.totalTimeMilli ~/ 1000,
                          ),
                          right: 6.0,
                          bottom: 7.0,
                          type: PBadgeType.gray,
                        );
                      },
                    )
                  else if (entry.totalTimeMilli != 0)
                    PBadge(
                      text: DurationUtils.formatDuration(
                        entry.totalTimeMilli ~/ 1000,
                      ),
                      right: 6,
                      bottom: 7,
                      type: PBadgeType.gray,
                    ),
                  Positioned.fill(
                    child: selectMask(
                      theme.colorScheme,
                      checked ?? entry.checked,
                    ),
                  ),
                ],
              ),
              Expanded(
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Column(
                      spacing: 5,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          showTitle ? entry.title : entry.showTitle,
                          textAlign: TextAlign.start,
                          style: TextStyle(
                            fontSize: theme.textTheme.bodyMedium!.fontSize,
                            height: 1.42,
                            letterSpacing: 0.3,
                          ),
                          maxLines: showTitle
                              ? entry.ep != null
                                    ? 1
                                    : 2
                              : 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (showTitle) ...[
                          if (entry.pageData?.part case final part?)
                            if (part != entry.title)
                              Text(
                                part,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                          if (entry.ep?.showTitle case final showTitle?)
                            Text(
                              showTitle,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                        ],
                      ],
                    ),
                    if (entry.isCompleted) ...[
                      Positioned(
                        left: 0,
                        bottom: 0,
                        child: Text(
                          '${entry.totalBytes.formatSize}${entry.ownerName != null ? '  ${entry.ownerName}' : ''}',
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.6,
                            color: outline,
                          ),
                        ),
                      ),
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: entry.moreBtn(theme.colorScheme),
                      ),
                    ] else
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: entryProgress(theme),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget entryProgress(ThemeData theme) => progressWidget(
    statusMsg: entry.status.message,
    progressStr: entry.totalBytes == 0
        ? ''
        : '${entry.downloadedBytes.formatSize}/${entry.totalBytes.formatSize}',
    progress: entry.totalBytes == 0
        ? 0
        : entry.downloadedBytes / entry.totalBytes,
    color: entry.status.isDownloading
        ? theme.colorScheme.primary
        : theme.colorScheme.outline,
    highlightColor: theme.highlightColor,
  );

  Widget progressWidget({
    required String statusMsg,
    required String progressStr,
    required double progress,
    required Color color,
    required Color highlightColor,
  }) {
    return Column(
      spacing: 6,
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              statusMsg,
              style: TextStyle(
                fontSize: 12,
                height: 1,
                color: color,
              ),
            ),
            Text(
              progressStr,
              style: TextStyle(
                fontSize: 12,
                height: 1,
                color: color,
              ),
            ),
          ],
        ),
        LinearProgressIndicator(
          // ignore: deprecated_member_use
          year2023: true,
          minHeight: 2.5,
          borderRadius: Style.mdRadius,
          color: color,
          backgroundColor: highlightColor,
          value: progress,
        ),
      ],
    );
  }
}
