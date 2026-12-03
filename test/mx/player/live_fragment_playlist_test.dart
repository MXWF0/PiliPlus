import 'dart:async';
import 'dart:io';

import 'package:PiliPlus/mx/media/live_clip.dart';
import 'package:PiliPlus/mx/media/live_fragments.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:flutter_test/flutter_test.dart';

class _FinishedRecording extends Fake implements LiveFragmentRecording {
  _FinishedRecording(this.file, this.completion);

  @override
  final File file;

  @override
  final Future<bool> completion;

  @override
  void stop() {}
}

class _ClipFile extends Fake implements File {
  _ClipFile(this.parent);

  @override
  final Directory parent;
}

class _ClipDirectory extends Fake implements Directory {
  bool removed = false;

  @override
  Future<FileSystemEntity> delete({bool recursive = false}) async {
    removed = true;
    return this;
  }
}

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

  for (final throwsImmediately in [false, true]) {
    testWidgets(
      'an early recording completion returns to idle (error: $throwsImmediately)',
      (tester) async {
        final directory = _ClipDirectory();
        final failure = Completer<bool>();
        await tester.pumpWidget(
          MaterialApp(
            builder: FlutterSmartDialog.init(),
            home: Scaffold(
              body: LiveClipButton(
                isPlaying: () => true,
                source: () => base,
                prepareRecording: (_) => SynchronousFuture(
                  _FinishedRecording(
                    _ClipFile(directory),
                    throwsImmediately
                        ? failure.future
                        : SynchronousFuture(false),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.byType(IconButton));
        if (throwsImmediately) {
          await tester.pump();
          failure.completeError(const FormatException('invalid playlist'));
        }
        await tester.pump();
        expect(directory.removed, isTrue);
        expect(find.byTooltip('停止录制并导出'), findsNothing);
        expect(
          tester.widget<IconButton>(find.byType(IconButton)).onPressed,
          isNotNull,
        );
        for (var i = 0; i < 3; i++) {
          await tester.pump(const Duration(seconds: 3));
          await tester.pumpAndSettle();
        }
      },
    );
  }
}
