import 'dart:async';

import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/video/play/url.dart';
import 'package:PiliPlus/models_new/video/video_detail/data.dart';
import 'package:PiliPlus/mx/player/tap_playback_prefetch.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'a non-Dio decoding error remains attached to the pending request',
    () async {
      final tap = TapPlaybackPrefetch('video')
        ..startDetail(() async => throw StateError('bad payload'));
      await Future<void>.delayed(Duration.zero);
      expect(
        (await tap.takeDetail('video')).toString(),
        contains('bad payload'),
      );
    },
  );

  test(
    'detail and playback start at tap and can finish independently',
    () async {
      final tap = TapPlaybackPrefetch('video');
      final detail = Completer<LoadingState<VideoDetailData>>();
      final play = Completer<LoadingState<PlayUrlModel>>();
      var detailRequests = 0;
      var playRequests = 0;
      for (var i = 0; i < 2; i++) {
        tap
          ..startDetail(() {
            detailRequests++;
            return detail.future;
          })
          ..startPlay(11, () {
            playRequests++;
            return play.future;
          });
      }
      expect(detailRequests, 1);
      expect(playRequests, 1);
      final pagePlay = tap.takePlay('video', 11)!;
      final response = Success(PlayUrlModel());
      play.complete(response);
      expect(await pagePlay, same(response));
      expect(detail.isCompleted, isFalse);
      expect(tap.takePlay('video', 11), isNull);

      final detailResponse = Success(VideoDetailData(bvid: 'video'));
      detail.complete(detailResponse);
      expect(await tap.takeDetail('video'), same(detailResponse));
      expect(tap.takeDetail('video'), isNull);
    },
  );

  test('another page or part cannot take the tapped media request', () {
    final tap = TapPlaybackPrefetch('one')
      ..startPlay(11, () async => Success(PlayUrlModel()))
      ..startPlay(12, () async => Success(PlayUrlModel()))
      ..startDetail(() async => Success(VideoDetailData(bvid: 'one')));
    expect(tap.takePlay('one', 12), isNull);
    expect(tap.takePlay('two', 11), isNull);
    expect(tap.takeDetail('two'), isNull);
    expect(tap.takePlay('one', 11), isNotNull);
  });

  test(
    'a detail transport failure before consumption leaves playback usable',
    () async {
      final response = Success(PlayUrlModel());
      final tap = TapPlaybackPrefetch('video')
        ..startDetail(
          () => Future.error(
            DioException(
              requestOptions: RequestOptions(),
              type: DioExceptionType.connectionTimeout,
              message: 'details unavailable',
            ),
          ),
        )
        ..startPlay(11, () async => response);
      await Future<void>.delayed(Duration.zero);
      expect(await tap.takePlay('video', 11), same(response));
      final failure = await tap.takeDetail('video');
      expect(failure, isA<Error>());
      expect(failure.toString(), contains('details unavailable'));
    },
  );

  test('supplement only blocks open when the first DASH list lacks a suitable lower stream', () {
    PlayUrlModel response(List<int> available) => PlayUrlModel.fromJson({
      'dash': {
        'video': [
          for (final quality in available) {'id': quality, 'codecs': 'avc1'},
        ],
      },
      'accept_quality': [80, 64, 32],
      'support_formats': [
        for (final quality in [80, 64, 32])
          {
            'quality': quality,
            'codecs': ['avc1'],
          },
      ],
    });
    expect(TapPlaybackPrefetch.qualityForOpen(response([80]), 32), 32);
    expect(TapPlaybackPrefetch.qualityForOpen(response([80, 32]), 32), isNull);
    expect(TapPlaybackPrefetch.qualityForOpen(response([80]), 80), isNull);
    expect(TapPlaybackPrefetch.qualityForOpen(PlayUrlModel(), 32), isNull);
  });
}
