import 'dart:convert';

import 'package:uuid/uuid.dart';
import 'package:webdav_client/webdav_client.dart';

Future<void> replaceWebDavBackup(
  Client client,
  String path,
  String data,
) async {
  final temporary = '$path.${const Uuid().v4()}.tmp';
  try {
    await client.write(temporary, utf8.encode(data));
    await client.rename(temporary, path, true);
  } catch (error) {
    try {
      await client.remove(temporary);
    } catch (cleanupError) {
      throw StateError('$error（临时备份清理失败：$cleanupError）');
    }
    rethrow;
  }
}
