import 'dart:async';
import 'dart:io';

import 'package:PiliPlus/mx/media/live_fragments.dart';
import 'package:PiliPlus/mx/media/offline_export.dart';
import 'package:PiliPlus/utils/image_utils.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:saver_gallery/saver_gallery.dart';

class LiveClipButton extends StatefulWidget {
  const LiveClipButton({
    super.key,
    required this.isPlaying,
    required this.source,
    this.prepareRecording,
  });

  final bool Function() isPlaying;
  final Uri? Function() source;
  @visibleForTesting
  final Future<LiveFragmentRecording?> Function(Uri)? prepareRecording;

  @override
  State<LiveClipButton> createState() => _LiveClipButtonState();
}

class _LiveClipButtonState extends State<LiveClipButton> {
  LiveFragmentRecording? _recording;
  Timer? _limit;
  OfflineExport? _export;
  bool _starting = false;
  bool _finishing = false;

  @override
  void dispose() {
    _limit?.cancel();
    unawaited(_export?.cancel());
    if (_recording case final recording?) {
      recording.stop();
      final directory = recording.file.parent;
      unawaited(
        recording.completion.then<void>(
          (_) => _remove(directory),
          onError: (Object error, StackTrace _) {
            debugPrint('Live clip cancelled: $error');
            return _remove(directory);
          },
        ),
      );
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!OfflineExport.isSupported && widget.prepareRecording == null) {
      return const SizedBox.shrink();
    }
    final recording = _recording != null;
    return IconButton(
      tooltip: recording ? '停止录制并导出' : '录制直播片段（最多 30 秒）',
      onPressed: _starting || _finishing
          ? null
          : recording
          ? _finish
          : _start,
      icon: Icon(
        recording ? Icons.stop_circle_outlined : Icons.fiber_manual_record,
        size: 18,
        color: recording ? Colors.redAccent : Colors.white,
      ),
    );
  }

  Future<void> _start() async {
    if (!widget.isPlaying()) {
      SmartDialog.showToast('请先播放直播');
      return;
    }
    final source = widget.source();
    if (source == null) {
      SmartDialog.showToast('当前直播没有可录制的分片线路');
      return;
    }
    setState(() => _starting = true);
    Directory? directory;
    try {
      final LiveFragmentRecording? recording;
      if (widget.prepareRecording case final prepare?) {
        recording = await prepare(source);
        directory = recording?.file.parent;
        if (recording != null && !mounted) {
          recording.stop();
          await recording.completion;
        }
      } else {
        if (!await ImageUtils.checkPermissionDependOnSdkInt() || !mounted) {
          return;
        }
        directory = await (await getTemporaryDirectory()).createTemp(
          'mx-live-',
        );
        if (!mounted) return;
        final file = File.fromUri(directory.uri.resolve('stream.mp4'));
        recording = LiveFragmentRecording(file, source);
      }
      if (recording == null || !mounted) return;
      _recording = recording;
      directory = null; // The recording now owns the temporary directory.
      _limit = Timer(const Duration(seconds: 30), _finish);
      SmartDialog.showToast('已开始录制直播片段');
      unawaited(
        recording.completion.then<void>(
          (_) => _finish(),
          onError: (Object _, StackTrace _) => _finish(),
        ),
      );
    } on FileSystemException catch (error) {
      debugPrint('Live clip start: $error');
      if (mounted) SmartDialog.showToast('无法创建直播录制文件');
    } finally {
      if (directory != null) await _remove(directory);
      if (mounted) setState(() => _starting = false);
    }
  }

  Future<void> _finish() async {
    final recording = _recording;
    if (recording == null || _finishing || !mounted) return;
    final directory = recording.file.parent;
    final export = _export = OfflineExport();
    setState(() {
      _recording = null;
      _finishing = true;
    });
    _limit?.cancel();
    recording.stop();
    try {
      if (!await recording.completion) {
        if (mounted) SmartDialog.showToast('录制时间太短，未收到完整视频分片');
        return;
      }
      if (!mounted) return;
      final mp4 = File.fromUri(directory.uri.resolve('clip.mp4'));
      final ok = await export.run(
        audio: recording.file,
        video: recording.file,
        destination: mp4,
        onProgress: (_) {},
      );
      if (!ok || !mounted) return;
      final result = await SaverGallery.saveFile(
        filePath: mp4.path,
        fileName: '直播片段-${DateTime.now().millisecondsSinceEpoch}.mp4',
        skipIfExists: false,
      );
      if (!result.isSuccess) throw StateError(result.errorMessage ?? '媒体库写入失败');
      if (mounted) SmartDialog.showToast('已导出直播片段到系统视频库');
    } catch (error) {
      debugPrint('Live clip export: $error');
      if (mounted) SmartDialog.showToast('直播片段导出失败');
    } finally {
      await _remove(directory);
      _export = null;
      if (mounted) setState(() => _finishing = false);
    }
  }

  static Future<void> _remove(Directory directory) async {
    try {
      await directory.delete(recursive: true);
    } on FileSystemException catch (error) {
      debugPrint('Live clip temporary directory: ${error.osError}');
    }
  }
}
