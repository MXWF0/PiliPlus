import 'dart:async' show unawaited;
import 'dart:collection';
import 'dart:io' show File;

import 'package:PiliPlus/grpc/bilibili/community/service/dm/v1.pb.dart';
import 'package:PiliPlus/grpc/dm.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/mx/config/config_bus.dart';
import 'package:PiliPlus/mx/player/danmaku_smart_filter.dart';
import 'package:PiliPlus/mx/player/danmaku_variant_rules.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/plugin/pl_player/models/data_source.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/danmaku_utils.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:flutter/foundation.dart' show compute, setEquals;
import 'package:path/path.dart' as path;

class PlDanmakuController {
  PlDanmakuController(
    this._cid,
    this._plPlayerController,
    this._isFileSource,
    this._onFilterChanged,
  ) {
    _settings = _preferences;
    _variants = Pref.danmakuVariantRules.toSet();
    MxConfigBus.instance.revision(.player).addListener(_updateFilters);
  }

  final int _cid;
  final PlPlayerController _plPlayerController;
  final bool _isFileSource;
  final void Function() _onFilterChanged;
  bool _disposed = false;

  late DanmakuFilterSettings _settings;
  late Set<String> _variants;
  DanmakuFilterSettings get _preferences => (
    merge: Pref.mergeDanmaku,
    smart: Pref.danmakuSmartFold,
    featured: Pref.danmakuFeaturedOnly,
  );

  late final _isLogin = Accounts.main.isLogin;

  Map<int, List<DanmakuElem>> _dmSegMap = HashMap();
  final Map<int, List<DanmakuElem>> _sourceSegments = {};
  final Map<int, List<DanmakuElem>> _eligibleSegments = {};
  bool _smartDirty = false;
  bool _smartWorking = false;
  // 已请求的段落标记
  late final Set<int> _requestedSeg = HashSet();

  void dispose() {
    _disposed = true;
    MxConfigBus.instance.revision(.player).removeListener(_updateFilters);
    _dmSegMap.clear();
    _sourceSegments.clear();
    _eligibleSegments.clear();
    _requestedSeg.clear();
  }

  Future<void> queryDanmaku(int segmentIndex) async {
    if (_isFileSource) {
      return;
    }
    if (_requestedSeg.contains(segmentIndex)) {
      return;
    }
    _requestedSeg.add(segmentIndex);
    final res = await DmGrpc.dmSegMobile(
      cid: _cid,
      segmentIndex: segmentIndex + 1,
    );

    if (_disposed) return;
    if (res case Success(:final response)) {
      if (response.state == 1) {
        _plPlayerController.dmState.add(_cid);
      }
      _storeSegment(segmentIndex, response.elems);
    } else {
      _requestedSeg.remove(segmentIndex);
    }
  }

  void _storeSegment(int index, List<DanmakuElem> elems) {
    if (elems.isEmpty) return;
    if (_isLogin) {
      for (final element in elems) {
        element.isSelf = element.midHash == _plPlayerController.midHash;
      }
    }
    _sourceSegments[index] = elems;
    if (_settings.smart) {
      _eligibleSegments[index] = _eligible(elems);
      _queueSmartIndex();
    } else {
      _indexElements(_eligible(elems));
    }
  }

  void _updateFilters() {
    final next = _preferences;
    final variants = Pref.danmakuVariantRules.toSet();
    if (next == _settings && setEquals(variants, _variants)) return;
    _settings = next;
    _variants = variants;
    _rebuildFilter();
    _onFilterChanged();
  }

  void _rebuildFilter() {
    _dmSegMap.clear();
    _eligibleSegments.clear();
    if (_settings.smart) {
      for (final entry in _sourceSegments.entries) {
        _eligibleSegments[entry.key] = _eligible(entry.value);
      }
      _queueSmartIndex();
    } else {
      for (final segment in _sourceSegments.values) {
        _indexElements(_eligible(segment));
      }
    }
  }

  List<DanmakuElem> _eligible(List<DanmakuElem> elems) {
    final filters = _plPlayerController.filters;
    return filters.count == 0 && _variants.isEmpty
        ? elems
        : elems
              .where(
                (e) =>
                    e.isSelf ||
                    (!filters.remove(e) &&
                        !DanmakuVariantRules.matches(e.content, _variants)),
              )
              .toList();
  }

  void _queueSmartIndex() {
    _smartDirty = true;
    if (!_smartWorking) unawaited(_buildSmartIndex());
  }

  Future<void> _buildSmartIndex() async {
    _smartWorking = true;
    try {
      while (!_disposed && _settings.smart && _smartDirty) {
        _smartDirty = false;
        final settings = _settings;
        final index = await compute(
          DanmakuSmartFilter.indexSmart,
          (_eligibleSegments.values.toList(), settings.featured),
        );
        if (!_disposed && _settings == settings) _dmSegMap = index;
      }
    } catch (error, stack) {
      Utils.reportError(error, stack);
    } finally {
      _smartWorking = false;
    }
  }

  void _indexElements(List<DanmakuElem> elems) {
    final folded = _settings.merge
        ? DanmakuSmartFilter.fold(elems, smart: false)
        : elems;
    for (final element in folded) {
      if (_settings.featured && !DanmakuSmartFilter.isFeatured(element)) {
        continue;
      }
      final int pos = element.progress ~/ 100; //每0.1秒存储一次
      (_dmSegMap[pos] ??= []).add(element);
    }
  }

  List<DanmakuElem>? getCurrentDanmaku(int progress) {
    if (_isFileSource) {
      initFileDmIfNeeded();
    } else {
      final int segmentIndex = DmUtils.calcSegment(progress);
      if (!_requestedSeg.contains(segmentIndex)) {
        queryDanmaku(segmentIndex);
        return null;
      }
    }
    return _dmSegMap[progress ~/ 100];
  }

  bool _fileDmLoaded = false;

  void initFileDmIfNeeded() {
    if (_fileDmLoaded) return;
    _fileDmLoaded = true;
    _initFileDm();
  }

  @pragma('vm:notify-debugger-on-exception')
  Future<void> _initFileDm() async {
    try {
      final file = File(
        path.join(
          (_plPlayerController.dataSource as FileSource).dir,
          PathUtils.danmakuName,
        ),
      );
      if (!file.existsSync()) return;
      final bytes = await file.readAsBytes();
      if (_disposed || bytes.isEmpty) return;
      final elem = DmSegMobileReply.fromBuffer(bytes).elems;
      _storeSegment(0, elem);
    } catch (e, s) {
      Utils.reportError(e, s);
    }
  }
}
