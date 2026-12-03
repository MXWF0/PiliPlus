import 'package:PiliPlus/mx/player/android_pip.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('publishes changed video bounds in Android pixels', (
    tester,
  ) async {
    const channel = MethodChannel('com.example.piliplus/pip');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(
      channel,
      (call) async => calls.add(call),
    );
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetDevicePixelRatio);

    Widget surface(double top) => Directionality(
      textDirection: TextDirection.ltr,
      child: Stack(
        children: [
          Positioned(
            left: 40,
            top: top,
            width: 100,
            height: 50,
            child: const AndroidPipVideoBounds(child: SizedBox.expand()),
          ),
        ],
      ),
    );

    await tester.pumpWidget(surface(20));
    await tester.pumpWidget(surface(20));
    expect(calls.single.method, 'source');
    expect(calls.single.arguments, [80, 40, 280, 140]);

    await tester.pumpWidget(surface(35));
    expect(calls.last.arguments, [80, 70, 280, 170]);
    expect(calls, hasLength(2));
  });
}
