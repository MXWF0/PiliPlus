import 'package:PiliPlus/http/login.dart';
import 'package:PiliPlus/pages/setting/widgets/multi_select_dialog.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/accounts/account.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

Future<LoginAccount?> _logoutWrapper(LoginAccount account) async {
  try {
    final res = await LoginHttp.logout(account);
    return res.isSuccess ? account : null;
  } catch (e, s) {
    Utils.reportError(e, s);
    return null;
  }
}

Future<void> showSettingLogoutDialog(BuildContext context) async {
  final theme = Theme.of(context);
  final result = await showDialog<Set<LoginAccount>>(
    context: context,
    builder: (context) => MultiSelectDialog<LoginAccount>(
      title: '选择要登出的账号uid',
      initValues: const Iterable.empty(),
      values: {
        for (final i in Accounts.account.values) i: i.mid.toString(),
      },
    ),
  );
  if (!context.mounted || result == null || result.isEmpty) return;

  showDialog(
    context: context,
    builder: (context) {
      return AlertDialog(
        title: const Text('提示'),
        content: Text(
          "确认要退出以下账号登录吗\n\n${result.map((i) => i.mid).join('\n')}",
        ),
        actions: [
          TextButton(
            onPressed: Get.back,
            child: Text(
              '点错了',
              style: TextStyle(color: theme.colorScheme.outline),
            ),
          ),
          TextButton(
            onPressed: () {
              Get.back();
              Accounts.deleteAll(result);
            },
            child: Text(
              '仅登出',
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
          TextButton(
            onPressed: () async {
              SmartDialog.showLoading();
              final res = await Future.wait(result.map(_logoutWrapper));
              SmartDialog.dismiss();
              final logoutAccounts = res.nonNulls.toSet();
              if (logoutAccounts.isEmpty) {
                SmartDialog.showToast('所选账号均退出登录失败');
              } else {
                Get.back();
                Accounts.deleteAll(logoutAccounts);
                if (logoutAccounts.length != result.length) {
                  result.removeWhere(logoutAccounts.contains);
                  SmartDialog.showToast(
                    '账号 ${result.map((i) => i.mid).join(",")} 退出登录失败',
                  );
                }
              }
            },
            child: const Text('确认'),
          ),
        ],
      );
    },
  );
}
