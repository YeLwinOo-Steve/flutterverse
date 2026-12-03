import '../json.dart';
import '../metrics/verdict.dart';
import 'activity.dart';
import 'pub_stats.dart';
import 'star_history.dart';

/// Weekly download counts, oldest first, with the day the last week ends.
class WeeklySeries {
  const WeeklySeries({required this.end, required this.counts});

  /// The last day of the last week, `YYYY-MM-DD`.
  final String end;
  final List<int> counts;

  DateTime get endDay => DateTime.parse('${end}T00:00:00Z');

  /// The last day of week [i].
  DateTime weekEnd(int i) => endDay.subtract(Duration(days: 7 * (counts.length - 1 - i)));

  /// This series with the weeks of [old] that end before its first one put
  /// in front, so a year survives pub.dev's 52-week window moving on. [old]
  /// is ignored when its weeks don't line up or leave a gap.
  WeeklySeries extendedBy(WeeklySeries? old) {
    if (old == null || counts.isEmpty) return this;
    final shift = endDay.difference(old.endDay).inDays;
    if (shift <= 0 || shift % 7 != 0) return this;
    final keep = old.counts.length - (counts.length - shift ~/ 7);
    if (keep <= 0 || keep > old.counts.length) return this;
    return WeeklySeries(end: end, counts: [...old.counts.take(keep), ...counts]);
  }

  factory WeeklySeries.fromJson(Json json) =>
      WeeklySeries(end: json['end'] as String, counts: asIntsOrNull(json['counts']) ?? const []);

  Json toJson() => {'end': end, 'counts': counts};
}

/// [fresh] with the days of [old] before its first one put in front, so a
/// year survives GitHub's 52-week window moving on. [old] is ignored when
/// the two don't overlap: the days between them would be unknown, not zero.
CommitActivity extendActivity(CommitActivity fresh, CommitActivity? old) {
  if (old == null) return fresh;
  final shift = fresh.startDay.difference(old.startDay).inDays;
  final known = old.fetchedDay.difference(old.startDay).inDays + 1;
  if (shift <= 0 || shift % 7 != 0 || shift > known) return fresh;
  return CommitActivity(start: old.start, days: [...old.days.take(shift), ...fresh.days], fetched: fresh.fetched);
}

/// `history/wrapped-<year>/<id>.json`: one project's raw year, frozen before
/// the sources' rolling windows move past January. Every part is null when
/// its source had nothing or failed, never a made-up zero.
class WrappedRaw {
  const WrappedRaw({
    required this.id,
    required this.year,
    required this.frozen,
    this.repo,
    this.sharedRepo = false,
    this.starsNow,
    this.stars,
    this.commits,
    this.downloads,
    this.releases,
    this.majors = const [],
    this.firstPublished,
    this.releasedBefore,
  });

  final String id;
  final int year;

  /// When the copy was last made, `YYYY-MM-DD`.
  final String frozen;

  /// `owner/name`, which [stars] and [commits] are for.
  final String? repo;

  /// The repo holds other tracked packages too, so its stars and commits
  /// aren't this project's alone.
  final bool sharedRepo;

  /// The repo's star count when [stars] was fetched.
  final int? starsNow;
  final StarHistory? stars;
  final CommitActivity? commits;
  final WeeklySeries? downloads;

  /// Versions published on pub.dev in [year], oldest first. Null for an
  /// unpublished project or when pub.dev couldn't be read.
  final List<Release>? releases;

  /// The [releases] that were the first stable release of a new major.
  final List<String> majors;
  final DateTime? firstPublished;

  /// The last release before [year] began, for the state on January 1.
  final DateTime? releasedBefore;

  DateTime get frozenDay => DateTime.parse('${frozen}T00:00:00Z');

  WrappedRaw copyWith({
    String? frozen,
    int? starsNow,
    StarHistory? stars,
    List<Release>? releases,
    List<String>? majors,
    DateTime? firstPublished,
    DateTime? releasedBefore,
  }) => WrappedRaw(
    id: id,
    year: year,
    frozen: frozen ?? this.frozen,
    repo: repo,
    sharedRepo: sharedRepo,
    starsNow: starsNow ?? this.starsNow,
    stars: stars ?? this.stars,
    commits: commits,
    downloads: downloads,
    releases: releases ?? this.releases,
    majors: majors ?? this.majors,
    firstPublished: firstPublished ?? this.firstPublished,
    releasedBefore: releasedBefore ?? this.releasedBefore,
  );

