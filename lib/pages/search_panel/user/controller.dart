import 'dart:math';

import 'package:PiliPlus/models/common/search/user_search_type.dart';
import 'package:PiliPlus/models/search/result.dart';
import 'package:PiliPlus/mx/design/weeko_style.dart';
import 'package:PiliPlus/pages/search/widgets/search_text.dart';
import 'package:PiliPlus/pages/search_panel/controller.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class SearchUserController
    extends SearchPanelController<SearchUserData, SearchUserItemModel> {
  SearchUserController({
    required super.keyword,
    required super.searchType,
    required super.tag,
  });

  @override
  void onInit() {
    super.onInit();
    userType = UserType.all.obs;
    userOrderType = UserOrderType.def.obs;
  }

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
                        title: '用户粉丝数及等级排序顺序',
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: UserOrderType.values.map(
                              (e) {
                                final isCurr = e == userOrderType!.value;
                                return SearchText(
                                  text: e.label,
                                  onTap: (_) {
                                    userOrderType!.value = e;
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
                        title: '用户分类',
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: UserType.values.map(
                              (e) {
                                final isCurr = e == userType!.value;
                                return SearchText(
                                  text: e.label,
                                  onTap: (_) {
                                    userType!.value = e;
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
