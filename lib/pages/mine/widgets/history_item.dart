import 'package:PiliPlus/models_new/history/list.dart';
import 'package:PiliPlus/models_new/video/video_detail/dimension.dart';
import 'package:PiliPlus/mx/mine/collection_cover.dart';
import 'package:PiliPlus/pages/history/widgets/item.dart' show onPushHistory;
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:material_ui/material_ui.dart';

class MineHistoryItem extends StatefulWidget {
  const MineHistoryItem({
    super.key,
    required this.item,
    required this.isMineActive,
    required this.onPop,
  });

  final HistoryItemModel item;
  final bool Function() isMineActive;
  final VoidCallback onPop;

  @override
  State<MineHistoryItem> createState() => _MineHistoryItemState();
}

class _MineHistoryItemState extends State<MineHistoryItem> {
  late final _cover = CollectionCoverAnchor(
    Utils.makeHeroTag(widget.item.history.oid),
  );
  Dimension? _dimension;
  bool _opening = false;

  Future<void> _open() async {
    if (_opening) return;
    final item = widget.item;
    final animate =
        item.history.business == 'archive' &&
        _cover.motion(context, item.cover) != null &&
        PlPlayerController.instance?.videoController == null;
    _opening = true;
    try {
      await onPushHistory(
        item,
        resolveDimension: animate,
        knownDimension: _dimension,
        canOpen: () =>
            mounted &&
            identical(widget.item, item) &&
            widget.isMineActive() &&
            ModalRoute.of(context)!.isCurrent,
        onPop: () {
          if (mounted) widget.onPop();
        },
        openVideo: !animate
            ? null
            : (cid, dimension) {
                _dimension = dimension;
                return PageUtils.toVideoPage(
                  aid: item.history.oid,
                  bvid: item.history.bvid,
                  cid: cid,
                  cover: item.cover,
                  title: item.title,
                  progress: item.playbackProgress,
                  dimension: dimension,
                  coverTransition: _cover.videoMotion(
                    context,
                    item.cover,
                    dimension,
                  ),
                );
              },
      );
    } finally {
      _opening = false;
    }
  }

  @override
  void didUpdateWidget(MineHistoryItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item.history.cid != widget.item.history.cid) {
      _dimension = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final hasDuration = item.hasDuration;
    return GestureDetector(
      onTap: _open,
      behavior: .opaque,
      child: Column(
        crossAxisAlignment: .start,
        children: [
          Stack(
            clipBehavior: .none,
            children: [
              _cover.thumbnail(
                context,
                url: item.cover,
                width: 180,
                height: 110,
              ),
              if (hasDuration)
                ...item.progressIndicator(ColorScheme.of(context)),
              ?item.label,
            ],
          ),
          const SizedBox(height: 8),
          Text(
            ' ${item.title}',
            maxLines: 2,
            overflow: .ellipsis,
            style: const TextStyle(height: 1.42, letterSpacing: 0.3),
          ),
        ],
      ),
    );
  }
}
