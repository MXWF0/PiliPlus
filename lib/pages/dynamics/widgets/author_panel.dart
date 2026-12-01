import 'package:PiliPlus/common/assets.dart';
import 'package:PiliPlus/common/widgets/custom_icon.dart';
import 'package:PiliPlus/common/widgets/dialog/dialog.dart';
import 'package:PiliPlus/common/widgets/dialog/report.dart';
import 'package:PiliPlus/common/widgets/pendant_avatar.dart';
import 'package:PiliPlus/common/widgets/translucent_row.dart';
import 'package:PiliPlus/http/constants.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/reply.dart';
import 'package:PiliPlus/http/user.dart';
import 'package:PiliPlus/http/video.dart';
import 'package:PiliPlus/models/dynamics/result.dart';
import 'package:PiliPlus/mx/design/weeko_style.dart';
import 'package:PiliPlus/pages/dynamics/controller.dart';
import 'package:PiliPlus/pages/save_panel/view.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/bili_utils.dart';
import 'package:PiliPlus/utils/color_utils.dart';
import 'package:PiliPlus/utils/date_utils.dart';
import 'package:PiliPlus/utils/extension/num_ext.dart';
import 'package:PiliPlus/utils/extension/theme_ext.dart';
import 'package:PiliPlus/utils/feed_back.dart';
import 'package:PiliPlus/utils/image_utils.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/request_utils.dart';
import 'package:PiliPlus/utils/share_utils.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class AuthorPanel extends StatelessWidget {
  final DynamicItemModel item;
  final bool isSave;
  final bool isDetail;
  final ValueChanged<Object>? onRemove;
  final void Function(bool isTop, Object dynId)? onSetTop;
  final VoidCallback? onBlock;
  final Future<LoadingState> Function(bool isPrivate, Object dynId)?
  onSetPubSetting;
  final VoidCallback? onEdit;
  final ValueChanged<int>? onSetReplySubject;

  const AuthorPanel({
    super.key,
    required this.item,
    this.isDetail = false,
    this.onRemove,
    this.isSave = false,
    this.onSetTop,
    this.onBlock,
    this.onSetPubSetting,
    this.onEdit,
    this.onSetReplySubject,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final moduleAuthor = item.modules.moduleAuthor!;
    final pubTime = moduleAuthor.pubTs != null
        ? isSave
              ? DateFormatUtils.format(
                  moduleAuthor.pubTs,
                  format: DateFormatUtils.longFormatDs,
                )
              : DateFormatUtils.dateFormat(moduleAuthor.pubTs)
        : moduleAuthor.pubTime;
    Widget? pubTs;
    if (pubTime != null) {
      pubTs = Text(
        '$pubTime${moduleAuthor.pubAction != null ? ' ${moduleAuthor.pubAction}' : ''}',
        style: TextStyle(
          color: theme.colorScheme.outline,
          fontSize: theme.textTheme.labelSmall!.fontSize,
        ),
      );
      if (moduleAuthor.badgeText case final badgeText?) {
        pubTs = Row(
          mainAxisSize: .min,
          spacing: 5,
          children: [
            pubTs,
            Text(
              badgeText,
              style: TextStyle(
                color: theme.colorScheme.secondary,
                fontSize: theme.textTheme.labelSmall!.fontSize,
              ),
            ),
          ],
        );
      }
    }
    final children = [
      PendantAvatar(
        size: 40,
        moduleAuthor.face,
        pendantImage: moduleAuthor.pendant?.image,
      ),
      Flexible(
        child: Column(
          crossAxisAlignment: .start,
          children: [
            Text(
              moduleAuthor.name!,
              maxLines: 1,
              overflow: .ellipsis,
              style: TextStyle(
                color:
                    moduleAuthor.vip != null &&
                        moduleAuthor.vip!.status > 0 &&
                        moduleAuthor.vip!.type == 2
                    ? theme.colorScheme.vipColor
                    : theme.colorScheme.onSurface,
                fontSize: theme.textTheme.titleSmall!.fontSize,
              ),
            ),
            ?pubTs,
          ],
        ),
      ),
    ];
    Widget header;
    if (moduleAuthor.type == 'AUTHOR_TYPE_NORMAL') {
      header = GestureDetector(
        onTap: () => {
          feedBack(),
          Get.toNamed('/member?mid=${moduleAuthor.mid}'),
        },
        child: TranslucentRow(
          spacing: 10,
          extraWidth: 50,
          children: children,
        ),
      );
    } else {
      header = Row(spacing: 10, children: children);
    }
    Widget? moreBtn = isSave
        ? null
        : SizedBox(
            width: 32,
            height: 32,
            child: IconButton(
              tooltip: '更多',
              style: const ButtonStyle(
                padding: WidgetStatePropertyAll(EdgeInsets.zero),
              ),
              onPressed: () => morePanel(context),
              icon: const Icon(Icons.more_vert_outlined, size: 18),
            ),
          );
    final moduleTagText = !isDetail ? item.modules.moduleTag?.text : null;
    if (moduleTagText != null) {
      header = Row(
        children: [
          Expanded(child: header),
          Container(
            padding: const .symmetric(horizontal: 4, vertical: 2),
            decoration: BoxDecoration(
              borderRadius: const .all(.circular(4)),
              border: .all(width: 1.25, color: theme.colorScheme.primary),
            ),
            child: Text(
              moduleTagText,
              style: TextStyle(
                height: 1,
                fontSize: 12,
                color: theme.colorScheme.primary,
              ),
              strutStyle: const StrutStyle(height: 1, leading: 0, fontSize: 12),
            ),
          ),
          ?moreBtn,
        ],
      );
    } else if (moduleAuthor.decorate != null) {
      const height = 32.0;
      header = Stack(
        clipBehavior: .none,
        children: [
          Positioned(
            top: 0,
            right: 0,
            bottom: 0,
            child: Center(
              child: CachedNetworkImage(
                height: height,
                memCacheHeight: height.cacheSize(context),
                imageUrl: ImageUtils.safeThumbnailUrl(
                  moduleAuthor.decorate!.cardUrl,
                ),
                placeholder: (_, _) => const SizedBox.shrink(),
              ),
            ),
          ),
          if (moduleAuthor.decorate!.fan?.numStr?.isNotEmpty == true)
            Positioned(
              top: 0,
              bottom: 0,
              right: height,
              child: Center(
                child: Text(
                  moduleAuthor.decorate!.fan!.numStr!.toString(),
                  style: TextStyle(
                    height: 1,
                    fontSize: 11,
                    fontFamily: Assets.digitalNum,
                    color: ColourUtils.parseColor(
                      moduleAuthor.decorate!.fan!.color!,
                    ),
                  ),
                ),
              ),
            ),
          Padding(
            padding: const .only(right: 80),
            child: header,
          ),
        ],
      );
      if (moreBtn != null) {
        header = Row(
          children: [
            Expanded(child: header),
            moreBtn,
          ],
        );
      }
    } else if (moreBtn != null) {
      header = Row(
        children: [
          Expanded(child: header),
          moreBtn,
        ],
      );
    }
    return header;
  }

  void morePanel(BuildContext context) {
    String? bvid;
    try {
      String? getBvid(String? type, DynamicMajorModel? major) => switch (type) {
        'DYNAMIC_TYPE_AV' => major?.archive?.bvid,
        'DYNAMIC_TYPE_UGC_SEASON' => major?.ugcSeason?.bvid,
        _ => null,
      };
      bvid = getBvid(item.type, item.modules.moduleDynamic?.major);
      if (bvid == null && item.orig != null) {
        bvid = getBvid(
          item.orig!.type,
          item.orig!.modules.moduleDynamic?.major,
        );
      }
    } catch (_) {}
    final commentType = item.basic!.commentType;

    showWeekoActionSheet(
      context,
      groups: [
        WeekoActionGroup(
          items: [
            if (bvid != null)
              WeekoActionItem(
                leading: const Icon(Icons.watch_later_outlined),
                title: '稍后再看',
                onTap: () => UserHttp.toViewLater(bvid: bvid),
              ),
            WeekoActionItem(
              leading: const Icon(Icons.save_alt),
              title: '保存动态',
              onTap: () => SavePanel.toSavePanel(item: item),
            ),
            WeekoActionItem(
              leading: const Icon(Icons.share_outlined),
              title: '分享动态',
              onTap: () => ShareUtils.shareText(
                '${HttpString.opusBaseUrl}/${item.idStr}',
              ),
            ),
            if (BiliUtils.isDynOrArticle(commentType) &&
                item.modules.moduleDynamic?.major?.blocked == null)
              WeekoActionItem(
                leading: const Icon(Icons.forward_to_inbox),
                title: '分享至消息',
                onTap: () {
                  try {
                    final isDyn = commentType == 17;
                    final id = isDyn ? item.idStr : item.basic!.ridStr!;
                    final source = switch (commentType) {
                      11 => 2,
                      12 => 6,
                      17 => 11,
                      _ => throw UnsupportedError(commentType.toString()),
                    };
                    final moduleDynamic = item.modules.moduleDynamic!;
                    final moduleAuthor = item.modules.moduleAuthor!;
                    final title =
                        moduleDynamic.desc?.text ??
                        moduleDynamic.major!.opus!.summary!.text!;
                    final thumb = isDyn
                        ? moduleAuthor.face
                        : moduleDynamic.major?.opus?.pics?.firstOrNull?.url;
                    PageUtils.pmShare(
                      context,
                      content: {
                        "id": id,
                        "title": title,
                        "headline": "",
                        "source": source,
                        if (thumb?.isNotEmpty == true) "thumb": thumb,
                        "author": moduleAuthor.name,
                        "author_id": moduleAuthor.mid.toString(),
                      },
                    );
                  } catch (e) {
                    SmartDialog.showToast(e.toString());
                  }
                },
              ),
          ],
        ),
        if (kDebugMode || item.modules.moduleAuthor!.mid == Accounts.main.mid)
          WeekoActionGroup(
            title: '动态管理',
            items: [
              WeekoActionItem(
                leading: const Icon(CustomIcons.shield_published),
                title: '检查动态',
                onTap: () => RequestUtils.checkCreatedDyn(
                  id: item.idStr,
                  isManual: true,
                ),
              ),
              if (onSetTop != null)
                WeekoActionItem(
                  leading: const Icon(Icons.vertical_align_top),
                  title: '${item.modules.moduleAuthor!.isTop == true ? '取消' : ''}置顶',
                  onTap: () => onSetTop!(
                    item.modules.moduleAuthor!.isTop ?? false,
                    item.idStr,
                  ),
                ),
              if (onSetReplySubject != null)
                WeekoActionItem(
                  leading: const Icon(Icons.mark_unread_chat_alt_outlined),
                  title: '互动设置',
                  onTap: () async {
                    final res = await ReplyHttp.replyInteraction(
                      oid: item.basic!.commentIdStr!,
                      type: commentType!,
                    );
                    if (res case Success(:final response)) {
                      if (context.mounted) {
                        final selection = response.upReplySelection;
                        final enableSelection = selection.status == 1;
                        final reply = response.upReply;
                        final enableReply = reply.status == 1;
                        showWeekoActionSheet(
                          context,
                          title: '互动设置',
                          groups: [
                            WeekoActionGroup(
                              items: [
                                WeekoActionItem(
                                  enabled: selection.canModify,
                                  title: '${enableSelection ? '停止' : '开启'}评论精选',
                                  subtitle: enableSelection ? '当前已开启' : null,
                                  trailing: enableSelection
                                      ? const Icon(Icons.check_rounded, size: 18)
                                      : null,
                                  onTap: () => onSetReplySubject!(
                                    enableSelection ? 2 : 1,
                                  ),
                                ),
                                WeekoActionItem(
                                  enabled: reply.canModify,
                                  title: '${enableReply ? '关闭' : '恢复'}评论',
                                  subtitle: enableReply ? '当前已开启' : '当前已关闭',
                                  trailing: enableReply
                                      ? const Icon(Icons.check_rounded, size: 18)
                                      : null,
                                  onTap: () => onSetReplySubject!(
                                    enableReply ? 3 : 4,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        );
                      }
                    } else {
                      res.toast();
                    }
                  },
                ),
              if (onSetPubSetting != null)
                WeekoActionItem(
                  leading: const Icon(Icons.visibility),
                  title: '可见范围',
                  onTap: () {
                    final moduleAuthor = item.modules.moduleAuthor!;
                    final isPrivate = moduleAuthor.badgeText != null;
                    Future<void> onTap() async {
                      if ((await onSetPubSetting!(
                        isPrivate,
                        item.idStr,
                      )).isSuccess) {
                        if (context.mounted) {
                          (context as Element).markNeedsBuild();
                        }
                      }
                    }

                    showWeekoActionSheet(
                      context,
                      title: '可见范围',
                      groups: [
                        WeekoActionGroup(
                          items: [
                            WeekoActionItem(
                              enabled: isPrivate,
                              title: '所有用户可见',
                              trailing: !isPrivate
                                  ? const Icon(Icons.check_rounded, size: 18)
                                  : null,
                              onTap: onTap,
                            ),
                            WeekoActionItem(
                              enabled: !isPrivate,
                              title: '仅自己可见',
                              trailing: isPrivate
                                  ? const Icon(Icons.check_rounded, size: 18)
                                  : null,
                              onTap: onTap,
                            ),
                          ],
                        ),
                      ],
                    );
                  },
                ),
              if (onEdit != null)
                WeekoActionItem(
                  leading: const Icon(Icons.edit_note),
                  title: '编辑动态',
                  onTap: onEdit!,
                ),
            ],
          ),
        WeekoActionGroup(
          items: [
            WeekoActionItem(
              leading: const Icon(Icons.visibility_off_outlined),
              title: '临时屏蔽：${item.modules.moduleAuthor!.name}',
              onTap: () {
                final moduleAuthor = item.modules.moduleAuthor!;
                onBlock?.call();
                try {
                  Get.find<DynamicsController>().tempBannedList.add(
                    moduleAuthor.mid!,
                  );
                  SmartDialog.showToast(
                    '已临时屏蔽${moduleAuthor.name}(${moduleAuthor.mid!})，重启恢复',
                  );
                } catch (_) {}
              },
            ),
            if ((kDebugMode ||
                    item.modules.moduleAuthor!.mid == Accounts.main.mid) &&
                onRemove != null)
              WeekoActionItem(
                leading: const Icon(Icons.delete_outline),
                title: '删除',
                destructive: true,
                onTap: () => showConfirmDialog(
                  context: context,
                  title: const Text('删除动态'),
                  content: const Text('确定删除这条动态吗？'),
                  confirmLabel: '删除',
                  destructive: true,
                  onConfirm: () => onRemove!(item.idStr),
                ),
              ),
            if (!Accounts.main.isLogin)
              WeekoActionItem(
                leading: const Icon(Icons.error_outline_outlined),
                title: '屏蔽',
                destructive: true,
                onTap: () {
                  Pref.setBlackMid(item.modules.moduleAuthor!.mid!);
                  SmartDialog.showToast('屏蔽成功');
                },
              )
            else
              WeekoActionItem(
                leading: const Icon(Icons.error_outline_outlined),
                title: '举报',
                destructive: true,
                onTap: () {
                  final moduleAuthor = item.modules.moduleAuthor!;
                  autoWrapReportDialog(
                    context,
                    mid: () => moduleAuthor.mid!,
                    ReportOptions.dynamicReport,
                    (reasonType, reasonDesc, banUid) {
                      if (banUid) {
                        VideoHttp.relationMod(
                          mid: moduleAuthor.mid!,
                          act: 5,
                          reSrc: 11,
                        );
                      }
                      return UserHttp.dynamicReport(
                        mid: moduleAuthor.mid!,
                        dynId: item.idStr,
                        reasonType: reasonType,
                        reasonDesc: reasonDesc,
                      );
                    },
                  );
                },
              ),
          ],
        ),
      ],
    );
  }
}
