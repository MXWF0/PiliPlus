import 'package:PiliPlus/mx/config/default_settings.dart';
import 'package:PiliPlus/plugin/pl_player/models/bottom_control_type.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';

enum FullscreenQuickAction {
  rotateLeft('向左旋转'),
  rotateRight('向右旋转'),
  flipX('左右翻转'),
  flipY('上下翻转'),
  listen('听视频'),
  background('后台播放');

  const FullscreenQuickAction(this.label);
  final String label;

  bool supported({required bool desktop}) => switch (this) {
    .rotateLeft || .rotateRight => desktop,
    .background => !desktop,
    _ => true,
  };
}

const fullscreenLeftControls = [
  BottomControlType.playOrPause,
  BottomControlType.time,
  BottomControlType.pre,
  BottomControlType.next,
];

const fullscreenRightControls = [
  BottomControlType.sendDanmaku,
  BottomControlType.dmChart,
  BottomControlType.superResolution,
  BottomControlType.viewPoints,
  BottomControlType.episode,
  BottomControlType.fit,
  BottomControlType.aiTranslate,
  BottomControlType.subtitle,
  BottomControlType.speed,
  BottomControlType.qa,
  BottomControlType.fullscreen,
];

extension FullscreenBottomLabel on BottomControlType {
  String get label => switch (this) {
    .playOrPause => '播放 / 暂停',
    .time => '播放时间',
    .pre => '上一集',
    .next => '下一集',
    .episode => '选集',
    .fit => '画面比例',
    .subtitle => '字幕',
    .speed => '倍速',
    .fullscreen => '退出全屏',
    .viewPoints => '分段信息',
    .superResolution => '超分辨率',
    .dmChart => '高能进度条',
    .qa => '画质',
    .aiTranslate => 'AI 同传',
    .sendDanmaku => '发弹幕',
  };
}

class FullscreenPanelConfig<T extends Enum> {
  FullscreenPanelConfig.decode(List<T> defaults, Object? value) {
    final names = {for (final type in defaults) type.name: type};
    if (value is Map) {
      for (final entry in value.entries) {
        final type = names[entry.key];
        final visible = entry.value;
        if (type != null && visible is bool) _entries[type] = visible;
      }
    }
    for (final type in defaults) {
      _entries.putIfAbsent(type, () => true);
    }
  }

  static FullscreenPanelConfig<BottomControlType> get bottom =>
      FullscreenPanelConfig.decode(
        [...fullscreenLeftControls, ...fullscreenRightControls],
        Pref.fullscreenBottomControls ??
            defaultSettings['setting'][SettingBoxKey.fullscreenBottomControls],
      );

  static FullscreenPanelConfig<FullscreenQuickAction> get quick =>
      FullscreenPanelConfig.decode(
        FullscreenQuickAction.values,
        Pref.fullscreenQuickActions ??
            defaultSettings['setting'][SettingBoxKey.fullscreenQuickActions],
      );

  final _entries = <T, bool>{};

  List<T> order(Iterable<T> group) =>
      _entries.keys.where(group.contains).toList();

  Iterable<T> visible(Iterable<T> group) =>
      _entries.keys.where((type) => _entries[type]! && group.contains(type));

  bool isVisible(T type) => _entries[type]!;

  void setVisible(T type, bool value) => _entries[type] = value;

  void swap(T first, T second) {
    final sorted = _entries.keys.toList();
    final firstIndex = sorted.indexOf(first);
    final secondIndex = sorted.indexOf(second);
    sorted[firstIndex] = second;
    sorted[secondIndex] = first;
    final reordered = {for (final type in sorted) type: _entries[type]!};
    _entries
      ..clear()
      ..addAll(reordered);
  }

  Map<String, bool> encode() => {
    for (final entry in _entries.entries) entry.key.name: entry.value,
  };
}
