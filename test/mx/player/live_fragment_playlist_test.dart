import 'package:PiliPlus/mx/media/live_fragments.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final base = Uri.parse('https://cdn.example/live/room.m3u8?token=temporary');

  test(
    'uses fragment sequence and keyframe metadata from the live playlist',
    () {
      final playlist = LiveFragmentPlaylist.parse(base, '''
#EXTM3U
#EXT-X-MEDIA-SEQUENCE:201
#EXT-X-MAP:URI="init.m4s"
#EXT-BILI-AUX:0|N|0|0
#EXTINF:1.0,
201.m4s
#EXT-BILI-AUX:0|K|0|0
#EXTINF:1.25,
202.m4s?part=keep
#EXT-X-DISCONTINUITY
#EXTINF:1.0,
203.m4s
''');

      expect(playlist.initialization, base.resolve('init.m4s'));
      expect(playlist.fragments.map((fragment) => fragment.sequence), [
        201,
        202,
        203,
      ]);
      expect(playlist.fragments.first.keyframe, isFalse);
      expect(playlist.fragments[1].keyframe, isTrue);
      expect(playlist.fragments[1].url, base.resolve('202.m4s?part=keep'));
      expect(playlist.fragments[1].seconds, 1.25);
      expect(playlist.fragments.last.discontinuity, isTrue);
    },
  );

  test('rejects streams that require a key or lack initialization', () {
    expect(
      () => LiveFragmentPlaylist.parse(base, '''
#EXTM3U
#EXT-X-MAP:URI="init.m4s"
#EXT-X-KEY:METHOD=AES-128,URI="key"
#EXTINF:1,
201.m4s
'''),
      throwsFormatException,
    );
    expect(
      () => LiveFragmentPlaylist.parse(base, '#EXTM3U\n#EXTINF:1,\n201.ts'),
      throwsFormatException,
    );
  });
}
