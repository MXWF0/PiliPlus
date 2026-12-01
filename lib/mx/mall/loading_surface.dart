import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/pages/mall/navigation.dart';
import 'package:material_ui/material_ui.dart';

const mallRootToolbarHeight = 48.0;
const mallSegmentHeight = 44.0;

class MallDocumentLoad extends ChangeNotifier {
  double? _progress = 0;
  bool _hasPainted = false;
  double? get progress => _progress;
  bool get hasPainted => _hasPainted;

  void start() {
    if (_progress == 0) return;
    _progress = 0;
    notifyListeners();
  }

  void advance(int percent) {
    final previous = _progress;
    if (previous == null) return;
    final next = (percent / 100).clamp(previous, .95);
    if (next == previous) return;
    _progress = next;
    notifyListeners();
  }

  void commit() {
    if (_hasPainted) return;
    _hasPainted = true;
    notifyListeners();
  }

  void finish({required bool painted}) {
    if (_progress == null && (!painted || _hasPainted)) return;
    _hasPainted |= painted;
    _progress = null;
    notifyListeners();
  }
}

class MallToolbarBottom extends StatelessWidget implements PreferredSizeWidget {
  const MallToolbarBottom({
    super.key,
    this.rootPage = false,
    this.selected,
    this.onSelected,
    this.load,
  });

  final bool rootPage;
  final MallDestination? selected;
  final ValueChanged<MallDestination>? onSelected;
  final MallDocumentLoad? load;

  @override
  Size get preferredSize =>
      Size.fromHeight((rootPage ? mallSegmentHeight : 0) + 2);

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (rootPage)
          Row(
            children: [
              for (final destination in MallDestination.values)
                Expanded(
                  child: Semantics(
                    selected: selected == destination,
                    child: TextButton(
                      onPressed: onSelected == null
                          ? null
                          : () => onSelected!(destination),
                      style: TextButton.styleFrom(
                        minimumSize: const Size(0, mallSegmentHeight),
                        padding: EdgeInsets.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        foregroundColor: selected == destination
                            ? scheme.onSecondaryContainer
                            : scheme.onSurfaceVariant,
                        backgroundColor: selected == destination
                            ? scheme.secondaryContainer
                            : Colors.transparent,
                        shape: const RoundedRectangleBorder(
                          borderRadius: Style.mdRadius,
                        ),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(destination.label, maxLines: 1),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        SizedBox(
          height: 2,
          child: load == null
              ? null
              : ListenableBuilder(
                  listenable: load!,
                  builder: (_, _) => switch (load!.progress) {
                    final progress? => LinearProgressIndicator(
                      value: progress,
                      minHeight: 2,
                    ),
                    null => const SizedBox.shrink(),
                  },
                ),
        ),
      ],
    );
  }
}

class MallLoadingSurface extends StatelessWidget {
  const MallLoadingSurface({super.key, this.kind, this.home = false});

  final MallPageKind? kind;
  final bool home;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.surfaceContainerHigh;
    final detail =
        kind == MallPageKind.product || kind == MallPageKind.ticketDetail;
    Widget block({required double height, double width = double.infinity}) =>
        Container(
          height: height,
          width: width,
          decoration: BoxDecoration(color: color, borderRadius: Style.mdRadius),
        );

    return ColoredBox(
      color: theme.scaffoldBackgroundColor,
      child: Semantics(
        label: '正在加载会员购',
        liveRegion: true,
        child: ExcludeSemantics(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: ListView(
                primary: false,
                padding: const EdgeInsets.all(Style.safeSpace),
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  if (home) ...[
                    block(height: 40),
                    const SizedBox(height: 12),
                    Row(
                      spacing: 8,
                      children: [
                        for (var index = 0; index < 2; index++)
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                AspectRatio(
                                  aspectRatio: 1,
                                  child: block(height: 0),
                                ),
                                const SizedBox(height: 8),
                                block(height: 12),
                                const SizedBox(height: 6),
                                block(height: 10, width: 64),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ] else ...[
                    if (detail) ...[
                      AspectRatio(aspectRatio: 4 / 3, child: block(height: 0)),
                      const SizedBox(height: 12),
                    ],
                    for (var index = 0; index < (detail ? 1 : 3); index++) ...[
                      block(height: detail ? 48 : 72),
                      const SizedBox(height: 8),
                    ],
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
