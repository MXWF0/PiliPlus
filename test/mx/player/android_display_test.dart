import 'package:PiliPlus/mx/display/android_display.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('maps video fps to the native rate hints and ignores unknown fps', () {
    expect(AndroidPlaybackDisplay.videoRate(23.976), 24);
    expect(AndroidPlaybackDisplay.videoRate(29.97), 30);
    expect(AndroidPlaybackDisplay.videoRate(59.94), 60);
    expect(AndroidPlaybackDisplay.videoRate(null), isNull);
    expect(AndroidPlaybackDisplay.videoRate(double.infinity), isNull);
  });
}
