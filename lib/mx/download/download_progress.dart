import 'dart:async' show unawaited;
import 'dart:io' show Platform;

import 'package:PiliPlus/utils/device_utils.dart';
import 'package:PiliPlus/utils/permission_handler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

class MxDownloadProgress {
  MxDownloadProgress({bool? isAndroid})
    : _isAndroid = isAndroid ?? Platform.isAndroid {
    if (_isAndroid) {
      _channel.setMethodCallHandler((call) async {
        if (call.method == 'invalidated') {
          _invalidate();
        } else {
          throw MissingPluginException(call.method);
        }
      });
      _lifecycle = AppLifecycleListener(
        onResume: () {
          if (_desired.$1 > 0) {
            _invalidate();
            unawaited(update(_desired.$1, _desired.$2));
          }
        },
      );
    }
  }

  static const _channel = MethodChannel(
    'com.example.piliplus/download_progress',
  );
  final bool _isAndroid;
  late final AppLifecycleListener _lifecycle;
  (int, int?) _desired = (0, null);
  (int, int?)? _last = (0, null);
  var _revision = 0;
  var _updating = false;
  bool _requested = false;

  Future<void> requestPermission() async {
    if (_requested || !_isAndroid || DeviceUtils.sdkInt < 33) return;
    _requested = true;
    try {
      if (await Permission.notification.status == PermissionStatus.denied) {
        await Permission.notification.request();
      }
    } on PlatformException catch (error) {
      debugPrint('Download notification permission: ${error.code}');
    }
  }

  Future<void> update(int count, int? percent) async {
    if (!_isAndroid) return;
    _desired = (count, percent);
    if (_updating) return;
    _updating = true;
    try {
      while (_last != _desired) {
        final request = _desired;
        final (count, percent) = request;
        final revision = _revision;
        try {
          final accepted = await _channel.invokeMethod<bool>('update', [
            count,
            percent,
          ]);
          if (accepted == true && revision == _revision) _last = request;
        } on PlatformException catch (error) {
          debugPrint('Download notification: ${error.code}');
        }
        if (_desired == request) break;
      }
    } finally {
      _updating = false;
    }
  }

  void _invalidate() {
    _last = null;
    _revision++;
  }

  void dispose() {
    if (!_isAndroid) return;
    _lifecycle.dispose();
    _channel.setMethodCallHandler(null);
  }
}
