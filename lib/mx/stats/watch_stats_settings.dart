import 'package:PiliPlus/pages/setting/models/model.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

const watchStatsSettings = [
  NormalModel(
    title: '观影统计',
    subtitle: '查看观影时长、常看分区与时间轴',
    leading: Icon(Icons.query_stats),
    onTap: _openWatchStats,
  ),
  SwitchModel(
    title: '启用本地观影统计',
    subtitle: '仅保存在这台设备上，无痕模式下暂停记录',
    leading: Icon(Icons.history_toggle_off),
    setKey: SettingBoxKey.watchStatsEnabled,
    defaultVal: false,
  ),
];

void _openWatchStats(BuildContext context, VoidCallback refresh) {
  Get.toNamed('/watchStats');
}