  factory WrappedRaw.fromJson(Json json) => WrappedRaw(
    id: json['id'] as String,
    year: asInt(json['year'])!,
    frozen: json['frozen'] as String,
    repo: json['repo'] as String?,
    sharedRepo: json['sharedRepo'] as bool? ?? false,
    starsNow: asInt(json['starsNow']),
    stars: json['stars'] == null ? null : StarHistory.fromJson(json['stars'] as Json),
    commits: json['commits'] == null ? null : CommitActivity.fromJson(json['commits'] as Json),
    downloads: json['downloads'] == null ? null : WeeklySeries.fromJson(json['downloads'] as Json),
    releases: asListOrNull(json['releases'], Release.fromJson),
    majors: asStrings(json['majors']),
    firstPublished: asDate(json['firstPublished']),
    releasedBefore: asDate(json['releasedBefore']),
  );

  Json toJson() => compact({
    'id': id,
    'year': year,
    'frozen': frozen,
    'repo': repo,
    'sharedRepo': sharedRepo ? true : null,
    'starsNow': starsNow,
    'stars': stars?.toJson(),
    'commits': commits?.toJson(),
    'downloads': downloads?.toJson(),
    'releases': releases == null ? null : [for (final r in releases!) r.toJson()],
    'majors': majors.isEmpty ? null : majors,
    'firstPublished': isoDate(firstPublished),
    'releasedBefore': isoDate(releasedBefore),
  });
}

/// The title a package's year earns, shown on the last slide and the card.
enum WrappedTitle {
  rocket('Rocket', 'Stars grew faster than 95% of tracked projects'),
  workhorse('Workhorse', 'Shipped all year, week after week'),
  marathoner('Marathoner', 'Committed every day for two months or more'),
  comeback('Comeback', 'Quiet in January, active again today'),
  rock('Rock', 'Finished, stable and still relied on'),
  newcomer('Newcomer', 'First published this year'),
  steady('Steady', 'Healthy from January to December');

  const WrappedTitle(this.label, this.blurb);
  final String label;

  /// Why the title was given, in plain words.
  final String blurb;

  static WrappedTitle? parse(String? s) => s == null ? null : WrappedTitle.values.byName(s);
}

/// The stars slide: what the repo gained over the year.
class StarsSlide {
  const StarsSlide({
    required this.gained,
    required this.start,
    required this.daily,
    this.bestMonth,
    this.bestMonthGained,
    this.bestDay,
    this.bestDayGained,
  });

  /// Stars gained from January 1 through the report's last day.
  final int gained;

  /// The star count as the year began.
  final int start;

  /// Stars gained on each day from January 1.
  final List<int> daily;

  /// 1–12; null when no star was gained.
  final int? bestMonth;
  final int? bestMonthGained;

  /// `YYYY-MM-DD`.
  final String? bestDay;
  final int? bestDayGained;

  int get end => start + gained;

  factory StarsSlide.fromJson(Json json) => StarsSlide(
    gained: asInt(json['gained'])!,
    start: asInt(json['start'])!,
    daily: asIntsOrNull(json['daily']) ?? const [],
    bestMonth: asInt(json['bestMonth']),
    bestMonthGained: asInt(json['bestMonthGained']),
    bestDay: json['bestDay'] as String?,
    bestDayGained: asInt(json['bestDayGained']),
  );

  Json toJson() => compact({
    'gained': gained,
    'start': start,
    'daily': daily,
    'bestMonth': bestMonth,
    'bestMonthGained': bestMonthGained,
    'bestDay': bestDay,
    'bestDayGained': bestDayGained,
  });
}

/// The shipping slide: versions published on pub.dev.
class ReleasesSlide {
  const ReleasesSlide({required this.count, required this.days, this.majors = const [], this.longestGap});

  final int count;

  /// The day of the year (0 = January 1) of each release, oldest first.
  final List<int> days;

  /// The [days] on which a new major version shipped.
  final List<int> majors;

  /// The most days between two releases in a row; null with under two.
  final int? longestGap;

  factory ReleasesSlide.fromJson(Json json) => ReleasesSlide(
    count: asInt(json['count'])!,
    days: asIntsOrNull(json['days']) ?? const [],
    majors: asIntsOrNull(json['majors']) ?? const [],
    longestGap: asInt(json['longestGap']),
  );

