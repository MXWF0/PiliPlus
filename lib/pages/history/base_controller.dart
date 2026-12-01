import 'package:PiliPlus/common/widgets/dialog/dialog.dart';
import 'package:PiliPlus/http/user.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/accounts/account.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class HistoryBaseController extends GetxController {
  RxBool pauseStatus = false.obs;

  RxBool enableMultiSelect = false.obs;
  RxInt checkedCount = 0.obs;

  Account get account => Accounts.history;

  // 清空观看历史
  void onClearHistory(BuildContext context, VoidCallback onSuccess) {
    showConfirmDialog(
      context: context,
      title: const Text('清空历史记录'),
      content: const Text('确定清空全部观看历史记录吗？此操作不可撤销。'),
      confirmLabel: '确认清空',
      destructive: true,
      onConfirm: () async {
        SmartDialog.showLoading(msg: '请求中');
        final res = await UserHttp.clearHistory(account: account);
        SmartDialog.dismiss();
        if (res.isSuccess) {
          SmartDialog.showToast('清空观看历史');
          onSuccess();
        } else {
          res.toast();
        }
      },
    );
  }

  // 暂停观看历史
  void onPauseHistory(BuildContext context) {
    final pauseStatus = !this.pauseStatus.value;
    showConfirmDialog(
      context: context,
      title: Text(pauseStatus ? '暂停观看历史' : '恢复观看历史'),
      content: Text(pauseStatus ? '确定要暂停记录观看历史吗？' : '确定要恢复记录观看历史吗？'),
      confirmLabel: pauseStatus ? '确认暂停' : '确认恢复',
      onConfirm: () async {
        SmartDialog.showLoading(msg: '请求中');
        final res = await UserHttp.pauseHistory(
          pauseStatus,
          account: account,
        );
        SmartDialog.dismiss();
        if (res.isSuccess) {
          SmartDialog.showToast(pauseStatus ? '暂停观看历史' : '恢复观看历史');
          this.pauseStatus.value = pauseStatus;
          GStorage.localCache.put(
            LocalCacheKey.historyPause,
            pauseStatus,
          );
        } else {
          res.toast();
        }
      },
    );
  }
}
