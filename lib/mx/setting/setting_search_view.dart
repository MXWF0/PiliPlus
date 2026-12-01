import 'package:PiliPlus/common/widgets/advanced_materials.dart';
import 'package:PiliPlus/common/widgets/g2_shape_border.dart';
import 'package:PiliPlus/common/widgets/view_insets_safe_area.dart';
import 'package:PiliPlus/mx/design/mx_floating_island.dart';
import 'package:PiliPlus/mx/design/mx_progressive_app_bar.dart';
import 'package:PiliPlus/mx/design/weeko_style.dart';
import 'package:PiliPlus/mx/setting/grouped_setting_list.dart';
import 'package:PiliPlus/mx/setting/setting_account_actions.dart';
import 'package:PiliPlus/mx/setting/setting_layout_config.dart';
import 'package:PiliPlus/mx/setting/setting_navigation.dart';
import 'package:PiliPlus/mx/setting/setting_search_index.dart';
import 'package:PiliPlus/pages/login/controller.dart';
import 'package:PiliPlus/router/search_expansion.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:material_ui/material_ui.dart';

const String kMxSettingSearchHint = '搜索设置、画质、备份…';

class MxSettingSearchView extends StatefulWidget {
  const MxSettingSearchView({super.key});

  @override
  State<MxSettingSearchView> createState() => _MxSettingSearchViewState();
}

class _MxSettingSearchViewState extends State<MxSettingSearchView> {
  final _text = TextEditingController();
  final _focusNode = FocusNode();
  late final _accountChanges = Accounts.account.watch();
  late final _index = MxSettingSearchIndex({
    for (final type in settingLayout.keys) type: type.settings,
  });
  late final _route = ModalRoute.of(context)!;
  late final _expansion = switch (_route.settings.arguments) {
    final SearchExpansion expansion => expansion,
    _ => null,
  };
  bool get _expandsFromSource => _expansion != null;
  bool _bodyReady = false;

