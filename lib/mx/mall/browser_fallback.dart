import 'package:PiliPlus/pages/mall/navigation.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

bool mallWebViewAvailable({required bool hasWindowsRuntime}) =>
    InAppWebViewPlatform.instance != null &&
    switch (defaultTargetPlatform) {
      .android || .iOS || .macOS => true,
      .windows => hasWindowsRuntime,
      _ => false,
    };

class MallBrowserFallback extends StatelessWidget {
  const MallBrowserFallback({
    super.key,
    required this.uri,
    required this.message,
    this.fallbackUrl,
    this.onBack,
    this.onRetry,
  });

  final Uri uri;
  final String message;
  final Uri? fallbackUrl;
  final VoidCallback? onBack;
  final VoidCallback? onRetry;

  Future<void> _open() async {
    var target = MallNavigation.normalize(uri);
    if (!MallNavigation.isOfficial(target)) {
      final fallback = fallbackUrl;
      final home = Uri.parse(MallDestination.home.url);
      target = fallback == null ? home : MallNavigation.normalize(fallback);
      if (!MallNavigation.isOfficial(target)) target = home;
    }
    try {
      if (await launchUrl(target, mode: LaunchMode.externalApplication)) return;
    } on PlatformException catch (error) {
      debugPrint('Open mall in browser: $error');
    }
    SmartDialog.showToast('无法打开系统浏览器');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      primary: false,
      appBar: AppBar(
        primary: false,
        automaticallyImplyLeading: false,
        leading: onBack == null ? null : BackButton(onPressed: onBack),
        title: Text(MallNavigation.pageKind(uri)?.label ?? '会员购'),
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.shopping_bag_outlined,
                size: 36,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(height: 16),
              Text(message, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _open,
                icon: const Icon(Icons.open_in_browser),
                label: const Text('在系统浏览器打开'),
              ),
              if (onRetry != null)
                TextButton(onPressed: onRetry, child: const Text('重试同步')),
            ],
          ),
        ),
      ),
    );
  }
}
