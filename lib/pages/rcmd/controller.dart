import 'dart:async';
import 'dart:developer' as developer;
import 'dart:io' show Platform;

import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/video.dart';
import 'package:PiliPlus/models/common/rcmd_source.dart';
import 'package:PiliPlus/mx/feeds/recommendation_snapshot.dart';
import 'package:PiliPlus/pages/common/common_controller.dart'
    show RefreshImplMixin;
import 'package:PiliPlus/pages/common/common_list_controller.dart';
import 'package:PiliPlus/utils/extension/scroll_controller_ext.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

class RcmdController extends CommonListController with RefreshImplMixin {
  @override
  Object get dataScope => Accounts.main;

  late bool enableSaveLastData = Pref.enableSaveLastData;

  /// 可在设置页切换后立即生效，无需重启
  RcmdSource rcmdSource = Pref.rcmdSource;

  int? lastRefreshAt;
  late bool savedRcmdTip = Pref.savedRcmdTip;
  bool _usingSnapshot = false;
  final _freshRecommendations = Rxn<List<dynamic>>();
  bool get hasFreshRecommendations => _freshRecommendations.value != null;

  String get _snapshotScope =>
      '${Accounts.main.mid}:${Accounts.get(.recommend).mid}:${rcmdSource.name}';

  @override
  bool get isEnd => false;

  @override
  void onInit() {
    super.onInit();
    page = 0;
    if (Platform.isAndroid && _restoreSnapshot()) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!isClosed && _usingSnapshot) unawaited(queryData());
      });
    } else {
      queryData();
    }
  }

  bool _restoreSnapshot() {
    final items = RecommendationSnapshot.decode(
      GStorage.localCache.get(LocalCacheKey.recommendationSnapshot),
      _snapshotScope,
      now: DateTime.now(),
    );
    if (items == null) return false;
    try {
      final decode = rcmdSource == .app
          ? VideoHttp.decodeAppRecommendation
          : VideoHttp.decodeWebRecommendation;
      final videos = items.map(decode).nonNulls.toList();
      if (videos.isEmpty) return false;
      _usingSnapshot = true;
      loadingState.value = Success(videos);
      return true;
    } on TypeError catch (error) {
      developer.log('Invalid recommendation snapshot item', error: error);
      return false;
    } on FormatException catch (error) {
      developer.log('Invalid recommendation snapshot item', error: error);
      return false;
    }
  }

  @override
  Future<LoadingState> customGetData() {
    final scope = _snapshotScope;
    void saveSnapshot(List<Map<String, dynamic>> items) {
      if (isClosed || scope != _snapshotScope) return;
      final encoded = RecommendationSnapshot.encode(
        scope,
        items,
        now: DateTime.now(),
      );
      unawaited(
        GStorage.localCache
            .put(LocalCacheKey.recommendationSnapshot, encoded)
            .onError(
              (error, stack) => developer.log(
                'Failed to persist recommendations',
                error: error,
                stackTrace: stack,
              ),
            ),
      );
    }

    final snapshot = Platform.isAndroid && page == 0 ? saveSnapshot : null;
    return switch (rcmdSource) {
      RcmdSource.app => VideoHttp.rcmdVideoListApp(
        freshIdx: page,
        onSnapshot: snapshot,
      ),
      // 桌面端：与官方 Windows 客户端一致，每次请求 30 条
      RcmdSource.desktop => VideoHttp.rcmdVideoList(
        freshIdx: page,
        ps: 30,
        desktop: true,
        onSnapshot: snapshot,
      ),
      RcmdSource.web => VideoHttp.rcmdVideoList(
        freshIdx: page,
        ps: 20,
        onSnapshot: snapshot,
      ),
    };
  }

  @override
  bool customHandleResponse(bool isRefresh, Success response) {
    if (!isRefresh || !_usingSnapshot) return false;
    final fresh = response.response as List<dynamic>;
    if (fresh.isEmpty) return true;
    if (scrollController.hasClients &&
        (scrollController.offset > 0 ||
            scrollController.position.isScrollingNotifier.value)) {
      _freshRecommendations.value = fresh;
    } else {
      _usingSnapshot = false;
      loadingState.value = Success(fresh);
    }
    return true;
  }

  void showFreshRecommendations() {
    final fresh = _freshRecommendations.value;
    if (fresh == null) return;
    scrollController.jumpToTop();
    _usingSnapshot = false;
    _freshRecommendations.value = null;
    loadingState.value = Success(fresh);
  }

  @override
  Future<void> onLoadMore() {
    if (_usingSnapshot) return Future.value();
    return super.onLoadMore();
  }

  @override
  Future<void> onReload() {
    _usingSnapshot = false;
    _freshRecommendations.value = null;
    return super.onReload();
  }

  @override
  void handleListResponse(List dataList) {
    if (enableSaveLastData && page == 0) {
      if (loadingState.value case Success(:final response)) {
        if (response != null && response.isNotEmpty) {
          if (savedRcmdTip) {
            lastRefreshAt = dataList.length;
          }
          if (response.length > 200) {
            dataList.addAll(response.take(50));
          } else {
            dataList.addAll(response);
          }
        }
      }
    }
  }

  @override
  Future<void> onRefresh() {
    if (isClosed || isLoading) return Future.value();
    if (hasFreshRecommendations) {
      showFreshRecommendations();
      return Future.value();
    }
    page = 0;
    isEnd = false;
    return queryData();
  }

  void toTopAndRefresh() {
    scrollController.jumpToTop();
    showRefresh();
  }
}
