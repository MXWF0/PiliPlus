/// Hive keeps enum indices for compatibility with existing settings archives.
List<T> mxNavigationOrder<T extends Enum>(
  Object? stored,
  List<T> values, {
  List<T>? fixedOrder,
}) {
  final selected = <T>{
    if (stored is List)
      for (final index in stored)
        if (index is int && index >= 0 && index < values.length) values[index],
  };
  // Old three-item bottom bars excluded the mall. A new order lists all four.
  if (fixedOrder != null && selected.length != fixedOrder.length) {
    return fixedOrder;
  }
  return selected.isEmpty ? values : selected.toList(growable: false);
}
