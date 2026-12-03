import 'dart:convert';
import 'dart:developer' as developer;

import 'package:dio/dio.dart';
import 'package:uuid/uuid.dart';
import 'package:webdav_client/webdav_client.dart';

Future<void> replaceWebDavBackup(
  Client client,
  String path,
  String data,
) async {
  final temporary = '$path.${const Uuid().v4()}.tmp';
  var uploaded = false;
  try {
    await client.write(temporary, utf8.encode(data));
    uploaded = true;
    await client.rename(temporary, path, true);
  } catch (error) {
    // A lost response can follow a PUT the server has already received.
    final uploadUncertain =
        error is DioException &&
        error.requestOptions.method == 'PUT' &&
        (error.type == .sendTimeout ||
            error.type == .receiveTimeout ||
            error.type == .connectionError ||
            (error.response?.statusCode ?? 0) >= 500);
    if (uploaded || uploadUncertain) {
      try {
        await client.remove(temporary);
      } catch (cleanupError, stack) {
        developer.log(
          '无法清理 WebDAV 临时备份',
          name: 'PiliPlus.WebDAV',
          error: cleanupError,
          stackTrace: stack,
        );
      }
    }
    rethrow;
  }
}
