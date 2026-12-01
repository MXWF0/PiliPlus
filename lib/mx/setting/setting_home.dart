import 'package:PiliPlus/common/widgets/custom_icon.dart';
import 'package:PiliPlus/common/widgets/g2_shape_border.dart';
import 'package:PiliPlus/common/widgets/view_safe_area.dart';
import 'package:PiliPlus/models/common/setting_type.dart';
import 'package:PiliPlus/mx/design/mx_progressive_app_bar.dart';
import 'package:PiliPlus/mx/design/weeko_style.dart';
import 'package:PiliPlus/mx/setting/setting_account_actions.dart';
import 'package:PiliPlus/mx/setting/setting_navigation.dart';
import 'package:PiliPlus/mx/setting/setting_search_view.dart'
    show kMxSettingSearchHint;
import 'package:PiliPlus/pages/login/controller.dart';
import 'package:PiliPlus/router/search_expansion.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:get/get.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';
import 'package:material_ui/material_ui.dart';

typedef _Category = (SettingType, IconData, String);

const _sections = <(String, List<_Category>)>[
  (
    '播放与画质',
    [
      (.playSetting, Icons.play_circle_outline, '播放器'),
      (.videoSetting, Icons.video_settings_outlined, '画质与音质'),
      (.dmSetting, CustomIcons.dm_settings, '弹幕'),
    ],
  ),
  (
    '界面与浏览',
    [
      (.styleSetting, Icons.palette_outlined, '外观'),
      (.recommendSetting, Icons.explore_outlined, '推荐流'),
      (.dynSetting, CustomIcons.motion_photos_on_outlined, '动态'),
    ],
  ),
  (
    '互动与隐私',
    [
      (.replySetting, Icons.comment_outlined, '评论'),
      (.privacySetting, Icons.privacy_tip_outlined, '隐私'),
    ],
  ),
  (
    '功能与维护',
    [
      (.extraSetting, Icons.extension_outlined, '更多功能'),
      (.webdavSetting, MdiIcons.databaseCogOutline, 'WebDAV 同步'),
      (.about, Icons.info_outline, '关于与维护'),
    ],
  ),
];

class MxSettingsHome extends StatefulWidget {
  const MxSettingsHome({super.key});

  @override
  State<MxSettingsHome> createState() => _MxSettingsHomeState();
}

class _MxSettingsHomeState extends State<MxSettingsHome> {
  SettingType _type = .playSetting;
  String? _highlight;
  Key _paneKey = UniqueKey();
  late final _accountChanges = Accounts.account.watch();
  final _searchBarKey = GlobalKey();
  final _searchIconKey = GlobalKey();
  final _searchPromptKey = GlobalKey();

