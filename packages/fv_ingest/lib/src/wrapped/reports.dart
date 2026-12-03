import 'package:fv_core/fv_core.dart';

import '../writers/json_writer.dart';
import '../writers/wrapped_store.dart';

/// What [writeWrapped] wrote.
class WrappedOutput {
  const WrappedOutput({required this.reports, required this.pages, required this.titles, required this.slides});

  /// Projects with at least one slide.
  final int reports;

  /// Projects marked for a pre-rendered page.
  final int pages;

  /// How many projects earned each title; `none` for no title.
  final Map<String, int> titles;

  /// How many projects have each data slide.
  final Map<String, int> slides;
}

/// Turns the frozen years in [store] into what the site reads:
/// `wrapped/index.json` and the report shards `wrapped/s/<shard>.json`.
///
/// It needs no network, so the daily job can run it: the frozen data stays
/// put, while each project's verdict and name follow today's [index].
/// The [pages] projects with the most stars and a full story are marked for
/// a pre-rendered page; the rest are read in the browser.
WrappedOutput writeWrapped({
  required IndexFile index,
  required DiscontinuedFile discontinued,
  required WrappedStore store,
  required JsonWriter writer,
  required DateTime now,
  required int year,
  int pages = 1000,
  void Function(String)? log,
}) {
  final raws = <String, WrappedRaw>{
    for (final row in index.projects)
      if (store.read(row.id) case final raw? when raw.year == year) row.id: raw,
  };
  final cohort = WrappedCohort.of(raws.values);
  final reports = <WrappedReport>[];
  final stars = <String, int>{};
  for (final row in index.projects) {
    final raw = raws[row.id];
    if (raw == null) continue;
    final name = row.pub;
    final verdict = name == null
        ? null
        : verdictOf(row, now: now, discontinued: discontinued.contains(name), replacedBy: discontinued.packages[name]);
    final report = wrappedReport(raw, row, cohort: cohort, verdict: verdict);
    if (report.dataSlides == 0) continue;
    reports.add(report);
    stars[row.id] = row.shownStars ?? 0;
  }

  final ranked = [
    for (final r in reports)
      if (!r.thin) r.id,
  ]..sort((a, b) => stars[b]!.compareTo(stars[a]!));
  final paged = ranked.take(pages).toSet();

  final shards = <String, Map<String, WrappedReport>>{};
  for (final r in reports) {
    shards.putIfAbsent(wrappedShardOf(r.id), () => {})[r.id] = r;
  }
  for (final MapEntry(key: shard, value: byId) in shards.entries) {
    writer.write('wrapped/s/$shard.json', WrappedShard(byId).toJson());
  }
  writer.prune('wrapped/s', {for (final s in shards.keys) '$s.json'});
  final through = reports.isEmpty
      ? '$year-01-01'
      : reports.map((r) => r.through).reduce((a, b) => a.compareTo(b) > 0 ? a : b);
  writer.write(
    'wrapped/index.json',
    WrappedIndex(
      year: year,
      through: through,
      entries: [
        for (final r in reports) WrappedEntry(id: r.id, name: r.name, title: r.title, page: paged.contains(r.id)),
      ],
    ).toJson(),
  );

  final titles = <String, int>{};
  for (final r in reports) {
    titles.update(r.title?.name ?? 'none', (n) => n + 1, ifAbsent: () => 1);
  }
  final slides = {
    'stars': reports.where((r) => r.stars != null).length,
    'releases': reports.where((r) => r.releases != null).length,
    'commits': reports.where((r) => r.commits != null).length,
    'downloads': reports.where((r) => r.downloads != null).length,
    'standing': reports.where((r) => r.standing != null).length,
  };
  log?.call('Wrapped $year: ${reports.length} reports in ${shards.length} shards, ${paged.length} with a page');
  log?.call('Titles: ${_counts(titles, reports.length)}');
  log?.call('Slides: ${_counts(slides, reports.length)}');
  return WrappedOutput(reports: reports.length, pages: paged.length, titles: titles, slides: slides);
}

/// `rocket 120 (4%), steady 900 (30%)`, largest first.
String _counts(Map<String, int> counts, int total) {
  final keys = counts.keys.toList()..sort((a, b) => counts[b]!.compareTo(counts[a]!));
  return [
    for (final k in keys) '$k ${counts[k]} (${total == 0 ? 0 : (counts[k]! * 100 / total).round()}%)',
  ].join(', ');
}