  Json toJson() =>
      compact({'count': count, 'days': days, 'majors': majors.isEmpty ? null : majors, 'longestGap': longestGap});
}

/// The commits slide, for the whole repo.
class CommitsSlide {
  const CommitsSlide({
    required this.total,
    required this.daily,
    required this.longestStreak,
    required this.activeWeeks,
    this.busiestMonth,
    this.busiestMonthCommits,
  });

  final int total;

  /// Commits on each day from January 1.
  final List<int> daily;

  /// The most days in a row with at least one commit.
  final int longestStreak;

  /// Weeks, counted from January 1, with at least one commit.
  final int activeWeeks;

  /// 1–12; null when there were no commits.
  final int? busiestMonth;
  final int? busiestMonthCommits;

  factory CommitsSlide.fromJson(Json json) => CommitsSlide(
    total: asInt(json['total'])!,
    daily: asIntsOrNull(json['daily']) ?? const [],
    longestStreak: asInt(json['longestStreak']) ?? 0,
    activeWeeks: asInt(json['activeWeeks']) ?? 0,
    busiestMonth: asInt(json['busiestMonth']),
    busiestMonthCommits: asInt(json['busiestMonthCommits']),
  );

  Json toJson() => compact({
    'total': total,
    'daily': daily,
    'longestStreak': longestStreak,
    'activeWeeks': activeWeeks,
    'busiestMonth': busiestMonth,
    'busiestMonthCommits': busiestMonthCommits,
  });
}

/// The downloads slide: pub.dev's weekly downloads through the year.
class DownloadsSlide {
  const DownloadsSlide({required this.weekly, required this.firstEnd, this.change});

  /// Downloads in each whole week of the year, oldest first.
  final List<int> weekly;

  /// The last day of the first week, `YYYY-MM-DD`.
  final String firstEnd;

  /// The last week against the first, as a fraction; null when the first
  /// week had no downloads.
  final double? change;

  int get first => weekly.first;
  int get last => weekly.last;

  /// The index of the busiest week.
  int get peakWeek {
    var best = 0;
    for (var i = 1; i < weekly.length; i++) {
      if (weekly[i] > weekly[best]) best = i;
    }
    return best;
  }

  /// The last day of week [i].
  DateTime weekEnd(int i) => DateTime.parse('${firstEnd}T00:00:00Z').add(Duration(days: 7 * i));

  factory DownloadsSlide.fromJson(Json json) => DownloadsSlide(
    weekly: asIntsOrNull(json['weekly']) ?? const [],
    firstEnd: json['firstEnd'] as String,
    change: asDouble(json['change']),
  );

  Json toJson() => compact({'weekly': weekly, 'firstEnd': firstEnd, 'change': change});
}

/// The standing slide: the rank by stars among the projects with a star
/// history of their own.
class StandingSlide {
  const StandingSlide({required this.rank, required this.total, this.rankStart});

  /// The rank today; 1 is the most stars.
  final int rank;

  /// How many projects are ranked.
  final int total;

  /// The rank as the year began; null for a repo with no stars then.
  final int? rankStart;

  /// Places gained since January 1 (negative when it fell).
  int? get climbed => rankStart == null ? null : rankStart! - rank;

  /// `1` for the top 1%, rounded up, so it never overstates.
  int get topPercent => (rank * 100 / total).ceil().clamp(1, 100);

  factory StandingSlide.fromJson(Json json) =>
      StandingSlide(rank: asInt(json['rank'])!, total: asInt(json['total'])!, rankStart: asInt(json['rankStart']));

  Json toJson() => compact({'rank': rank, 'total': total, 'rankStart': rankStart});
}

/// One project's year, ready to show: a slide is null when its data is
/// missing, and is then skipped.
class WrappedReport {
  const WrappedReport({
    required this.id,
    required this.name,
    required this.year,
    required this.through,
    this.repo,
    this.pub,
    this.sharedRepo = false,
    this.stars,
    this.releases,
    this.commits,
    this.downloads,
    this.standing,
    this.verdict,
    this.rising = false,
    this.title,
  });

  final String id;
  final String name;
  final int year;

  /// The last day the report covers, `YYYY-MM-DD`.
  final String through;
  final String? repo;
  final String? pub;

