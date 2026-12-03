import 'dart:math' as math;

/// The shapes the story's pictures are built from, worked out from a
/// report's daily and weekly numbers. Pure, so the slides only lay out
/// what these return.

/// [daily] counts (from January 1 of [year]) summed into twelve months.
/// Months [daily] doesn't reach are zero.
List<int> monthSums(List<int> daily, int year) {
  final sums = List.filled(12, 0);
  final start = DateTime.utc(year);
  for (var i = 0; i < daily.length; i++) {
    final day = start.add(Duration(days: i));
    if (day.year != year) break;
    sums[day.month - 1] += daily[i];
  }
  return sums;
}

/// How many blocks each column of a block chart gets, with the tallest at
/// [rows]. Any value above zero gets at least one block, so a quiet month
/// still shows it wasn't empty.
List<int> blockColumns(List<int> values, {int rows = 8}) {
  final top = values.fold(0, math.max);
  if (top <= 0) return List.filled(values.length, 0);
  return [for (final v in values) v <= 0 ? 0 : math.max(1, (v * rows / top).round())];
}

/// Each value as a share (0–1) of the largest; all zero when nothing is
/// above zero.
List<double> shares(List<int> values) {
  final top = values.fold(0, math.max);
  return [for (final v in values) top <= 0 || v <= 0 ? 0 : v / top];
}

/// A heat level 0–4 for each of [daily]: 0 for nothing, then quartiles of
/// the busy days, so one huge day doesn't flatten the rest.
List<int> heatLevels(List<int> daily) {
  final busy = [
    for (final v in daily)
      if (v > 0) v,
  ]..sort();
  if (busy.isEmpty) return List.filled(daily.length, 0);
  int level(int v) {
    if (v <= 0) return 0;
    final rank = busy.lastIndexOf(v) + 1;
    return (rank * 4 / busy.length).ceil().clamp(1, 4);
  }

  return [for (final v in daily) level(v)];
}

/// The weekday (0 = Sunday) that January 1 of [year] falls on: how far down
/// the first column of a year grid starts.
int firstWeekday(int year) => DateTime.utc(year).weekday % 7;

/// [values] thinned to at most [max] by keeping the largest of each run, so
/// a year of weekly bars fits a narrow screen without losing its peak.
List<int> thin(List<int> values, int max) {
  if (values.length <= max) return values;
  final size = (values.length / max).ceil();
  return [
    for (var i = 0; i < values.length; i += size) values.sublist(i, math.min(i + size, values.length)).reduce(math.max),
  ];
}

/// Where a rank sits on a ladder from first (0) to last (1).
double ladderSpot(int rank, int total) => total <= 1 ? 0 : ((rank - 1) / (total - 1)).clamp(0.0, 1.0);
