import '../models/output.dart';
import '../models/snapshot.dart';
import '../models/wrapped.dart';
import 'maintenance.dart';
import 'verdict.dart';

/// Releases a [WrappedTitle.workhorse] shipped, at least.
const workhorseReleases = 12;

/// Weeks with a commit a [WrappedTitle.workhorse] needs, at least.
const workhorseWeeks = 40;

/// The commit streak, in days, that makes a [WrappedTitle.marathoner].
const marathonerStreak = 60;

/// Stars a repo needs on January 1, and to gain, before its growth counts
/// toward [WrappedTitle.rocket]: 3 stars becoming 30 isn't a rocket.
const rocketMinStars = 100;

/// The share of ranked repos whose growth earns [WrappedTitle.rocket].
const rocketTopShare = 0.05;

/// Days without a release before January 1 that count as quiet, the same
/// span [maintenance] calls Low activity after.
const comebackQuietDays = 120;

/// Whole weeks of downloads the downloads slide needs.
const downloadsMinWeeks = 8;

/// Shards the reports are spread over: `wrapped/s/00.json` … `ff.json`.
/// One file per project would pass Cloudflare Pages' file limit.
const wrappedShards = 256;

/// The shard holding [id]'s report. A small hash that gives the same answer
/// in the VM and in JavaScript, where integers past 2^53 lose precision.
String wrappedShardOf(String id) {
  var h = 7;
  for (final c in id.codeUnits) {
    h = (h * 31 + c) & 0xFFFF;
  }
  return ((h ^ (h >> 8)) % wrappedShards).toRadixString(16).padLeft(2, '0');
}

/// The stars [raw]'s repo had as its year began: today's count minus what
/// it gained since. Null without a star history.
int? starsAtStart(WrappedRaw raw) {
  final stars = raw.stars, now = raw.starsNow;
  if (stars == null || now == null) return null;
  final gained = stars.gainedBetween(DateTime.utc(raw.year), stars.fetchedDay);
  return gained > now ? 0 : now - gained;
}

/// Stars gained in the year as a share of the stars on January 1. Null
/// below [rocketMinStars] on either side.
double? starGrowthShare(WrappedRaw raw) {
  final start = starsAtStart(raw), stars = raw.stars;
  if (start == null || stars == null || start < rocketMinStars) return null;
  final gained = stars.gainedBetween(DateTime.utc(raw.year), stars.fetchedDay);
  return gained < rocketMinStars ? null : gained / start;
}

/// What a report needs to know about every other project: the ranks by
/// stars and the growth that earns [WrappedTitle.rocket].
///
/// Only repos with a star history of their own are ranked. A repo shared by
/// several packages is left out: its stars belong to none of them alone.
class WrappedCohort {
  const WrappedCohort({this.rank = const {}, this.rankStart = const {}, this.rocketShare});

  /// Rank by stars today, by project id; 1 is the most. Ties share a rank.
  final Map<String, int> rank;

  /// Rank by stars as the year began. Repos with no stars then are absent.
  final Map<String, int> rankStart;

  /// The [starGrowthShare] a repo must reach for [WrappedTitle.rocket];
  /// null when too few repos qualify to call a top 5%.
  final double? rocketShare;

  int get total => rank.length;

  factory WrappedCohort.of(Iterable<WrappedRaw> raws) {
    final now = <String, int>{}, start = <String, int>{};
    final shares = <double>[];
    for (final raw in raws) {
      final began = starsAtStart(raw);
      if (began == null || raw.sharedRepo) continue;
      now[raw.id] = raw.starsNow!;
      if (began > 0) start[raw.id] = began;
      if (starGrowthShare(raw) case final s?) shares.add(s);
    }
    shares.sort();
    return WrappedCohort(
      rank: _ranks(now),
      rankStart: _ranks(start),
      rocketShare: shares.length < 20
          ? null
          : shares[(shares.length * (1 - rocketTopShare)).ceil().clamp(0, shares.length - 1)],
    );
  }

  static Map<String, int> _ranks(Map<String, int> counts) {
    final ids = counts.keys.toList()..sort((a, b) => counts[b]!.compareTo(counts[a]!));
    final out = <String, int>{};
    for (final (i, id) in ids.indexed) {
      out[id] = i > 0 && counts[ids[i - 1]] == counts[id] ? out[ids[i - 1]]! : i + 1;
    }
    return out;
  }
}

