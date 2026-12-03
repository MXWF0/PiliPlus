import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

class SubtitleGeometry extends SingleChildRenderObjectWidget {
  const SubtitleGeometry({
    super.key,
    required this.bottomPadding,
    required this.report,
    required super.child,
  });

  final double bottomPadding;
  final ValueChanged<double> report;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _SubtitleGeometryBox(bottomPadding, report);

  @override
  void updateRenderObject(BuildContext context, RenderProxyBox renderObject) {
    final box = renderObject as _SubtitleGeometryBox..report = report;
    if (box.bottomPadding != bottomPadding) {
      box
        ..bottomPadding = bottomPadding
        ..markNeedsLayout();
    }
  }
}

class _SubtitleGeometryBox extends RenderProxyBox {
  _SubtitleGeometryBox(this.bottomPadding, this.report);

  double bottomPadding;
  ValueChanged<double> report;
  double? _last;

  @override
  void performLayout() {
    super.performLayout();
    final extent = size.height == 0 ? 0.0 : size.height + bottomPadding + 4;
    if (extent == _last) return;
    _last = extent;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (attached && _last == extent) report(extent);
    });
  }
}
