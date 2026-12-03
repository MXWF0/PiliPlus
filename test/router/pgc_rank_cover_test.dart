import 'dart:convert';
import 'dart:io';

import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/common/widgets/motion/cover_motion.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/models_new/pgc/pgc_rank/pgc_rank_item_model.dart';
import 'package:PiliPlus/pages/rank/zone/widget/pgc_rank_item.dart';
import 'package:PiliPlus/router/layered_page_transition.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:dio/dio.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('zone poster flies into the resolved PGC episode', (
    tester,
  ) async {
    final dir = await tester.runAsync(() async {
      final dir = await Directory.systemTemp.createTemp('pgc-rank-cover-');
      Hive.init(dir.path);
      GStorage.setting = await Hive.openBox('setting');
      GStorage.video = await Hive.openBox('video');
      GStorage.localCache = await Hive.openBox('localCache');
      await GStorage.setting.put(SettingBoxKey.coverPageTransition, true);
      return dir;
    });
    Request();
    Request.dio.interceptors.clear();
    Request.dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) => handler.resolve(
          Response(
            requestOptions: options,
            data: {
              'code': 0,
              'result': {
                'season_id': 41,
                'episodes': [
                  {
                    'bvid': 'BV17x411w7KC',
                    'cid': 5,
                    'id': 42,
                    'ep_id': 42,
                    'dimension': {'width': 1920, 'height': 1080},
                  },
                ],
              },
            },
          ),
        ),
      ),
    );
    LayeredPageTransitions.install();
    final item = PgcRankItemModel.fromJson({
      'title': '分区番剧',
      'cover': '',
      'url': 'https://www.bilibili.com/bangumi/play/ss41',
      'stat': {'view': 1, 'follow': 1},
    });
    await tester.pumpWidget(
      GetMaterialApp(
        builder: FlutterSmartDialog.init(),
        navigatorObservers: [
          FlutterSmartDialog.observer,
          MaterialApp.createMaterialHeroController(),
        ],
        getPages: [
          GetPage(
            name: '/',
            page: () => Scaffold(
              body: Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: 400,
                  height: 120,
                  child: PgcRankItem(item: item),
                ),
              ),
            ),
          ),
          GetPage(
            name: '/videoV',
            page: () => Scaffold(
              body: CoverHandoff(data: Get.arguments['coverTransition']),
            ),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
    final image = MemoryImage(
      base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAACklEQVR4nGMAAQAABQABDQottAAAAABJRU5ErkJggg==',
      ),
    );
    tester.widget<NetworkImgLayer>(find.byType(NetworkImgLayer)).onImageReady!(
      image,
    );
    await tester.tap(find.text('分区番剧'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 100));
    expect(Get.arguments['epId'], 42);
    expect(Get.arguments['cid'], 5);
    expect(
      (Get.arguments['coverTransition'] as CoverTransitionData).image,
      same(image),
    );
    expect(find.byType(CoverVisual, skipOffstage: false), findsNWidgets(2));
    await tester.pumpAndSettle();
    Get.back<void>();
    await tester.pumpAndSettle();
    expect(find.byType(PgcRankItem), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    Get.reset();
    Request.dio.interceptors.clear();
    await tester.runAsync(() async {
      await Hive.close();
      await dir!.delete(recursive: true);
    });
  });
}
