import 'dart:io';

import 'package:PiliPlus/models_new/download/bili_download_entry_info.dart';
import 'package:PiliPlus/mx/design/weeko_style.dart';
import 'package:PiliPlus/mx/media/offline_export.dart';
import 'package:PiliPlus/utils/image_utils.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as path;
import 'package:saver_gallery/saver_gallery.dart';

List<WeekoActionItem> offlineExportActionItems(
  BuildContext context,
  BiliDownloadEntryInfo entry,
) {
  if (!OfflineExport.isSupported || !entry.isCompleted) return const [];
  final folder = path.join(entry.entryDirPath, entry.typeTag);
  final audio = File(path.join(folder, PathUtils.audioNameType2));
  if (!audio.existsSync()) return const [];
  final hasVideo = File(path.join(folder, PathUtils.videoNameType2))
      .existsSync();
  return [
    for (final format in OfflineExportFormat.values)
      if (format == .audio || hasVideo)
        WeekoActionItem(
          leading: Icon(
            format == .video ? Icons.movie_outlined : Icons.music_note_outlined,
          ),
          title: format.label,
          subtitle: format == .video ? '原画质和音轨，保存到系统视频库' : '原始音轨，保存到系统音乐库',
          onTap: () {
            final navigator = Navigator.of(context, rootNavigator: true);
            _exportOfflineMedia(navigator, entry, format);
          },
        ),
  ];
}

Future<void> _exportOfflineMedia(
  NavigatorState navigator,
  BiliDownloadEntryInfo entry,
  OfflineExportFormat format,
) async {
  if (!await ImageUtils.checkPermissionDependOnSdkInt() || !navigator.mounted) {
    return;
  }
  final folder = path.join(entry.entryDirPath, entry.typeTag);
  final audio = File(path.join(folder, PathUtils.audioNameType2));
  final video = File(path.join(folder, PathUtils.videoNameType2));
  final work = OfflineExport();
  // -1 means the completed temporary file is being published by MediaStore.
  final progress = ValueNotifier(0.0);
  final dialog = DialogRoute<void>(
    context: navigator.context,
    barrierDismissible: false,
    builder: (_) => PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && progress.value >= 0) work.cancel();
      },
      child: ValueListenableBuilder(
        valueListenable: progress,
        builder: (context, value, _) => WeekoDialog(
          title: Text(value < 0 ? '正在保存' : format.label),
          content: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(value: value < 0 ? null : value),
          ),
          actions: WeekoActionRow(
            onCancel: value >= 0 ? work.cancel : () {},
            cancelLabel: value >= 0 ? '取消导出' : '正在保存…',
          ),
        ),
      ),
    ),
  );
  navigator.push(dialog);
  Directory? temporary;
  var saving = false;
  try {
    temporary = await Directory(tmpDirPath).createTemp('offline-export-');
    final staged = File(path.join(temporary.path, 'media.${format.extension}'));
    final success = await work.run(
      audio: audio,
      video: format == .video ? video : null,
      destination: staged,
      onProgress: (value) => progress.value = value,
    );
    if (!success) {
      SmartDialog.showToast('已取消导出');
      return;
    }
    saving = true;
    progress.value = -1;
    final saved = await SaverGallery.saveFile(
      filePath: staged.path,
      fileName: format.fileName(entry.showTitle, entry.entryDirPath),
      skipIfExists: false,
    );
    if (!saved.isSuccess) throw StateError(saved.errorMessage ?? '媒体库写入失败');
    SmartDialog.showToast(format == .video ? '已导出到系统视频库' : '已导出到系统音乐库');
  } catch (error) {
    debugPrint('Offline media export: $error');
    SmartDialog.showToast(offlineExportErrorMessage(error, saving: saving));
  } finally {
    if (navigator.mounted && dialog.isActive) navigator.removeRoute(dialog);
    dialog.completed.whenComplete(progress.dispose);
    if (temporary != null) {
      // Only remove the files this export owns.
      try {
        await temporary.delete(recursive: true);
      } on PathNotFoundException {
        // The temporary directory has already been removed.
      } on FileSystemException catch (error) {
        debugPrint(
          'Offline export temporary directory cleanup: ${error.osError}',
        );
      }
    }
  }
}
