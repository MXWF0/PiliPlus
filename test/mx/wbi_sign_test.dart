import 'dart:io';

import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/wbi_sign.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

void main() {
  test('same day last month expires, and a failed request does not poison the retry', () async {
    final dir = await Directory.systemTemp.createTemp('mx-wbi-');
    addTearDown(() async {
      await Hive.close();
      await dir.delete(recursive: true);
    });
    Hive.init(dir.path);
    GStorage.localCache = await Hive.openBox('localCache');
    GStorage.setting = await Hive.openBox('setting');
    final now = DateTime.now();
    final old = DateTime(now.year - 1, now.month, now.day);
    await GStorage.localCache.putAll({
      LocalCacheKey.timeStamp: old.millisecondsSinceEpoch,
      LocalCacheKey.mixinKey: 'previous year',
    });
    expect(
      WbiSign.isSameDay(DateTime(2026, 10, 12), DateTime(2026, 11, 12)),
      isFalse,
    );
    var requests = 0;
    const key = '0123456789abcdef0123456789abcdef';
    Request();
    Request.dio.interceptors.insert(
      0,
      InterceptorsWrapper(
        onRequest: (options, handler) {
          requests++;
          handler.resolve(
            Response(
              requestOptions: options,
              data: requests == 1
                  ? {'message': 'try again'}
                  : {
                      'data': {
                        'wbi_img': {
                          'img_url': 'https://i.example/$key.png',
                          'sub_url': 'https://i.example/$key.png',
                        },
                      },
                    },
            ),
          );
        },
      ),
    );
    final failed = WbiSign.getWbiKeys();
    expect(identical(WbiSign.getWbiKeys(), failed), isTrue);
    expect(await failed, isEmpty);
    final expected = WbiSign.getMixinKey(key + key);
    expect(await WbiSign.getWbiKeys(), expected);
    expect(await WbiSign.getWbiKeys(), expected);
    expect(requests, 2);
  });
}
