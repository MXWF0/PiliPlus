import 'dart:async';
import 'dart:io';

import 'package:PiliPlus/mx/display/android_display.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:path_provider/path_provider.dart';

class HdrTestPage extends StatefulWidget {
  const HdrTestPage({super.key});

  @override
  State<HdrTestPage> createState() => _HdrTestPageState();
}

class _HdrTestPageState extends State<HdrTestPage> {
  NativePlayer? _player;
  StreamSubscription<Object?>? _params;
  late final _test = _start();

  Future<(VideoController, Map<String, dynamic>)> _start() async {
    final capabilities = await AndroidDisplay.capabilities();
    final asset = await rootBundle.load('assets/mx/hdr-pq-test.mp4');
    final temp = await getTemporaryDirectory();
    final file = await File('${temp.path}/mx-hdr-pq-test.mp4').writeAsBytes(
      asset.buffer.asUint8List(asset.offsetInBytes, asset.lengthInBytes),
    );
    if (!mounted) throw StateError('HDR test closed');
    final native = await Player.create();
    if (!mounted) {
      await native.dispose();
      throw StateError('HDR test closed');
    }
    _player = native;
    AndroidPlaybackDisplay.applyColor(native, decoded: false);
    final output = await VideoController.create(native);
    if (!mounted) throw StateError('HDR test closed');
    _params = native.stream.videoParams.listen((_) {
      AndroidPlaybackDisplay.updateWindowColor(native);
      if (mounted) setState(() {});
    });
    await native.setPlaylistMode(.single);
    await native.open(Media(file.path));
    return (output, capabilities);
  }

  @override
  void dispose() {
    unawaited(_params?.cancel());
    unawaited(_player?.dispose());
    AndroidDisplay.colorMode('default');
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('HDR 测试')),
    body: FutureBuilder(
      future: _test,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(child: Text('测试视频无法打开\n${snapshot.error}'));
        }
        if (snapshot.data case (final output, final capabilities)) {
          final formats = (capabilities['hdrTypes'] as List)
              .map((value) {
                return switch (value) {
                  1 => 'Dolby Vision',
                  2 => 'HDR10',
                  3 => 'HLG',
                  4 => 'HDR10+',
                  _ => '类型 $value',
                };
              })
              .join('、');
          final player = _player!;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text('屏幕报告的 HDR 格式：${formats.isEmpty ? '无' : formats}'),
              Text('当前预设：${Pref.hdrPreset.label}'),
              Text('解码传递函数：${player.getProperty('video-params/gamma')}'),
              const SizedBox(height: 16),
              AspectRatio(
                aspectRatio: 16 / 9,
                child: FittedBox(child: SimpleVideo(controller: output)),
              ),
              const SizedBox(height: 12),
              const Text(
                'BT.2020 / PQ / 10 bit。上排从左至右为约 100、400、1000、4000 nit 的信号等级，下排为灰阶渐变。实际亮度由屏幕和色调映射决定。',
              ),
            ],
          );
        }
        return const Center(child: CircularProgressIndicator());
      },
    ),
  );
}
