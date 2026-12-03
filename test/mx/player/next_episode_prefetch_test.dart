import 'dart:async';

import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/common/video/video_type.dart';
import 'package:PiliPlus/models/video/play/url.dart';
import 'package:PiliPlus/models_new/video/video_detail/data.dart';
import 'package:PiliPlus/mx/player/next_episode_prefetch.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final account = Object();
  EpisodePlayRequest request(int cid, {Object? viewer}) => (
    account: viewer ?? account,
    bvid: 'video',
    cid: cid,
    epId: null,
    seasonId: null,
    videoType: VideoType.ugc,
    tryLook: false,
    voiceBalance: false,
  );

  Future<void> noWarmup(PlayUrlModel _, CancelToken _) async {}

  test(
    'the window begins 20 seconds before end and excludes unknown duration',
    () {
      const duration = Duration(minutes: 1);
      expect(
        NextEpisodePrefetch.inWindow(const Duration(seconds: 39), duration),
        isFalse,
      );
      expect(
        NextEpisodePrefetch.inWindow(const Duration(seconds: 40), duration),
        isTrue,
      );
      expect(NextEpisodePrefetch.inWindow(duration, duration), isFalse);
      expect(NextEpisodePrefetch.inWindow(duration, Duration.zero), isFalse);
    },
  );

  test(
    'takes the pending episode once without waiting for CDN warmup',
    () async {
      final loaded = Completer<LoadingState<PlayUrlModel>>();
      final warming = Completer<void>();
      final response = PlayUrlModel();
      var requests = 0;
      var warmups = 0;
      final prefetch = NextEpisodePrefetch(
        load: (episode, cancel) {
          requests++;
          expect(episode, request(21));
          return loaded.future;
        },
      );
      Future<void> warm(PlayUrlModel data, CancelToken cancel) {
        expect(data, same(response));
        warmups++;
        return warming.future;
      }

      prefetch
        ..start(request(21), warm: warm)
        ..start(request(21), warm: warm);
      final consumed = prefetch.take(request(21))!;
      expect(prefetch.take(request(21)), isNull);
      expect(requests, 1);
      loaded.complete(Success(response));
      expect(await consumed.play, same(response));
      expect(warmups, 1);
      expect(warming.isCompleted, isFalse);
      warming.complete();
    },
  );

  test('a different episode or viewer cancels the held request', () async {
    final call = Completer<LoadingState<PlayUrlModel>>();
    late CancelToken token;
    final prefetch = NextEpisodePrefetch(
      load: (_, cancel) {
        token = cancel;
        return call.future;
      },
    );
    var warmed = false;
    prefetch.start(request(21), warm: (_, _) async => warmed = true);
    expect(prefetch.take(request(21, viewer: Object())), isNull);
    expect(token.isCancelled, isTrue);
    expect(prefetch.take(request(21)), isNull);
    call.complete(Success(PlayUrlModel()));
    await Future<void>.delayed(Duration.zero);
    expect(warmed, isFalse);
  });

  test('a URL older than a minute is discarded', () {
    var elapsed = Duration.zero;
    late CancelToken token;
    final prefetch = NextEpisodePrefetch(
      elapsed: () => elapsed,
      load: (_, cancel) async {
        token = cancel;
        return Success(PlayUrlModel());
      },
    )..start(request(21), warm: noWarmup);
    elapsed = const Duration(seconds: 61);
    expect(prefetch.take(request(21)), isNull);
    expect(token.isCancelled, isTrue);
  });

  test('an API error leaves foreground playback free to retry', () async {
    final prefetch = NextEpisodePrefetch(
      load: (_, _) async => const Error('PlayUrl unavailable'),
    )..start(request(21), warm: (_, _) async => fail('warmed a failed URL'));
    expect(await prefetch.take(request(21))!.play, isNull);
  });

  test(
    'UGC detail starts independently and is returned with the same hit',
    () async {
      final play = Completer<LoadingState<PlayUrlModel>>();
      final response = VideoDetailData(bvid: 'video');
      final prefetch = NextEpisodePrefetch(
        load: (_, _) => play.future,
        loadDetail: (bvid, _) async {
          expect(bvid, 'video');
          return Success(response);
        },
      )..start(request(21), withDetail: true, warm: noWarmup);
      final hit = prefetch.take(request(21))!;
      expect(await hit.detail, same(response));
      expect(play.isCompleted, isFalse);
      play.complete(Success(PlayUrlModel()));
      expect(await hit.play, isNotNull);
      prefetch.dispose();
    },
  );

  test('account changes cancel a generation even after it was taken', () async {
    final accountChanges = ChangeNotifier();
    final play = Completer<LoadingState<PlayUrlModel>>();
    final detail = Completer<LoadingState<VideoDetailData>>();
    late CancelToken token;
    final prefetch = NextEpisodePrefetch(
      accountChanges: accountChanges,
      load: (_, cancel) {
        token = cancel;
        return play.future;
      },
      loadDetail: (_, _) => detail.future,
    )..start(request(21), withDetail: true, warm: noWarmup);
    final hit = prefetch.take(request(21))!;
    accountChanges.notifyListeners();
    expect(token.isCancelled, isTrue);
    play.complete(Success(PlayUrlModel()));
    detail.complete(Success(VideoDetailData()));
    expect(await hit.play, isNull);
    expect(await hit.detail, isNull);
    prefetch.dispose();
    accountChanges.dispose();
  });
}
