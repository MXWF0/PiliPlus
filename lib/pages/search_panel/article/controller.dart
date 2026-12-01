import 'dart:math';

import 'package:PiliPlus/models/common/search/article_search_type.dart';
import 'package:PiliPlus/models/search/result.dart';
import 'package:PiliPlus/mx/design/weeko_style.dart';
import 'package:PiliPlus/pages/article/view.dart';
import 'package:PiliPlus/pages/search/widgets/search_text.dart';
import 'package:PiliPlus/pages/search_panel/controller.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class SearchArticleController
    extends SearchPanelController<SearchArticleData, SearchArticleItemModel> {
  SearchArticleController({
    required super.keyword,
    required super.searchType,
    required super.tag,
  });

  @override
  void onInit() {
    super.onInit();
    articleZoneType = ArticleZoneType.all.obs;
    jump2Article();
  }

  void jump2Article() {
    String? cvid = RegExp(
      r'^cv(id)?(\d+)$',
      caseSensitive: false,
    ).matchAsPrefix(keyword)?.group(2);
    if (cvid != null) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => ArticlePage.toArticlePage(id: cvid, type: .read),
      );
    }
  }

  Rx<ArticleOrderType> articleOrderType = ArticleOrderType.totalrank.obs;

  void onShowFilterDialog(BuildContext context) {
    showModalBottomSheet(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      elevation: 0,
      constraints: BoxConstraints(
        maxWidth: min(640, MediaQuery.shortestSideOf(context)),
      ),
      builder: (context) {
        final theme = Theme.of(context);
        return WeekoSheetSurface(
          expand: false,
          child: Column(
            mainAxisSize: .min,
            children: [
              const WeekoSheetHeader(title: '筛选'),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(
                    WeekoStyle.pageInset,
                    4,
                    WeekoStyle.pageInset,
                    20,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 16,
                    children: [
                      WeekoSection(
                        title: '排序',
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: ArticleOrderType.values.map(
                              (e) {
                                final isCurr = e == articleOrderType.value;
                                return SearchText(
                                  text: e.label,
                                  onTap: (_) {
                                    articleOrderType.value = e;
                                    order = e.order;
                                    onSortSearch(label: e.label);
                                  },
                                  bgColor: isCurr
                                      ? theme.colorScheme.secondaryContainer
                                      : null,
                                  textColor: isCurr
                                      ? theme.colorScheme.onSecondaryContainer
                                      : null,
                                );
                              },
                            ).toList(),
                          ),
                        ),
                      ),
                      WeekoSection(
                        title: '分区',
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: ArticleZoneType.values.map(
                              (e) {
                                final isCurr = e == articleZoneType!.value;
                                return SearchText(
                                  text: e.label,
                                  onTap: (_) {
                                    articleZoneType!.value = e;
                                    onSortSearch(label: e.label);
                                  },
                                  bgColor: isCurr
                                      ? theme.colorScheme.secondaryContainer
                                      : null,
                                  textColor: isCurr
                                      ? theme.colorScheme.onSecondaryContainer
                                      : null,
                                );
                              },
                            ).toList(),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
