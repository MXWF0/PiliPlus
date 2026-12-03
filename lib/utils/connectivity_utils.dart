import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:connectivity_plus/connectivity_plus.dart';

abstract final class ConnectivityUtils {
  static bool _hasWifi(List<ConnectivityResult> results) =>
      results.contains(ConnectivityResult.wifi);

  static Future<bool> get connectedToWifi async =>
      _hasWifi(await Connectivity().checkConnectivity());

  static Stream<bool> get wifiChanges =>
      Connectivity().onConnectivityChanged.map(_hasWifi).distinct();

  static Future<bool> get isWiFi async {
    try {
      return PlatformUtils.isMobile && await connectedToWifi;
    } catch (_) {
      return true;
    }
  }
}
