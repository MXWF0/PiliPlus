import 'dart:io';

import 'package:PiliPlus/utils/device_utils.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';

enum OfflineExportFormat {
  video('mp4', '导出无损 MP4'),
  audio('m4a', '提取无损 M4A');

  const OfflineExportFormat(this.extension, this.label);
  final String extension;
  final String label;

  String fileName(String title, String entryPath) {
    final safe = title
        .replaceAll(RegExp(r'[\x00-\x1f\x7f]'), '')
        .replaceAll(RegExp(r'[\\/:*?"<>|]'), '_')
        .replaceFirst(RegExp(r'^[.\s]+'), '')
        .trimRight();
    final name = safe.isEmpty
        ? '离线媒体'
        : String.fromCharCodes(safe.runes.take(48));
    return '$name-${entryPath.hashCode.toUnsigned(32)}.$extension';
  }
}

String offlineExportErrorMessage(Object error, {required bool saving}) {
  if (saving) return '无法保存到系统媒体库，请检查可用空间后重试';
  return switch (error) {
    PlatformException(code: 'offline_export_cache') => '离线缓存缺失或损坏，请重新下载后再导出',
    PlatformException(code: 'offline_export_format') => '此设备暂不支持无损封装该媒体格式',
    PlatformException(code: 'offline_export_av1') =>
      '此设备无法将 AV1 无损封装为 MP4。请缓存 H.264 或 HEVC 版本后重试',
    PlatformException(code: 'offline_export_flac') =>
      '此设备无法无损封装 Hi-Res FLAC 音轨。请缓存 AAC 音轨后重试',
    PlatformException(code: 'offline_export_write') ||
    FileSystemException() => '无法写入导出文件，请检查可用空间后重试',
    _ => '导出未完成，请重试',
  };
}

class OfflineExport {
  static final _progress = <String, void Function(double)>{};
  static final _channel =
      const MethodChannel('com.example.piliplus/offline_export')
        ..setMethodCallHandler((call) async {
          if (call.method == 'progress') {
            final [id as String, fraction as double] = call.arguments as List;
            _progress[id]?.call(fraction);
          }
        });

  final _id = const Uuid().v4();
  bool _running = false;
  bool _cancelled = false;

  static bool get isSupported => Platform.isAndroid && DeviceUtils.sdkInt >= 28;

  Future<void> cancel() async {
    _cancelled = true;
    if (_running) await _channel.invokeMethod<void>('cancel', _id);
  }

  Future<bool> run({
    required File audio,
    File? video,
    required File destination,
    required void Function(double) onProgress,
  }) async {
    if (_cancelled) return false;
    final staging = File('${destination.path}.$_id.part');
    _running = true;
    _progress[_id] = (fraction) {
      if (!_cancelled) onProgress(fraction);
    };
    try {
      final success = await _channel.invokeMethod<bool>('export', {
        'id': _id,
        'audio': audio.absolute.path,
        'video': video?.absolute.path,
        'output': staging.absolute.path,
      });
      if (success != true || _cancelled) return false;
      await staging.rename(destination.path);
      onProgress(1);
      return true;
    } finally {
      _running = false;
      _progress.remove(_id);
      try {
        await staging.delete();
      } on PathNotFoundException {
        // Native export may be cancelled before creating a file.
      } on FileSystemException catch (error) {
        debugPrint('Offline export staging cleanup: ${error.osError}');
      }
    }
  }
}
