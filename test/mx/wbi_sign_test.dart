import 'dart:io';
import 'dart:convert';

import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/wbi_sign.dart';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

void main() {
  test('WBI expires at Beijing midnight regardless of device timezone', () {
    final before = DateTime.parse('2026-12-01T15:59:59Z');
    final midnight = DateTime.parse('2026-12-02T00:00:00+08:00');
    expect(WbiSign.isSameDay(before, midnight), isFalse);
    expect(
      WbiSign.isSameDay(
        midnight,
        DateTime.parse('2026-12-02T14:00:00Z').toLocal(),
      ),
      isTrue,
    );
  });

  test('signing an already signed map excludes the old digest', () {
    final params = <String, Object>{'w_rid': 'old', 'foo': "a!'b"};
    WbiSign.encWbi(params, 'salt');
    expect(
      params['w_rid'],
      md5.convert(utf8.encode('foo=ab&wts=${params['wts']}salt')).toString(),
    );
  });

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
              data: {
                'data': {
                  'wbi_img': {
                    'img_url': switch (requests) {
                      1 => 'no-slash',
                      2 => 'https://i.example/${key.substring(0, 26)}.png',
                      _ =>
                        'https://i.example/${key.substring(0, 27)}.png?ignored=/x',
                    },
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
    expect(GStorage.localCache.get(LocalCacheKey.mixinKey), 'previous year');
    expect(await WbiSign.getWbiKeys(), isEmpty);
    final expected = WbiSign.getMixinKey(key.substring(0, 27) + key);
    expect(await WbiSign.getWbiKeys(), expected);
    expect(await WbiSign.getWbiKeys(), expected);
    expect(requests, 3);
  });
}
