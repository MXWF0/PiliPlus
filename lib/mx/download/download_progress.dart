import 'dart:io' show Platform;

import 'package:PiliPlus/utils/device_utils.dart';
import 'package:PiliPlus/utils/permission_handler.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/services.dart';

class MxDownloadProgress {
  static const _channel = MethodChannel(
    'com.example.piliplus/download_progress',
  );
  (int, int?) _last = (0, null);
  bool _requested = false;

  Future<void> requestPermission() async {
    if (_requested || !Platform.isAndroid || DeviceUtils.sdkInt < 33) return;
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
    if (!Platform.isAndroid || _last == (count, percent)) return;
    _last = (count, percent);
    try {
      await _channel.invokeMethod<void>('update', [count, percent]);
    } on PlatformException catch (error) {
      debugPrint('Download notification: ${error.code}');
    }
  }
}
