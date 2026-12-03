import 'package:PiliPlus/common/widgets/flutter/pop_scope.dart' as app;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('back targets the top overlay or the nearest guarded route', (
    tester,
  ) async {
    final navigator = GlobalKey<NavigatorState>();
    var homeBacks = 0;
    var guardedBacks = 0;
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigator,
        home: app.PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) homeBacks++;
          },
          child: const Scaffold(body: Text('首页')),
        ),
      ),
    );
    expect(await tester.binding.handlePopRoute(), isTrue);
    expect(homeBacks, 1);
    navigator.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => app.PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) guardedBacks++;
          },
          child: const Scaffold(body: Text('播放 / 会员购')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final context = tester.element(find.text('播放 / 会员购'));
    showDialog<void>(
      context: context,
      builder: (_) => const AlertDialog(title: Text('弹窗')),
    );
    await tester.pumpAndSettle();
    expect(await tester.binding.handlePopRoute(), isTrue);
    await tester.pumpAndSettle();
    expect(find.text('弹窗'), findsNothing);
    showModalBottomSheet<void>(
      context: context,
      builder: (_) => const Text('底部面板'),
    );
    await tester.pumpAndSettle();
    expect(await tester.binding.handlePopRoute(), isTrue);
    await tester.pumpAndSettle();
    expect(find.text('底部面板'), findsNothing);
    expect(guardedBacks, 0);
    expect(await tester.binding.handlePopRoute(), isTrue);
    expect(guardedBacks, 1);
    expect(homeBacks, 1);
  });
}
