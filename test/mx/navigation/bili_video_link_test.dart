import 'package:PiliPlus/mx/navigation/bili_video_link.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'video IDs, HTTPS links and app deep links preserve playback parameters',
    () {
      expect(
        BiliVideoLink.parse(' BV1Mc411h7cw '),
        Uri.parse('https://www.bilibili.com/video/BV1Mc411h7cw'),
      );
      expect(
        BiliVideoLink.parse('//m.bilibili.com/video/av170001?p=2&t=12'),
        Uri.parse('https://m.bilibili.com/video/av170001?p=2&t=12'),
      );
      expect(
        BiliVideoLink.parse('bilibili://video/170001?page=1&cid=2900'),
        Uri.parse('bilibili://video/170001?page=1&cid=2900'),
      );
      expect(
        BiliVideoLink.parse('https://www.bilibili.com/bangumi/play/ep1234'),
        isNotNull,
      );
    },
  );

  test('copied share text resolves the URL without swallowing its title', () {
    expect(
      BiliVideoLink.parse('【视频标题】 https://b23.tv/a1B2c3?share=qq。复制打开'),
      Uri.parse('https://b23.tv/a1B2c3?share=qq'),
    );
    expect(
      BiliVideoLink.parse(
        'https://www.bilibili.com/video/BV1Mc411h7cw?t=12 视频标题',
      )?.queryParameters['t'],
      '12',
    );
  });

  test('unrelated and misleading URLs do not open the player', () {
    for (final link in [
      'https://www.bilibili.com.evil.test/video/BV1Mc411h7cw',
      'https://evil.test/video/BV1Mc411h7cw',
      'https://www.bilibili.com@evil.test/video/BV1Mc411h7cw',
      'https://evil.test@www.bilibili.com/video/BV1Mc411h7cw',
      'https://mall.bilibili.com/orderlist.html',
      'https://b23.tv/',
      'bilibili://login',
    ]) {
      expect(BiliVideoLink.parse(link), isNull, reason: link);
    }
  });
}
