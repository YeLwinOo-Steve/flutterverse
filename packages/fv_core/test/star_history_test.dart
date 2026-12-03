import 'package:fv_core/fv_core.dart';
import 'package:test/test.dart';

void main() {
  final now = DateTime.utc(2026, 1, 14, 3);
  Map<String, Object?> week(DateTime sunday, List<int> days) => {
    'week': sunday.millisecondsSinceEpoch ~/ 1000,
    'days': days,
    'total': days.fold<int>(0, (a, b) => a + b),
  };
  // Newest first, as GitHub sends them.
  final github = [
    week(DateTime.utc(2026, 1, 11), [2, 0, 1, 0, 0, 0, 0]),
    week(DateTime.utc(2026, 1, 4), [0, 0, 5, 0, 0, 0, 1]),
    week(DateTime.utc(2025, 12, 28), [1, 1, 1, 1, 3, 0, 0]),
    week(DateTime.utc(2025, 12, 21), [9, 9, 9, 9, 9, 9, 9]),
  ];

  test('orders GitHub weeks oldest first and drops those before since', () {
    final h = StarHistory.fromGithub(github, now, since: DateTime.utc(2026))!;
    expect(h.start, '2025-12-28');
    expect(h.days, hasLength(21));
    expect(h.dayAt(4), DateTime.utc(2026));
    expect(h.fetched, '2026-01-14');
    expect(StarHistory.fromGithub(github, now)!.start, '2025-12-21', reason: 'everything without since');
  });

  test('sums days by UTC date, with zero outside the history', () {
    final h = StarHistory.fromGithub(github, now, since: DateTime.utc(2026))!;
    expect(h.gainedOn(DateTime.utc(2026, 1, 1, 23, 59)), 3);
    expect(h.gainedOn(DateTime.utc(2025, 6)), 0);
    expect(h.gainedOn(DateTime.utc(2027)), 0);
    expect(h.gainedBetween(DateTime.utc(2026), DateTime.utc(2026, 1, 6)), 8);
    expect(h.gainedBetween(DateTime.utc(2020), DateTime.utc(2030)), 16);
    expect(h.gainedBetween(DateTime.utc(2026, 2), DateTime.utc(2026, 1)), 0);
  });

  test('countOn works back from the current count', () {
    final h = StarHistory.fromGithub(github, now, since: DateTime.utc(2026))!;
    expect(h.countOn(DateTime.utc(2026, 1, 14), current: 100), 100);
    expect(h.countOn(DateTime.utc(2025, 12, 31), current: 100), 88);
    expect(h.countOn(DateTime.utc(2025, 12, 27), current: 100), 84, reason: 'the day before the first one');
    expect(h.countOn(DateTime.utc(2025, 12, 26), current: 100), isNull, reason: 'earlier gains are unknown');
  });

  test('is null for anything but whole, consecutive weeks', () {
    expect(StarHistory.fromGithub(const <Object?>[], now), isNull);
    expect(StarHistory.fromGithub({'message': 'Not Found'}, now), isNull);
    expect(
      StarHistory.fromGithub([
        week(DateTime.utc(2026, 1, 4), [1, 2]),
      ], now),
      isNull,
    );
    expect(StarHistory.fromGithub([github[0], github[2]], now), isNull, reason: 'a week is missing between them');
    expect(StarHistory.fromGithub(github, now, since: DateTime.utc(2026, 6)), isNull, reason: 'nothing since June');
  });

  test('round-trips through JSON', () {
    final h = StarHistory.fromGithub(github, now)!;
    final back = StarHistory.fromJson(h.toJson());
    expect(back.toJson(), h.toJson());
    expect(back.days, hasLength(28));
  });
}