  /// [stars] and [commits] are for a repo shared with other packages.
  final bool sharedRepo;
  final StarsSlide? stars;
  final ReleasesSlide? releases;
  final CommitsSlide? commits;
  final DownloadsSlide? downloads;
  final StandingSlide? standing;

  /// The Doctor verdict today.
  final Verdict? verdict;
  final bool rising;
  final WrappedTitle? title;

  DateTime get throughDay => DateTime.parse('${through}T00:00:00Z');

  /// Days from January 1 through [through].
  int get days => throughDay.difference(DateTime.utc(year)).inDays + 1;

  /// How many of the five data slides can be shown.
  int get dataSlides => [stars, releases, commits, downloads, standing].nonNulls.length;

  /// Too little for a story: show the card alone.
  bool get thin => dataSlides < 3;

  factory WrappedReport.fromJson(Json json) => WrappedReport(
    id: json['id'] as String,
    name: json['name'] as String,
    year: asInt(json['year'])!,
    through: json['through'] as String,
    repo: json['repo'] as String?,
    pub: json['pub'] as String?,
    sharedRepo: json['sharedRepo'] as bool? ?? false,
    stars: json['stars'] == null ? null : StarsSlide.fromJson(json['stars'] as Json),
    releases: json['releases'] == null ? null : ReleasesSlide.fromJson(json['releases'] as Json),
    commits: json['commits'] == null ? null : CommitsSlide.fromJson(json['commits'] as Json),
    downloads: json['downloads'] == null ? null : DownloadsSlide.fromJson(json['downloads'] as Json),
    standing: json['standing'] == null ? null : StandingSlide.fromJson(json['standing'] as Json),
    verdict: json['verdict'] == null ? null : Verdict.values.byName(json['verdict'] as String),
    rising: json['rising'] as bool? ?? false,
    title: WrappedTitle.parse(json['title'] as String?),
  );

  Json toJson() => compact({
    'id': id,
    'name': name,
    'year': year,
    'through': through,
    'repo': repo,
    'pub': pub,
    'sharedRepo': sharedRepo ? true : null,
    'stars': stars?.toJson(),
    'releases': releases?.toJson(),
    'commits': commits?.toJson(),
    'downloads': downloads?.toJson(),
    'standing': standing?.toJson(),
    'verdict': verdict?.name,
    'rising': rising ? true : null,
    'title': title?.name,
  });
}

/// One line of `wrapped/index.json`: enough to search for a project and
/// find its report, which is in the shard `wrappedShardOf(id)` names. Kept
/// small, since the file lists every project.
class WrappedEntry {
  const WrappedEntry({required this.id, String? name, this.title, this.page = false}) : name = name ?? id;

  final String id;

  /// The display name; left out of the file when it is the [id].
  final String name;
  final WrappedTitle? title;

  /// The project has a pre-rendered page at `/wrapped/<id>`.
  final bool page;

  factory WrappedEntry.fromJson(Json json) => WrappedEntry(
    id: json['id'] as String,
    name: json['name'] as String?,
    title: WrappedTitle.parse(json['title'] as String?),
    page: json['page'] as bool? ?? false,
  );

  Json toJson() =>
      compact({'id': id, 'name': name == id ? null : name, 'title': title?.name, 'page': page ? true : null});
}

/// `wrapped/index.json`.
class WrappedIndex {
  const WrappedIndex({required this.year, required this.through, this.entries = const []});

  final int year;
  final String through;
  final List<WrappedEntry> entries;

  factory WrappedIndex.fromJson(Json json) => WrappedIndex(
    year: asInt(json['year'])!,
    through: json['through'] as String,
    entries: asList(json['entries'], WrappedEntry.fromJson),
  );

  Json toJson() => {
    'year': year,
    'through': through,
    'entries': [for (final e in entries) e.toJson()],
  };
}

/// `wrapped/s/<shard>.json`: the reports of the projects in one shard.
class WrappedShard {
  const WrappedShard(this.reports);

  final Map<String, WrappedReport> reports;

  factory WrappedShard.fromJson(Json json) =>
      WrappedShard({for (final e in json.entries) e.key: WrappedReport.fromJson(e.value as Json)});

  Json toJson() => {for (final e in reports.entries) e.key: e.value.toJson()};
}
