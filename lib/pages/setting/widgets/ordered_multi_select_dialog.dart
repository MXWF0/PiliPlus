import 'package:PiliPlus/mx/design/weeko_style.dart';
import 'package:PiliPlus/pages/setting/widgets/checkbox_num_list_tile.dart';
import 'package:collection/collection.dart';
import 'package:material_ui/material_ui.dart';

class OrderedMultiSelectDialog<T> extends StatefulWidget {
  final Iterable<T> initValues;
  final Widget title;
  final Map<T, String> values;

  const OrderedMultiSelectDialog({
    super.key,
    required this.initValues,
    required this.values,
    required this.title,
  });

  @override
  State<OrderedMultiSelectDialog<T>> createState() =>
      _OrderedMultiSelectDialogState<T>();
}

class _OrderedMultiSelectDialogState<T>
    extends State<OrderedMultiSelectDialog<T>> {
  late Map<T, int> _tempValues;

  @override
  void initState() {
    super.initState();
    _tempValues = {for (final (i, j) in widget.initValues.indexed) j: i + 1};
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return WeekoDialog(
      title: widget.title,
      contentPadding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      content: WeekoCard(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: widget.values.entries.map((i) {
              return Builder(
                builder: (context) {
                  return OrderedCheckboxListTile(
                    dense: true,
                    value: _tempValues[i.key],
                    title: Text(
                      i.value,
                      style: theme.textTheme.titleMedium!,
                    ),
                    onChanged: (value) {
                      if (value == null) {
                        _tempValues[i.key] = _tempValues.length + 1;
                        (context as Element).markNeedsBuild();
                      } else {
                        final pos = _tempValues.remove(i.key)!;
                        if (pos == _tempValues.length + 1) {
                          (context as Element).markNeedsBuild();
                        } else {
                          _tempValues.updateAll(
                            (key, value) => value > pos ? value - 1 : value,
                          );
                          setState(() {});
                        }
                      }
                    },
                  );
                },
              );
            }).toList(),
          ),
        ),
      ),
      actions: WeekoActionRow(
        onCancel: () => Navigator.of(context).pop(),
        onConfirm: () {
          assert(_tempValues.values.isSorted(Comparable.compare));
          Navigator.of(context).pop(_tempValues.keys.toList());
        },
      ),
    );
  }
}
