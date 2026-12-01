import 'package:PiliPlus/common/widgets/advanced_materials.dart';
import 'package:PiliPlus/models_new/download/bili_download_entry_info.dart';
import 'package:PiliPlus/mx/design/weeko_style.dart';
import 'package:PiliPlus/pages/video/introduction/local/controller.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/theme_utils.dart';
import 'package:material_ui/material_ui.dart';

List<int> offlineEpisodeIndices(
  List<BiliDownloadEntryInfo> entries,
  int index,
) {
  final current = entries[index];
  final ugcSeason = current.seasonInfo?.id;
  return [
    for (final (position, entry) in entries.indexed)
      if (entry.isCompleted &&
          (entry.pageDirPath == current.pageDirPath ||
              ugcSeason != null && entry.seasonInfo?.id == ugcSeason))
        position,
  ];
}

void showOfflineEpisodes(
  BuildContext context,
  LocalIntroController controller,
) {
  final current = controller.index.value;
  final entries = controller.list;
  final indices = offlineEpisodeIndices(entries, current);
  PageUtils.showVideoBottomSheet(
    context,
    child: Theme(
      data: AdvancedMaterials.playerTheme(
        ThemeUtils.darkTheme,
        enabled: AdvancedMaterials.isEnabled(context),
      ),
      child: WeekoSheetSurface(
        child: Column(
          children: [
            const WeekoSheetHeader(title: '离线选集'),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.all(WeekoStyle.pageInset),
                itemCount: indices.length,
                itemBuilder: (context, index) {
                  final position = indices[index];
                  final entry = entries[position];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: WeekoCard(
                      child: ListTile(
                        selected: position == current,
                        leading: Icon(
                          position == current
                              ? Icons.play_circle_outline
                              : Icons.ondemand_video_outlined,
                        ),
                        title: Text(
                          entry.showTitle,
                          maxLines: 2,
                          overflow: .ellipsis,
                        ),
                        onTap: () {
                          Navigator.of(context).pop();
                          if (position != current) {
                            controller.playIndex(position);
                          }
                        },
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
