import 'package:PiliPlus/models_new/fav/fav_folder/list.dart';
import 'package:PiliPlus/mx/mine/collection_cover.dart';
import 'package:PiliPlus/utils/bili_utils.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:material_ui/material_ui.dart';

class FavFolderItem extends StatefulWidget {
  const FavFolderItem({
    super.key,
    required this.item,
    required this.onPop,
  });

  final FavFolderInfo item;
  final VoidCallback onPop;

  @override
  State<FavFolderItem> createState() => _FavFolderItemState();
}

class _FavFolderItemState extends State<FavFolderItem> {
  late final _cover = CollectionCoverAnchor(Utils.makeHeroTag(widget.item.id));

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final theme = Theme.of(context);
    return GestureDetector(
      onTap: () => _cover.openFolder(context, item)?.whenComplete(widget.onPop),
      behavior: HitTestBehavior.opaque,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: const BorderRadius.all(Radius.circular(12)),
              boxShadow: [
                BoxShadow(
                  color: theme.colorScheme.onInverseSurface.withValues(
                    alpha: 0.4,
                  ),
                  offset: const Offset(6, -8),
                  blurRadius: 0.0,
                  spreadRadius: 0.0,
                ),
              ],
            ),
            child: _cover.thumbnail(
              context,
              url: item.cover,
              width: 180,
              height: 110,
              legacyHero: true,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            ' ${item.title}',
            maxLines: 1,
            overflow: .ellipsis,
            style: const TextStyle(height: 1.42, letterSpacing: 0.3),
          ),
          Text(
            ' 共${item.mediaCount}条视频 · ${BiliUtils.isPublicFavText(item.attr)}',
            style: theme.textTheme.labelSmall!.copyWith(
              color: theme.colorScheme.outline,
            ),
          ),
        ],
      ),
    );
  }
}