/// Builds [raw]'s report as of [through] (by default the day it was frozen,
/// or December 31 once the year is over). [row] is the project today and
/// [verdict] its Doctor verdict today.
///
/// A slide is null when its source is missing or doesn't reach back to
/// January 1; nothing is filled in with zeros.
WrappedReport wrappedReport(
  WrappedRaw raw,
  ProjectRow row, {
  required WrappedCohort cohort,
  VerdictResult? verdict,
  DateTime? through,
}) {
  final jan1 = DateTime.utc(raw.year), dec31 = DateTime.utc(raw.year, 12, 31);
  var last = through ?? raw.frozenDay;
  if (last.isAfter(dec31)) last = dec31;
  final days = last.difference(jan1).inDays + 1;
  final stars = _stars(raw, jan1, days);
  final releases = _releases(raw, jan1, days);
  final commits = _commits(raw, jan1, days);
  final downloads = _downloads(raw, jan1, last);
  final rank = cohort.rank[raw.id];
  return WrappedReport(
    id: raw.id,
    name: row.name,
    year: raw.year,
    through: Snapshot.dayOf(last),
    repo: raw.repo,
    pub: row.pub,
    sharedRepo: raw.sharedRepo,
    stars: stars,
    releases: releases,
    commits: commits,
    downloads: downloads,
    standing: rank == null ? null : StandingSlide(rank: rank, total: cohort.total, rankStart: cohort.rankStart[raw.id]),
    verdict: verdict?.verdict,
    rising: verdict?.rising ?? false,
    title: wrappedTitle(
      raw,
      row,
      cohort: cohort,
      verdict: verdict?.verdict,
      releases: releases,
      commits: commits,
      downloads: downloads,
    ),
  );
}

/// The title [raw]'s year earns. The first matching rule wins:
///
/// 1. No title for [Verdict.atRisk] or [Verdict.replaceNow]: a hard year is
///    told plainly, not dressed up.
/// 2. [WrappedTitle.rocket]: [starGrowthShare] in the top [rocketTopShare]
///    of ranked repos.
/// 3. [WrappedTitle.workhorse]: at least [workhorseReleases] releases and a
///    commit in at least [workhorseWeeks] weeks.
/// 4. [WrappedTitle.marathoner]: a commit streak of [marathonerStreak] days.
/// 5. [WrappedTitle.comeback]: Active today, but on January 1 its last
///    release was over [comebackQuietDays] days old and, where the commit
///    history reaches back three weeks or more, it shows none before then.
/// 6. [WrappedTitle.rock]: [Verdict.stable] with downloads flat or up.
/// 7. [WrappedTitle.newcomer]: first published this year.
/// 8. [WrappedTitle.steady]: [Verdict.healthy].
///
/// Anything else has no title.
WrappedTitle? wrappedTitle(
  WrappedRaw raw,
  ProjectRow row, {
  required WrappedCohort cohort,
  Verdict? verdict,
  ReleasesSlide? releases,
  CommitsSlide? commits,
  DownloadsSlide? downloads,
}) {
  if (verdict == Verdict.atRisk || verdict == Verdict.replaceNow) return null;
  final share = raw.sharedRepo ? null : starGrowthShare(raw);
  if ((share, cohort.rocketShare) case (final s?, final cut?) when s >= cut) return WrappedTitle.rocket;
  // A shared repo's commits are everyone's, so they earn no one a title.
  final own = raw.sharedRepo ? null : commits;
  if ((releases?.count ?? 0) >= workhorseReleases && (own?.activeWeeks ?? 0) >= workhorseWeeks) {
    return WrappedTitle.workhorse;
  }
  if ((own?.longestStreak ?? 0) >= marathonerStreak) return WrappedTitle.marathoner;
  if (row.maintenance == Maintenance.active && _quietInJanuary(raw)) return WrappedTitle.comeback;
  if (verdict == Verdict.stable && (downloads?.change ?? -1) >= 0) return WrappedTitle.rock;
  if (raw.firstPublished?.toUtc().year == raw.year) return WrappedTitle.newcomer;
  if (verdict == Verdict.healthy) return WrappedTitle.steady;
  return null;
}

bool _quietInJanuary(WrappedRaw raw) {
  final jan1 = DateTime.utc(raw.year), before = raw.releasedBefore;
  if (before == null || jan1.difference(before).inDays <= comebackQuietDays) return false;
  final commits = raw.commits;
  if (commits == null || raw.sharedRepo) return true;
  final covered = jan1.difference(commits.startDay).inDays;
  if (covered < 21) return true;
  return !commits.days.take(covered).any((n) => n > 0);
}

StarsSlide? _stars(WrappedRaw raw, DateTime jan1, int days) {
  final stars = raw.stars, start = starsAtStart(raw);
  if (stars == null || start == null) return null;
  final daily = [for (var i = 0; i < days; i++) stars.gainedOn(jan1.add(Duration(days: i)))];
  final (month, monthGained) = _bestMonth(daily, jan1);
  var best = 0;
  for (var i = 1; i < daily.length; i++) {
    if (daily[i] > daily[best]) best = i;
  }
  final any = daily.isNotEmpty && daily[best] > 0;
  return StarsSlide(
    gained: daily.fold(0, (a, b) => a + b),
    start: start,
    daily: daily,
    bestMonth: month,
    bestMonthGained: monthGained,
    bestDay: any ? Snapshot.dayOf(jan1.add(Duration(days: best))) : null,
    bestDayGained: any ? daily[best] : null,
  );
}

