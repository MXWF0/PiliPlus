import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/pages/common/common_list_controller.dart';
import 'package:PiliPlus/pages/mine/controller.dart';
import 'package:flutter_test/flutter_test.dart';

class _MinePages extends CommonListController<List<int>, int>
    with MineRefreshMixin<List<int>, int> {
  @override
  int itemKey(int item) => item;

  @override
  Future<LoadingState<List<int>>> customGetData() async => Success(
    switch (page) {
      1 => [1, 1, 2],
      2 => [2, 3, 3],
      _ => [],
    },
  );
}

void main() {
  test(
    'mine pages deduplicate within and across pages and reset on refresh',
    () async {
      final controller = _MinePages();
      addTearDown(controller.onClose);
      await controller.queryData();
      expect(controller.loadingState.value.data, [1, 2]);
      await controller.onLoadMore();
      expect(controller.loadingState.value.data, [1, 2, 3]);
      await controller.onRefresh(isManual: false);
      expect(controller.loadingState.value.data, [1, 2]);
    },
  );
}
