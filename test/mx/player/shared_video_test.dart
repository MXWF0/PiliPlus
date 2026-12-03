import 'package:PiliPlus/mx/share/shared_video.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('share sheet permits only Bilibili HTTPS or HTTP hosts', () {
    for (final valid in [
      'https://www.bilibili.com/video/BV1Xq4y1S7fb',
      'https://m.bilibili.com/bangumi/play/ep32374',
      'http://b23.tv/short',
    ]) {
      expect(SharedVideo.isBilibili(Uri.parse(valid)), isTrue);
    }
    for (final invalid in [
      'https://bilibili.com.example.com/video/BV1Xq4y1S7fb',
      'https://bilibili.com@example.com/video/BV1Xq4y1S7fb',
      'file:///data/local/file',
    ]) {
      expect(SharedVideo.isBilibili(Uri.parse(invalid)), isFalse);
    }
  });
}
