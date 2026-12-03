import 'package:PiliPlus/mx/feeds/recommendation_snapshot.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime.utc(2026, 12, 2);
  const scope = '1:1:app';

  test('snapshots preserve card fields and cap the number of prior items', () {
    final items = [
      for (var index = 0; index < 31; index++)
        {
          'title': 'card $index',
          'player_args': {'cid': index},
        },
    ];
    final encoded = RecommendationSnapshot.encode(scope, items, now: now);
    final decoded = RecommendationSnapshot.decode(encoded, scope, now: now);
    expect(decoded, items.take(24).toList());
  });

  test('a snapshot can only be shown for its own account and source', () {
    final encoded = RecommendationSnapshot.encode(
      scope,
      [
        {'title': 'private feed card'},
      ],
      now: now,
    );
    expect(RecommendationSnapshot.decode(encoded, '2:1:app', now: now), isNull);
    expect(RecommendationSnapshot.decode(encoded, '1:2:app', now: now), isNull);
    expect(RecommendationSnapshot.decode(encoded, '1:1:web', now: now), isNull);
  });

  test('expired, future-dated and malformed snapshots are ignored', () {
    final encoded = RecommendationSnapshot.encode(scope, [], now: now);
    expect(
      RecommendationSnapshot.decode(
        encoded,
        scope,
        now: now.add(const Duration(hours: 6)),
      ),
      isNull,
    );
    expect(
      RecommendationSnapshot.decode(
        encoded,
        scope,
        now: now.subtract(const Duration(seconds: 1)),
      ),
      isNull,
    );
    expect(RecommendationSnapshot.decode('{broken', scope, now: now), isNull);
  });
}
