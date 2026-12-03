import 'dart:convert';
import 'dart:developer' as developer;

class RecommendationSnapshot {
  static const _version = 1;
  static const _lifetime = Duration(hours: 6);
  static const _itemLimit = 24;

  static String encode(
    String scope,
    Iterable<Map<String, dynamic>> items, {
    required DateTime now,
  }) => jsonEncode({
    'version': _version,
    'scope': scope,
    'at': now.millisecondsSinceEpoch,
    'items': items.take(_itemLimit).toList(),
  });

  static List<Map<String, dynamic>>? decode(
    Object? stored,
    String scope, {
    required DateTime now,
  }) {
    if (stored is! String) return null;
    Object? json;
    try {
      json = jsonDecode(stored);
    } on FormatException catch (error) {
      developer.log('Invalid recommendation snapshot', error: error);
      return null;
    }
    if (json
        case {
          'version': _version,
          'scope': final String owner,
          'at': final int time,
          'items': final List items,
        }
        when owner == scope) {
      final age = now.difference(DateTime.fromMillisecondsSinceEpoch(time));
      if (age.isNegative ||
          age >= _lifetime ||
          items.any((item) => item is! Map<String, dynamic>)) {
        return null;
      }
      return items.cast<Map<String, dynamic>>();
    }
    return null;
  }
}
