import 'dart:typed_data';

import 'package:PiliPlus/grpc/bilibili/community/service/dm/v1.pb.dart';
import 'package:PiliPlus/mx/config/config_bus.dart';
import 'package:PiliPlus/mx/player/danmaku_smart_filter.dart';
import 'package:PiliPlus/pages/setting/widgets/switch_item.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test(
    'isolated index folds punctuation across segments and preserves weight',
    () async {
      final anchor = DanmakuElem(content: '???', progress: 359000, weight: 9);
      final liked = DanmakuElem(
        content: '？？？',
        progress: 362000,
        weight: 1,
        likeCount: Int64(90),
      );
      final tied = DanmakuElem(
        content: '? ? ?',
        progress: 363000,
        weight: 9,
        likeCount: Int64(2),
      );
      final index = await compute(
        DanmakuSmartFilter.indexSmart,
        (
          [
            [anchor],
            [liked, tied],
          ],
          true,
        ),
      );
      final folded = index.values.single.single;
      expect(folded.progress, 359000);
      expect(folded.weight, 9);
      expect(folded.likeCount, Int64(2));
      expect(folded.count, 3);
    },
  );
  test('normalizes width, punctuation and common repeated interjections', () {
    expect(DanmakuSmartFilter.normalize('　Ｈｅｌｌｏ， world！？ '), 'helloworld');
    expect(DanmakuSmartFilter.normalize('哈哈哈哈！'), '哈哈');
    expect(DanmakuSmartFilter.normalize('２３３３３３'), '2333');
    expect(DanmakuSmartFilter.normalize('草草草'), '草');
    expect(DanmakuSmartFilter.normalize('草草了事'), '草草了事');
  });

  test(
    'smart windows retain the earliest cue, count and unmodified source',
    () {
      final first = DanmakuElem(content: '哈哈', progress: 358000, mode: 1);
      final strong = DanmakuElem(
        content: '哈哈哈哈！',
        progress: 362000,
        mode: 1,
        weight: 9,
        count: 2,
      );
      final next = DanmakuElem(content: '哈哈', progress: 366000, mode: 1);
      final self = DanmakuElem(
        content: '哈哈',
        progress: 363000,
        mode: 1,
        isSelf: true,
      );
      final input = [next, strong, self, first];
      final smart = DanmakuSmartFilter.fold(input, smart: true);
      expect(smart.map((e) => e.progress), [358000, 363000, 366000]);
      expect(smart.first.count, 3);
      expect(smart.first.weight, 9);
      expect(smart[1], same(self));
      expect(first.count, 0);
      expect(strong.count, 2);
      final legacy = DanmakuSmartFilter.fold(input, smart: false);
      expect(legacy.first.progress, 366000);
      expect(legacy.first.count, 2);
    },
  );

  test('featured keeps votes and styles, including otherwise unremarkable self posts', () {
    bool check(DanmakuElem element) => DanmakuSmartFilter.isFeatured(element);
    expect(check(DanmakuElem(content: '哈哈哈')), isFalse);
    expect(check(DanmakuElem(content: '路过', isSelf: true)), isTrue);
    expect(check(DanmakuElem(content: '路过', weight: 8)), isTrue);
    expect(check(DanmakuElem(content: '注意', likeCount: Int64(7))), isTrue);
    expect(check(DanmakuElem(content: '共识', count: 3)), isTrue);
    expect(check(DanmakuElem(content: '彩色', color: 0xffcc22)), isTrue);
    expect(
      check(DanmakuElem(content: '会员', colorful: .VipGradualColor)),
      isTrue,
    );
    expect(check(DanmakuElem(content: '高级', mode: 7)), isTrue);
    expect(check(DanmakuElem(content: '字幕里提到的这座铁路大桥建成于上世纪初')), isTrue);
  });

  testWidgets(
    'featured switch publishes settings on the current player domain',
    (tester) async {
      GStorage.setting = await Hive.openBox('danmaku', bytes: Uint8List(0));
      addTearDown(Hive.close);
      final player = MxConfigBus.instance.revision(.player);
      final before = player.value;
      await tester.pumpWidget(
        MaterialApp(
          builder: (_, child) => MxConfigScope(child: child!),
          home: const Scaffold(
            body: SetSwitchItem(
              title: '精选弹幕',
              setKey: SettingBoxKey.danmakuFeaturedOnly,
            ),
          ),
        ),
      );
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(Pref.danmakuFeaturedOnly, isTrue);
      expect(player.value, before + 1);
    },
  );
}