  @override
  void initState() {
    super.initState();
    // Let the search field take focus before laying out the shortcuts.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _expandsFromSource) {
        setState(() => _bodyReady = true);
      }
    });
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final motion = _expansion?.viewport == MediaQuery.sizeOf(context)
        ? _route.animation
        : null;
    final canPop = _route.impliesAppBarDismissal;
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _focusNode.unfocus();
      },
      child: MxProgressiveScaffold(
        backgroundColor: motion == null ? null : Colors.transparent,
        automaticallyImplyLeading: false,
        leadingWidth: canPop ? 60 : null,
        leading: canPop
            ? _reveal(
                const Padding(
                  padding: EdgeInsetsDirectional.only(start: 12),
                  child: Center(child: MxBackIsland()),
                ),
                motion,
                const Interval(.16, .58),
              )
            : null,
        titleSpacing: canPop ? 4 : 14,
        title: _reveal(
          _buildSearchCapsule(context, motion),
          motion,
          const Interval(.16, .58),
        ),
        actions: [
          _reveal(
            _buildSearchActions(context, motion),
            motion,
            const Interval(.16, .58),
          ),
        ],
        body: _expandsFromSource && !_bodyReady
            ? const SizedBox.shrink()
            : _reveal(
                ViewInsetsSafeArea(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 720),
                      child: StreamBuilder(
                        stream: _accountChanges,
                        builder: (context, _) => ValueListenableBuilder(
                          valueListenable: _text,
                          builder: (context, value, _) =>
                              _results(context, value.text.trim()),
                        ),
                      ),
                    ),
                  ),
                ),
                motion,
                const Interval(.45, .85),
              ),
      ),
    );
  }

  Widget _reveal(Widget child, Animation<double>? motion, Interval interval) =>
      motion == null
      ? child
      : FadeTransition(
          opacity: motion.drive(CurveTween(curve: interval)),
          child: child,
        );

  Widget _afterExpansion(Widget child, Animation<double>? motion) => _reveal(
    child,
    motion,
    SearchExpansionTransitionsBuilder.contentHandoff,
  );

  Widget _buildSearchCapsule(BuildContext context, Animation<double>? motion) {
    final colors = ColorScheme.of(context);
    final glass = AdvancedMaterials.isEnabled(context);
    final isDark = colors.brightness == Brightness.dark;
    final capsuleColor = glass
        ? (isDark
              ? Color.alphaBlend(
                  colors.onSecondaryContainer.withValues(alpha: 0.12),
                  AdvancedMaterials.tint(colors),
                )
              : Color.alphaBlend(
                  Colors.white.withValues(alpha: 0.48),
                  AdvancedMaterials.tint(colors),
                ))
        : colors.surfaceContainerHighest.withValues(alpha: 0.72);
    return Container(
      height: 42,
      alignment: Alignment.center,
      padding: const EdgeInsets.only(left: 14, right: 4),
      decoration: BoxDecoration(
        color: capsuleColor,
        borderRadius: const BorderRadius.all(Radius.circular(21)),
        border: Border.fromBorderSide(
          glass
              ? AdvancedMaterials.glassBorderSide(colors.brightness)
              : BorderSide(
                  color: colors.outlineVariant.withValues(alpha: 0.30),
                  width: 0.8,
                ),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: _afterExpansion(
              TextField(
                key: _expansion?.fieldKey,
                autofocus: true,
                focusNode: _focusNode,
                controller: _text,
                textInputAction: .search,
                onSubmitted: (_) => _focusNode.unfocus(),
                decoration: InputDecoration(
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 8),
                  hintText: _expandsFromSource ? null : kMxSettingSearchHint,
                  hint: _expandsFromSource
                      ? Text(
                          kMxSettingSearchHint,
                          key: _expansion!.hintKey,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        )
                      : null,
                  border: InputBorder.none,
                ),
              ),
              motion,
            ),
          ),
          ValueListenableBuilder(
            valueListenable: _text,
            builder: (context, value, _) => IconButton(
              tooltip: '清空搜索',
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 32, height: 32),
              iconSize: 18,
              icon: const Icon(Icons.clear),
              onPressed: value.text.isEmpty ? null : _text.clear,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchActions(BuildContext context, Animation<double>? motion) =>
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          MxCircleIsland(
            size: 38,
            tooltip: '搜索',
            foregroundColor: ColorScheme.of(context).primary,
            onPressed: _focusNode.unfocus,
            icon: _afterExpansion(
              Icon(Icons.search, key: _expansion?.submitIconKey, size: 20),
              motion,
            ),
          ),
          const SizedBox(width: 12),
        ],
      );

  Widget _results(BuildContext context, String query) {
    final safe = MediaQuery.viewPaddingOf(context);
    final padding = EdgeInsets.fromLTRB(
      safe.left + WeekoStyle.pageInset,
      MxProgressiveScaffold.topInsetOf(context) + WeekoStyle.pageInset,
      safe.right + WeekoStyle.pageInset,
      safe.bottom + 24,
    );
    if (query.isEmpty) {
      return ListView(
        key: const ValueKey('setting-suggestions'),
        padding: padding,
        children: [
          Semantics(
            header: true,
            child: Padding(
              padding: const EdgeInsetsDirectional.only(start: 12),
              child: Text('推荐搜索', style: WeekoStyle.sectionTitle(context)),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final suggestion in settingSearchSuggestions)
                ActionChip(
                  shape: const G2ShapeBorder(radius: WeekoStyle.dialogRadius),
                  side: BorderSide.none,
                  elevation: 0,
                  pressElevation: 0,
                  backgroundColor: WeekoStyle.accentFill(
                    ColorScheme.of(context),
                    WeekoStyle.chipTint,
                  ),
                  label: Text(suggestion),
                  onPressed: () => _text.value = TextEditingValue(
                    text: suggestion,
                    selection: TextSelection.collapsed(
                      offset: suggestion.length,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: WeekoStyle.sectionSpacing),
          MxSettingShortcuts(
            onOpen: (type, key) {
              FocusScope.of(context).unfocus();
              openSettingSection(type, highlightKey: key);
            },
          ),
        ],
      );
    }
    final matches = _index
        .search(query)
        .where(
          (entry) =>
              entry.accountAction != .logout || Accounts.account.isNotEmpty,
        )
        .toList();
    if (matches.isEmpty) {
      return ListView(
        key: const ValueKey('setting-no-results'),
        padding: padding,
        children: [
          const SizedBox(height: 40),
          Icon(
            Icons.search_off_outlined,
            size: 40,
            color: ColorScheme.of(context).primary,
          ),
          const SizedBox(height: 12),
          const Text('没有找到匹配的设置', textAlign: .center),
          const SizedBox(height: 4),
          Text(
            '试试「画质」「备份」等更短的关键词。',
            style: Theme.of(context).textTheme.bodySmall,
            textAlign: .center,
          ),
        ],
      );
    }
    return ListView.separated(
      key: ValueKey(query),
      padding: padding,
      itemCount: matches.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) => _result(context, matches[index]),
    );
  }

  Widget _result(BuildContext context, MxSettingSearchEntry entry) {
    final theme = Theme.of(context);
    final source = Text(
      entry.source,
      style: theme.textTheme.labelMedium!.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
    void open() {
      FocusScope.of(context).unfocus();
      switch (entry.accountAction) {
        case .switchAccount:
          LoginPageController.switchAccountDialog(context);
        case .logout:
          showSettingLogoutDialog(context);
        case null:
          openSettingResult(entry);
      }
    }

    return MxSettingCard(
      child: switch (entry.model) {
        final model? => Column(
          crossAxisAlignment: .stretch,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.only(
                start: WeekoStyle.rowInset,
                end: 8,
              ),
              child: Row(
                children: [
                  Expanded(child: source),
                  IconButton(
                    tooltip: '前往${entry.type.title}定位${entry.title}',
                    onPressed: open,
                    icon: const Icon(Icons.my_location_outlined, size: 20),
                  ),
                ],
              ),
            ),
            MxSettingRow(type: entry.type, model: model),
          ],
        ),
        null => ListTile(
          contentPadding: WeekoStyle.rowPadding,
          title: Text(entry.title),
          subtitle: source,
          trailing: const Icon(Icons.chevron_right),
          onTap: open,
        ),
      },
    );
  }
}
