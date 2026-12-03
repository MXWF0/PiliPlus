import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:PiliPlus/mx/appearance/main_wallpaper.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

class WallpaperSettings extends StatefulWidget {
  const WallpaperSettings({super.key});

  @override
  State<WallpaperSettings> createState() => _WallpaperSettingsState();
}

class _WallpaperSettingsState extends State<WallpaperSettings> {
  final _wallpaper = MainWallpaper.instance;
  bool _busy = false;
  String? _error;

  Future<void> _change({required bool remove}) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (remove) {
        await _wallpaper.remove();
      } else {
        final file = await FilePicker.pickFile(type: .image);
        if (file == null || !mounted) return;
        final bytes = BytesBuilder(copy: false);
        await for (final chunk in file.readAsByteStream()) {
          if (bytes.length + chunk.length > MainWallpaper.maxInputBytes) {
            throw const FormatException('请选择不超过 24 MB 的图片');
          }
          bytes.add(chunk);
        }
        await _wallpaper.replace(bytes.takeBytes());
      }
    } on FormatException catch (error) {
      _error = error.message;
    } on FileSystemException catch (error) {
      _error = '无法保存背景：${error.osError?.message ?? error.message}';
    } on PlatformException catch (error) {
      _error = '无法选择图片：${error.message ?? error.code}';
    } on Exception catch (error) {
      _error = '无法更改背景：$error';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.of(context);
    final previewWidth =
        (math.min(420.0, math.max(1.0, MediaQuery.sizeOf(context).width - 80)) *
                MediaQuery.devicePixelRatioOf(context))
            .ceil();
    return PopScope(
      canPop: !_busy,
      child: ValueListenableBuilder(
        valueListenable: _wallpaper.selected,
        builder: (context, file, _) => AlertDialog(
          scrollable: true,
          title: const Text('自定义背景'),
          content: Column(
            mainAxisSize: .min,
            crossAxisAlignment: .start,
            spacing: 12,
            children: [
              const Text('用于首页、动态和「我的」'),
              if (file != null)
                ClipRRect(
                  borderRadius: const .all(Radius.circular(12)),
                  child: AspectRatio(
                    aspectRatio: 16 / 9,
                    child: MainWallpaperImage(
                      file: file,
                      cacheWidth: previewWidth,
                      cacheHeight: (previewWidth * 9 / 16).ceil(),
                    ),
                  ),
                ),
              if (_busy) const LinearProgressIndicator(),
              if (_error case final message?)
                Semantics(
                  liveRegion: true,
                  child: Text(message, style: TextStyle(color: colors.error)),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: _busy ? null : () => Navigator.pop(context),
              child: const Text('完成'),
            ),
            if (file != null)
              TextButton(
                onPressed: _busy ? null : () => _change(remove: true),
                child: const Text('恢复默认'),
              ),
            FilledButton(
              onPressed: _busy ? null : () => _change(remove: false),
              child: Text(file == null ? '选择图片' : '更换图片'),
            ),
          ],
        ),
      ),
    );
  }
}
