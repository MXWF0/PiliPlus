import 'dart:async';

import 'package:dio/dio.dart';

typedef DownloadWork = Future<void> Function(CancelToken);

class DownloadTaskPool {
  DownloadTaskPool(
    this._limit, {
    required this.onChanged,
    required this.onError,
  });

  final void Function() onChanged;
  final void Function(int, Object, StackTrace) onError;
  final _scheduled = <int, DownloadWork>{};
  final _active = <int, ({CancelToken token, Future<void> done})>{};
  int _limit;
  bool _allowed = true;

  bool get allowed => _allowed;
  Iterable<int> get active => _active.keys;
  Iterable<int> get scheduled => _scheduled.keys;
  bool contains(int cid) => _scheduled.containsKey(cid);
  bool isRunning(int cid) => _active.containsKey(cid);

  void enqueue(int cid, DownloadWork work) {
    _scheduled.putIfAbsent(cid, () => work);
    _pump();
    onChanged();
  }

  set limit(int value) {
    if (_limit == value) return;
    _limit = value;
    _pump();
    onChanged();
  }

  set allowed(bool value) {
    if (_allowed == value) return;
    _allowed = value;
    if (!value) {
      for (final task in _active.values) {
        task.token.cancel('Wi-Fi required');
      }
    } else {
      _pump();
    }
    onChanged();
  }

  Future<void> remove(int cid) async {
    _scheduled.remove(cid);
    if (_active[cid] case final task?) {
      task.token.cancel('Download paused');
      await task.done;
    } else {
      onChanged();
    }
  }

  void _pump() {
    if (!_allowed) return;
    for (final entry in _scheduled.entries) {
      if (_active.length >= _limit) break;
      if (_active.containsKey(entry.key)) continue;
      final token = CancelToken();
      final done = Future.microtask(() async {
        final cid = entry.key;
        try {
          if (!token.isCancelled) await entry.value(token);
        } catch (error, stack) {
          if (error is! DioException || !CancelToken.isCancel(error)) {
            onError(cid, error, stack);
          }
        } finally {
          _active.remove(cid);
          if (!token.isCancelled && identical(_scheduled[cid], entry.value)) {
            _scheduled.remove(cid);
          }
          _pump();
          onChanged();
        }
      });
      _active[entry.key] = (token: token, done: done);
    }
  }
}
