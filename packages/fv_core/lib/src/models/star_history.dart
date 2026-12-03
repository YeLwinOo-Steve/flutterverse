import '../json.dart';
import 'snapshot.dart';

/// A repo's stars gained per day, from GitHub's star history
/// (`/repos/{owner}/{repo}/stargazers/history`).
///
/// GitHub counts today's stargazers by the day they starred, so someone who
/// starred and later unstarred is in no day. That makes the days add up to
/// the current star count, and lets [countOn] work backwards from it.
class StarHistory {
  const StarHistory({required this.start, required this.days, required this.fetched});

  /// The Sunday the first week starts on, `YYYY-MM-DD`.
  final String start;

  /// Stars gained per day from [start], whole weeks of seven. Days after
  /// [fetched] are zero.
  final List<int> days;

  /// When GitHub was asked, `YYYY-MM-DD`.
  final String fetched;

  DateTime get startDay => DateTime.parse('${start}T00:00:00Z');
  DateTime get fetchedDay => DateTime.parse('${fetched}T00:00:00Z');

  /// The day [days] index [i] stands for.
  DateTime dayAt(int i) => startDay.add(Duration(days: i));

  /// Stars gained on the UTC day of [day]; zero outside the history.
  int gainedOn(DateTime day) {
    final i = _index(day);
    return i < 0 || i >= days.length ? 0 : days[i];
  }

  /// Stars gained from the UTC day of [from] to the day of [to], both
  /// included. Days outside the history count as zero.
  int gainedBetween(DateTime from, DateTime to) {
    final lo = _index(from).clamp(0, days.length), hi = (_index(to) + 1).clamp(0, days.length);
    var sum = 0;
    for (var i = lo; i < hi; i++) {
      sum += days[i];
    }
    return sum;
  }

  /// The star count at the end of the UTC day of [day], given [current]
  /// stars on [fetched]: [current] minus everything gained after [day].
  /// Null when [day] is before [start], which the history can't see past.
  int? countOn(DateTime day, {required int current}) {
    final i = _index(day);
    if (i < -1) return null;
    var after = 0;
    for (var j = (i + 1).clamp(0, days.length); j < days.length; j++) {
      after += days[j];
    }
    return current - after;
  }

  int _index(DateTime day) {
    final t = day.toUtc();
    return DateTime.utc(t.year, t.month, t.day).difference(startDay).inDays;
  }

  /// Parses GitHub's weeks, each
  /// `{"week": <unix seconds of its Sunday>, "total": n, "days": [7 counts]}`,
  /// in any order (GitHub sends the newest first, 30 to a page). Weeks before
  /// the one holding [since] are dropped. Null when it isn't that shape, is
  /// empty, or has a week missing in the middle.
  static StarHistory? fromGithub(Object? json, DateTime now, {DateTime? since}) {
    if (json is! List<Object?> || json.isEmpty) return null;
    final weeks = <int, List<int>>{};
    for (final w in json) {
      if (w is! Json) return null;
      final week = asInt(w['week']), d = w['days'];
      if (week == null || d is! List<Object?> || d.length != 7) return null;
      weeks[week] = [for (final n in d) asInt(n) ?? 0];
    }
    const weekSeconds = 7 * 24 * 60 * 60;
    final from = since == null ? null : since.toUtc().millisecondsSinceEpoch ~/ 1000 - weekSeconds;
    final keys = [
      for (final k in weeks.keys)
        if (from == null || k > from) k,
    ]..sort();
    if (keys.isEmpty) return null;
    for (var i = 1; i < keys.length; i++) {
      if (keys[i] - keys[i - 1] != weekSeconds) return null;
    }
    return StarHistory(
      start: Snapshot.dayOf(DateTime.fromMillisecondsSinceEpoch(keys.first * 1000, isUtc: true)),
      days: [for (final k in keys) ...weeks[k]!],
      fetched: Snapshot.dayOf(now),
    );
  }

  factory StarHistory.fromJson(Json json) => StarHistory(
    start: json['start'] as String,
    days: asIntsOrNull(json['days']) ?? const [],
    fetched: json['fetched'] as String,
  );

  Json toJson() => {'start': start, 'days': days, 'fetched': fetched};
}
