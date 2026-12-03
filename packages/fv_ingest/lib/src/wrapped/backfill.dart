import 'package:fv_core/fv_core.dart';

import '../http_util.dart';
import '../sources/github_graphql.dart';
import '../sources/pub_dev.dart';
import '../writers/wrapped_store.dart';

/// What [runBackfill] did.
class BackfillResult {
  const BackfillResult({
    required this.projects,
    required this.starsFetched,
    required this.starsLeft,
    required this.releasesFetched,
    required this.warnings,
  });

  final int projects;

  /// Repos whose star history was fetched this run.
  final int starsFetched;

  /// Repos still without one: run again to pick them up.
  final int starsLeft;
  final int releasesFetched;
  final List<String> warnings;
}

/// Freezes every tracked project's [year] into [store], in three passes so
/// a run that stops halfway loses nothing:
///
/// 1. No network: copies each repo's commit [activity] and each package's
///    weekly [downloads], joined onto what an earlier run froze, because
///    both sources only keep 52 weeks.
/// 2. pub.dev: the versions each package published.
/// 3. GitHub: each repo's stars per day, two calls a repo. It stops when
///    the hourly REST limit runs low or after [starLimit] repos.
///
/// Passes 2 and 3 skip what is already stored unless [refresh] is set, so
/// running it again continues where the last run stopped.
Future<BackfillResult> runBackfill({
  required IndexFile index,
  required WeeklySeries? Function(String id) downloads,
  required Map<String, CommitActivity> activity,
  required WrappedStore store,
  required PubDevClient? pub,
  required GithubClient? github,
  required DateTime now,
  required int year,
  bool refresh = false,
  int concurrency = 4,
  int? starLimit,
  void Function(String)? log,
}) async {
  final warnings = <String>[];
  void warn(String m) {
    warnings.add(m);
    log?.call('WARN $m');
  }

  final today = Snapshot.dayOf(now);
  final raws = <String, WrappedRaw>{};
  for (final row in index.projects) {
    final old = store.read(row.id);
    final commits = activity[row.repo?.toLowerCase()];
    final weekly = downloads(row.id);
    final raw = WrappedRaw(
      id: row.id,
      year: year,
      frozen: today,
      repo: row.repo,
      sharedRepo: row.sharedRepo,
      starsNow: old?.starsNow,
      stars: old?.stars,
      commits: commits == null ? old?.commits : extendActivity(commits, old?.commits),
      downloads: weekly?.extendedBy(old?.downloads) ?? old?.downloads,
      releases: old?.releases,
      majors: old?.majors ?? const [],
      firstPublished: old?.firstPublished,
      releasedBefore: old?.releasedBefore,
    );
    raws[row.id] = raw;
    store.write(raw);
  }
  log?.call('Froze commits and downloads for ${raws.length} projects');

  var releasesFetched = 0;
  if (pub != null) {
    final due = [
      for (final row in index.projects)
        if (row.pub != null && (refresh || raws[row.id]!.releases == null)) row,
    ];
    await mapPool(due, concurrency, (row) async {
      try {
        final all = await pub.releases(row.pub!);
        if (all == null) return;
        final majors = {for (final r in majorReleases(all)) r.version};
        final inYear = [
          for (final r in all)
            if (r.date.toUtc().year == year) r,
        ];
        final raw = raws[row.id]!.copyWith(
          releases: inYear,
          majors: [
            for (final r in inYear)
              if (majors.contains(r.version)) r.version,
          ],
          firstPublished: all.firstOrNull?.date,
          releasedBefore: all.where((r) => r.date.toUtc().year < year).lastOrNull?.date,
        );
        raws[row.id] = raw;
        store.write(raw);
        releasesFetched++;
      } on Object catch (e) {
        warn('pub.dev: releases for ${row.pub}: $e');
      }
    });
    log?.call('pub.dev: releases for $releasesFetched of ${due.length} packages');
  }

  // One history serves every project in a repo.
  final byRepo = <String, List<ProjectRow>>{};
  for (final row in index.projects) {
    if (row.repo case final repo?) byRepo.putIfAbsent(repo.toLowerCase(), () => []).add(row);
  }
  bool missing(String repo) => byRepo[repo]!.any((row) => raws[row.id]!.stars == null);
  var starsFetched = 0;
  if (github != null) {
    final due = [
      for (final repo in byRepo.keys)
        if (refresh || missing(repo)) repo,
    ];
    var lowOnCalls = false;
    await mapPool(starLimit == null ? due : due.take(starLimit), concurrency, (repo) async {
      if (lowOnCalls) return;
      final rows = byRepo[repo]!;
      try {
        final reply = await github.starHistory(rows.first.repo!, since: DateTime.utc(year), now: now);
        if (reply.remaining case final left? when left < 200) lowOnCalls = true;
        final history = reply.history;
        if (history == null) return;
        for (final row in rows) {
          final raw = raws[row.id]!.copyWith(stars: history, starsNow: row.shownStars);
          raws[row.id] = raw;
          store.write(raw);
        }
        starsFetched++;
      } on Object catch (e) {
        warn('GitHub: star history for $repo: $e');
      }
    });
    if (lowOnCalls) warn('GitHub: REST rate limit low, stopped fetching star history early');
  }
  final left = byRepo.keys.where(missing).length;
  log?.call('GitHub: star history for $starsFetched repos; $left still without one');

  int have(bool Function(WrappedRaw) test) => raws.values.where(test).length;
  log?.call(
    'Coverage of ${raws.length} projects: stars ${have((r) => r.stars != null)}, '
    'commits ${have((r) => r.commits != null)}, downloads ${have((r) => r.downloads != null)}, '
    'releases ${have((r) => r.releases != null)}',
  );
  return BackfillResult(
    projects: raws.length,
    starsFetched: starsFetched,
    starsLeft: left,
    releasesFetched: releasesFetched,
    warnings: warnings,
  );
}