  Future<void> _openSearch(BuildContext source, bool wide) async {
    if (ModalRoute.of(source)?.isCurrent != true) return;
    SearchExpansion? expansion;
    final bar = _searchBarKey.currentContext?.findRenderObject();
    final immediate =
        MediaQuery.disableAnimationsOf(source) ||
        (Pref.pageTransition == Transition.noTransition &&
            !Pref.layeredPageTransition &&
            !Pref.coverPageTransition);
    if (bar is RenderBox && !immediate) {
      final overlay = Navigator.of(source).overlay?.context.findRenderObject();
      final icon = _searchIconKey.currentContext?.findRenderObject();
      final prompt = _searchPromptKey.currentContext?.findRenderObject();
      if (overlay is RenderBox &&
          overlay.hasSize &&
          bar.hasSize &&
          icon is RenderBox &&
          icon.hasSize &&
          prompt is RenderParagraph &&
          prompt.hasSize) {
        final rect = MatrixUtils.transformRect(
          bar.getTransformTo(overlay),
          Offset.zero & bar.size,
        );
        final viewport = Offset.zero & overlay.size;
        if (rect.isFinite &&
            !rect.isEmpty &&
            rect.left >= 0 &&
            rect.top >= 0 &&
            rect.right <= viewport.right &&
            rect.bottom <= viewport.bottom) {
          const radius = BorderRadius.all(
            Radius.circular(WeekoStyle.dialogRadius),
          );
          final cardColor = WeekoStyle.cardColor(source);
          expansion = SearchExpansion(
            source: radius.toRRect(rect),
            viewport: overlay.size,
            color: Color.alphaBlend(cardColor, Theme.of(source).canvasColor),
            icon:
                icon.localToGlobal(Offset.zero, ancestor: overlay) & icon.size,
            iconColor: ColorScheme.of(source).onSurfaceVariant,
            prompt: (
              span: prompt.text,
              baseline: prompt.localToGlobal(
                Offset(
                  0,
                  prompt.getDryBaseline(
                    prompt.constraints,
                    TextBaseline.alphabetic,
                  )!,
                ),
                ancestor: overlay,
              ),
              width: prompt.size.width,
              scaler: prompt.textScaler,
            ),
          );
        }
      }
    }
    await Get.toNamed<void>(
      '/settingsSearch',
      arguments: immediate ? SearchOpening.immediate : expansion,
    );
    // Search uses the same controls and can edit the open pane's values.
    if (wide && mounted) setState(() => _paneKey = UniqueKey());
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 680;
    final topInset = MxProgressiveScaffold.topInsetOf(context);
    final categories = _categories(context, wide, topInset);
    return MxProgressiveScaffold(
      title: const Text('设置'),
      body: ViewSafeArea(
        child: !wide
            ? categories
            : Row(
                children: [
                  SizedBox(
                    width: (MediaQuery.sizeOf(context).width * .38).clamp(
                      248.0,
                      360.0,
                    ),
                    child: categories,
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: .stretch,
                      children: [
                        Padding(
                          padding: EdgeInsets.fromLTRB(
                            WeekoStyle.pageInset,
                            topInset + 12,
                            WeekoStyle.pageInset,
                            4,
                          ),
                          child: Semantics(
                            header: true,
                            child: Text(
                              _type.title,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ),
                        ),
                        Expanded(
                          child: KeyedSubtree(
                            key: _paneKey,
                            child: buildSettingSection(
                              _type,
                              showAppBar: false,
                              highlightKey: _highlight,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _categories(BuildContext context, bool wide, double topInset) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    void open(SettingType type, [String? highlight]) {
      if (!wide) {
        openSettingSection(type, highlightKey: highlight);
      } else {
        setState(() {
          _type = type;
          _highlight = highlight;
          _paneKey = UniqueKey();
        });
      }
    }

    return ListView(
      primary: !wide,
      padding: EdgeInsets.fromLTRB(
        WeekoStyle.pageInset,
        topInset + 8,
        WeekoStyle.pageInset,
        MediaQuery.viewPaddingOf(context).bottom + 24,
      ),
      children: [
        WeekoCard(
          key: _searchBarKey,
          radius: WeekoStyle.dialogRadius,
          child: Builder(
            builder: (sourceContext) => InkWell(
              onTap: () => _openSearch(sourceContext, wide),
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: WeekoStyle.minActionHeight,
                ),
                child: Padding(
                  padding: WeekoStyle.rowPadding,
                  child: Row(
                    children: [
                      SizedBox(
                        width: 24,
                        child: Center(
                          child: Icon(
                            Icons.search_outlined,
                            key: _searchIconKey,
                            size: 20,
                            color: colors.onSurfaceVariant,
                            semanticLabel: '搜索',
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          kMxSettingSearchHint,
                          key: _searchPromptKey,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium!.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: WeekoStyle.sectionSpacing),
        MxSettingShortcuts(onOpen: open),
        for (final (title, items) in _sections) ...[
          const SizedBox(height: WeekoStyle.sectionSpacing),
          WeekoSection(
            title: title,
            child: Column(
              crossAxisAlignment: .stretch,
              children: [
                for (final (type, icon, label) in items)
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: wide ? 6 : 0),
                    child: ListTile(
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: WeekoStyle.rowInset - (wide ? 6 : 0),
                      ),
                      shape: const G2ShapeBorder(
                        radius: WeekoStyle.controlRadius,
                      ),
                      selected: wide && _type == type,
                      selectedTileColor: WeekoStyle.accentFill(colors),
                      minTileHeight: 52,
                      minLeadingWidth: 24,
                      horizontalTitleGap: 12,
                      leading: Icon(
                        icon,
                        size: 20,
                        color: wide && _type == type
                            ? colors.primary
                            : colors.onSurfaceVariant,
                      ),
                      title: Text(label),
                      trailing: wide
                          ? null
                          : Icon(
                              Icons.chevron_right,
                              size: 20,
                              color: colors.onSurfaceVariant,
                            ),
                      onTap: () => open(type),
                    ),
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: WeekoStyle.sectionSpacing),
        WeekoSection(
          title: '账号操作',
          child: StreamBuilder(
            stream: _accountChanges,
            builder: (context, _) => Column(
              crossAxisAlignment: .stretch,
              children: [
                ListTile(
                  contentPadding: WeekoStyle.rowPadding,
                  minLeadingWidth: 24,
                  horizontalTitleGap: 12,
                  leading: Icon(
                    Icons.switch_account_outlined,
                    size: 20,
                    color: colors.onSurfaceVariant,
                  ),
                  title: const Text('切换账号'),
                  onTap: () => LoginPageController.switchAccountDialog(context),
                ),
                if (Accounts.account.isNotEmpty)
                  ListTile(
                    contentPadding: WeekoStyle.rowPadding,
                    minLeadingWidth: 24,
                    horizontalTitleGap: 12,
                    leading: Icon(
                      Icons.logout_outlined,
                      size: 20,
                      color: colors.onSurfaceVariant,
                    ),
                    title: const Text('退出登录'),
                    onTap: () => showSettingLogoutDialog(context),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
