import 'package:PiliPlus/mx/design/weeko_style.dart';
import 'package:PiliPlus/mx/dlna/dlna_remote_controller.dart';
import 'package:PiliPlus/pages/setting/widgets/select_dialog.dart';
import 'package:PiliPlus/utils/duration_utils.dart';
import 'package:material_ui/material_ui.dart';

class DlnaRemotePanel extends StatelessWidget {
  const DlnaRemotePanel({super.key, required this.remote});

  final DlnaRemoteController remote;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: remote,
    builder: (context, _) {
      final state = switch (remote.transport) {
        'PLAYING' => '播放中',
        'PAUSED_PLAYBACK' || 'PAUSED_RECORDING' => '已暂停',
        'STOPPED' => '已停止',
        'TRANSITIONING' => '电视正在加载',
        _ => remote.busy ? '正在连接设备' : '等待播放',
      };
      final canControl = !remote.busy && remote.transport != null;
      return WeekoSection(
        title: remote.request.live ? '直播遥控' : '投屏遥控',
        child: Column(
          children: [
            ListTile(
              title: Text(remote.media.title),
              subtitle: Text('${remote.device.info.friendlyName} · $state'),
            ),
            if (remote.error case final error?)
              ListTile(
                title: Text(error),
                trailing: remote.transport == null
                    ? TextButton(
                        onPressed: remote.busy ? null : remote.connect,
                        child: const Text('重试'),
                      )
                    : null,
              ),
            if (remote.canSeek)
              WeekoSliderTile(
                label: '播放进度',
                value: remote.shownPosition.inSeconds.toDouble(),
                valueText:
                    '${DurationUtils.formatDuration(remote.shownPosition.inSeconds)}'
                    ' / ${DurationUtils.formatDuration(remote.duration.inSeconds)}',
                min: 0,
                max: remote.duration.inSeconds.toDouble(),
                allowManualInput: false,
                onChanged: !remote.busy
                    ? (value) =>
                          remote.previewSeek(Duration(seconds: value.round()))
                    : null,
                onChangeEnd: !remote.busy
                    ? (value) => remote.seek(Duration(seconds: value.round()))
                    : null,
              ),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Wrap(
                alignment: .center,
                children: [
                  if (remote.canSeek)
                    TextButton(
                      onPressed: canControl
                          ? () => remote.seek(
                              remote.position - const Duration(seconds: 15),
                            )
                          : null,
                      child: const Text('−15 秒'),
                    ),
                  IconButton(
                    tooltip: remote.playing ? '暂停' : '播放',
                    onPressed: canControl ? remote.playPause : null,
                    icon: Icon(remote.playing ? Icons.pause : Icons.play_arrow),
                  ),
                  if (remote.canSeek)
                    TextButton(
                      onPressed: canControl
                          ? () => remote.seek(
                              remote.position + const Duration(seconds: 15),
                            )
                          : null,
                      child: const Text('+15 秒'),
                    ),
                  IconButton(
                    tooltip: '停止',
                    onPressed: canControl ? remote.stop : null,
                    icon: const Icon(Icons.stop_outlined),
                  ),
                  if (remote.muted case final muted?)
                    IconButton(
                      tooltip: muted ? '取消静音' : '静音',
                      onPressed: canControl ? remote.toggleMute : null,
                      icon: Icon(muted ? Icons.volume_off : Icons.volume_up),
                    ),
                ],
              ),
            ),
            if (remote.shownVolume case final volume?)
              WeekoSliderTile(
                label: '电视音量',
                valueText: '$volume%',
                value: volume.toDouble(),
                min: 0,
                max: 100,
                divisions: 100,
                inputSuffix: '%',
                onChanged: !remote.busy
                    ? (value) => remote.previewVolume(value.round())
                    : null,
                onChangeEnd: !remote.busy
                    ? (value) => remote.setVolume(value.round())
                    : null,
                onReset: !remote.busy
                    ? () => remote.setVolume(remote.initialVolume!)
                    : null,
                resetTooltip: '恢复连接时的电视音量',
              ),
            if (remote.request.resolve != null &&
                remote.request.episodes.length > 1)
              _options(
                context,
                '选集',
                remote.request.episodes,
                remote.episode,
                (id) => remote.changeSource(episode: id),
              ),
            if (remote.request.resolve != null &&
                remote.request.qualities.length > 1)
              _options(
                context,
                '清晰度',
                remote.request.qualities,
                remote.quality,
                (id) => remote.changeSource(quality: id),
              ),
          ],
        ),
      );
    },
  );

  Widget _options(
    BuildContext context,
    String label,
    List<DlnaOption> options,
    int? selected,
    ValueChanged<int> onSelected,
  ) => ListTile(
    title: Text(label),
    subtitle: Text(
      options.where((option) => option.id == selected).firstOrNull?.label ??
          '自动',
    ),
    trailing: const Icon(Icons.chevron_right),
    enabled: !remote.busy,
    onTap: () async {
      final result = await showDialog<int>(
        context: context,
        builder: (_) => SelectDialog<int>(
          title: label,
          value: selected,
          values: [for (final option in options) (option.id, option.label)],
        ),
      );
      if (result != null && result != selected && context.mounted) {
        onSelected(result);
      }
    },
  );
}