ReleasesSlide? _releases(WrappedRaw raw, DateTime jan1, int days) {
  final all = raw.releases;
  if (all == null) return null;
  final majors = raw.majors.toSet();
  final at = <int>[], majorAt = <int>[];
  for (final r in all) {
    final d = r.date.toUtc();
    final i = DateTime.utc(d.year, d.month, d.day).difference(jan1).inDays;
    if (i < 0 || i >= days) continue;
    at.add(i);
    if (majors.contains(r.version)) majorAt.add(i);
  }
  at.sort();
  int? gap;
  for (var i = 1; i < at.length; i++) {
    if (gap == null || at[i] - at[i - 1] > gap) gap = at[i] - at[i - 1];
  }
  return ReleasesSlide(count: at.length, days: at, majors: majorAt..sort(), longestGap: gap);
}

CommitsSlide? _commits(WrappedRaw raw, DateTime jan1, int days) {
  final act = raw.commits;
  if (act == null || act.startDay.isAfter(jan1)) return null;
  final offset = jan1.difference(act.startDay).inDays;
  final daily = [for (var i = 0; i < days; i++) offset + i < act.days.length ? act.days[offset + i] : 0];
  var streak = 0, run = 0, weeks = 0;
  for (final (i, n) in daily.indexed) {
    run = n > 0 ? run + 1 : 0;
    if (run > streak) streak = run;
    if (i % 7 == 0 && daily.skip(i).take(7).any((c) => c > 0)) weeks++;
  }
  final (month, monthCommits) = _bestMonth(daily, jan1);
  return CommitsSlide(
    total: daily.fold(0, (a, b) => a + b),
    daily: daily,
    longestStreak: streak,
    activeWeeks: weeks,
    busiestMonth: month,
    busiestMonthCommits: monthCommits,
  );
}

DownloadsSlide? _downloads(WrappedRaw raw, DateTime jan1, DateTime last) {
  final series = raw.downloads;
  if (series == null) return null;
  final weekly = <int>[];
  DateTime? firstEnd;
  for (final (i, n) in series.counts.indexed) {
    final end = series.weekEnd(i);
    // Whole weeks of the year only: the one ending January 3 is mostly December.
    if (end.difference(jan1).inDays < 6 || end.isAfter(last)) continue;
    firstEnd ??= end;
    weekly.add(n);
  }
  if (firstEnd == null || weekly.length < downloadsMinWeeks) return null;
  return DownloadsSlide(
    weekly: weekly,
    firstEnd: Snapshot.dayOf(firstEnd),
    change: weekly.first == 0 ? null : (weekly.last - weekly.first) / weekly.first,
  );
}

/// The month (1–12) with the highest total in [daily], which starts on
/// [jan1], and that total. Nulls when everything is zero.
(int?, int?) _bestMonth(List<int> daily, DateTime jan1) {
  final sums = List.filled(12, 0);
  for (final (i, n) in daily.indexed) {
    sums[jan1.add(Duration(days: i)).month - 1] += n;
  }
  var best = 0;
  for (var m = 1; m < 12; m++) {
    if (sums[m] > sums[best]) best = m;
  }
  return sums[best] == 0 ? (null, null) : (best + 1, sums[best]);
}

/// One round of a head to head: which side won it, if either.
typedef DuelRound = ({String slide, int? winner});

/// Two reports head to head over the five data slides. A round needs the
/// slide on both sides; a tie or a missing slide has no winner.
///
/// Stars: more gained. Shipping: more releases. Commits: more commits.
/// Downloads: more in the last week. Standing: the better rank today.
class WrappedDuel {
  WrappedDuel(this.a, this.b)
    : rounds = [
        (slide: 'stars', winner: _higher(a.stars?.gained, b.stars?.gained)),
        (slide: 'releases', winner: _higher(a.releases?.count, b.releases?.count)),
        (slide: 'commits', winner: _higher(a.commits?.total, b.commits?.total)),
        (slide: 'downloads', winner: _higher(a.downloads?.last, b.downloads?.last)),
        (slide: 'standing', winner: _higher(b.standing?.rank, a.standing?.rank)),
      ];

  final WrappedReport a, b;
  final List<DuelRound> rounds;

  /// Rounds won by each side.
  (int, int) get score => (rounds.where((r) => r.winner == 0).length, rounds.where((r) => r.winner == 1).length);

  /// 0 or 1 for the side that won [slide], or null.
  int? winner(String slide) => rounds.firstWhere((r) => r.slide == slide).winner;

  static int? _higher(int? x, int? y) => x == null || y == null || x == y ? null : (x > y ? 0 : 1);
}
