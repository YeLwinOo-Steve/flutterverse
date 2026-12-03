import 'package:fv_core/fv_core.dart';
import 'package:test/test.dart';

void main() {
  const year = 2026;
  final jan1 = DateTime.utc(year);
  // The Sunday of the week holding January 1, 2026 (a Thursday).
  final sunday = DateTime.utc(2025, 12, 28);
  String day(DateTime t) => Snapshot.dayOf(t);

  /// 53 weeks of counts from [sunday], zero except on the [on] days.
  List<int> daysWith(Map<String, int> on) => [
    for (var i = 0; i < 53 * 7; i++) on[day(sunday.add(Duration(days: i)))] ?? 0,
  ];

  StarHistory stars(Map<String, int> on) => StarHistory(start: day(sunday), days: daysWith(on), fetched: '2026-12-05');
  CommitActivity commits(Map<String, int> on) =>
      CommitActivity(start: day(sunday), days: daysWith(on), fetched: '2026-12-05');

  WrappedRaw raw({
    String id = 'pkg',
    int? starsNow,
    StarHistory? starHistory,
    CommitActivity? activity,
    WeeklySeries? downloads,
    List<Release>? releases,
    List<String> majors = const [],
    bool sharedRepo = false,
    DateTime? firstPublished,
    DateTime? releasedBefore,
  }) => WrappedRaw(
    id: id,
    year: year,
    frozen: '2026-12-05',
    repo: 'o/$id',
    sharedRepo: sharedRepo,
    starsNow: starsNow,
    stars: starHistory,
    commits: activity,
    downloads: downloads,
    releases: releases,
    majors: majors,
    firstPublished: firstPublished,
    releasedBefore: releasedBefore,
  );

  ProjectRow row({String id = 'pkg', Maintenance? maintenance}) =>
      ProjectRow(id: id, name: id, pub: id, maintenance: maintenance);

  const noCohort = WrappedCohort();
  WrappedReport report(WrappedRaw r, {WrappedCohort cohort = noCohort, Verdict? verdict, Maintenance? maintenance}) =>
      wrappedReport(
        r,
        row(id: r.id, maintenance: maintenance),
        cohort: cohort,
        verdict: verdict == null ? null : VerdictResult(verdict: verdict),
      );

  group('stars slide', () {
    final r = raw(
      starsNow: 200,
      starHistory: stars({'2025-12-30': 7, '2026-01-01': 3, '2026-03-10': 10, '2026-03-11': 5}),
    );

    test('counts the year only and works the January 1 count back from today', () {
      final s = report(r).stars!;
      expect(s.gained, 18, reason: 'the 7 on December 30 belong to 2025');
      expect(s.start, 182);
      expect(s.end, 200);
      expect(s.daily, hasLength(339), reason: 'January 1 through December 5');
      expect((s.daily[0], s.daily[68]), (3, 10));
      expect((s.bestMonth, s.bestMonthGained), (3, 15));
      expect((s.bestDay, s.bestDayGained), ('2026-03-10', 10));
    });

    test('is missing without a history or a current count, and has no best day in a flat year', () {
      expect(report(raw(starsNow: 200)).stars, isNull);
      expect(report(raw(starHistory: stars({}))).stars, isNull);
      final flat = report(raw(starsNow: 9, starHistory: stars({}))).stars!;
      expect((flat.gained, flat.bestMonth, flat.bestDay), (0, null, null));
    });

    test('stops at December 31 once the year is over', () {
      final late = wrappedReport(r, row(), cohort: noCohort, through: DateTime.utc(2027, 1, 3));
      expect(late.through, '2026-12-31');
      expect(late.stars!.daily, hasLength(365));
    });
  });

  group('commits slide', () {
    test('finds the streak, the weeks with a commit and the busiest month', () {
      final c = report(
        raw(
          activity: commits({
            '2025-12-31': 50,
            '2026-01-01': 1,
            '2026-01-02': 2,
            '2026-01-03': 1,
            '2026-01-20': 4,
            '2026-06-01': 9,
          }),
        ),
      ).commits!;
      expect(c.total, 17);
      expect(c.longestStreak, 3);
      expect(c.activeWeeks, 3);
      expect((c.busiestMonth, c.busiestMonthCommits), (6, 9));
    });

    test('is missing when the history starts after January 1, never padded with zeros', () {
      final short = CommitActivity(start: '2026-01-04', days: List.filled(49 * 7, 1), fetched: '2026-12-05');
      expect(report(raw(activity: short)).commits, isNull);
      expect(report(raw()).commits, isNull);
    });
  });

  group('releases slide', () {
    Release rel(String v, String d) => Release(version: v, date: DateTime.parse('${d}T12:00:00Z'));

    test('counts releases, marks majors and finds the longest gap', () {
      final s = report(
        raw(
          releases: [rel('1.9.0', '2026-01-10'), rel('2.0.0', '2026-02-01'), rel('2.0.1', '2026-06-01')],
          majors: ['2.0.0'],
        ),
      ).releases!;
      expect(s.count, 3);
      expect(s.days, [9, 31, 151]);
      expect(s.majors, [31]);
      expect(s.longestGap, 120);
    });

    test('a published package with no releases has a slide of zero; an unpublished one has none', () {
      final none = report(raw(releases: const [])).releases!;
      expect((none.count, none.longestGap), (0, null));
      expect(report(raw()).releases, isNull);
    });
  });

  group('downloads slide', () {
    test('keeps the whole weeks of the year and compares the last with the first', () {
      // 52 weeks ending Sunday 2026-11-29; the first ends 2025-12-07.
      final series = WeeklySeries(end: '2026-11-29', counts: [for (var i = 0; i < 52; i++) 100 + i]);
      final d = report(raw(downloads: series)).downloads!;
      expect(d.firstEnd, '2026-01-11', reason: 'the week ending January 4 starts in December');
      expect(d.weekly, hasLength(47));
      expect((d.first, d.last), (105, 151));
      expect(d.change, closeTo(46 / 105, 1e-9));
      expect(d.weekEnd(d.peakWeek), DateTime.utc(2026, 11, 29));
    });

    test('is missing with too few weeks, and has no change from zero', () {
      expect(
        report(
          raw(
            downloads: const WeeklySeries(end: '2026-02-15', counts: [1, 2, 3, 4, 5, 6]),
          ),
        ).downloads,
        isNull,
      );
      final fromZero = WeeklySeries(end: '2026-11-29', counts: [0, ...List.filled(51, 0), 9]..removeAt(1));
      expect(report(raw(downloads: fromZero)).downloads!.change, isNull);
    });
  });

  group('WrappedCohort', () {
    WrappedRaw repo(String id, int now, int gained, {bool shared = false}) =>
        raw(id: id, starsNow: now, starHistory: stars({'2026-02-02': gained}), sharedRepo: shared);

    test('ranks by stars today and on January 1, sharing a rank on ties', () {
      final cohort = WrappedCohort.of([
        repo('a', 1000, 0),
        repo('b', 900, 700),
        repo('c', 900, 0),
        repo('new', 50, 50),
        repo('shared', 5000, 0, shared: true),
        raw(id: 'nohistory', starsNow: 9999),
      ]);
      expect(cohort.total, 4);
      expect(cohort.rank, {'a': 1, 'b': 2, 'c': 2, 'new': 4});
      expect(cohort.rankStart, {'a': 1, 'c': 2, 'b': 3}, reason: 'new had no stars on January 1');
      final b = report(repo('b', 900, 700), cohort: cohort).standing!;
      expect((b.rank, b.rankStart, b.climbed, b.topPercent), (2, 3, 1, 50));
      expect(report(repo('new', 50, 50), cohort: cohort).standing!.climbed, isNull);
      expect(report(repo('shared', 5000, 0, shared: true), cohort: cohort).standing, isNull);
    });

    test('sets the rocket bar at the top 5% of growth, only among repos big enough to judge', () {
      final cohort = WrappedCohort.of([
        for (var i = 1; i <= 40; i++) repo('r$i', 1000 + i * 100, i * 100),
        repo('tiny', 30, 27),
      ]);
      // r40 grew 4000 on 1000 (4.0), r39 3900 on 1000 (3.9), r38 3.8.
      expect(cohort.rocketShare, closeTo(3.9, 1e-9));
      expect(starGrowthShare(repo('tiny', 30, 27)), isNull);
      expect(WrappedCohort.of([repo('a', 1000, 500)]).rocketShare, isNull, reason: 'too few to call a top 5%');
    });
  });

  group('wrappedTitle', () {
    final cohort = const WrappedCohort(rocketShare: 1.0);
    final everyDay = {for (var i = 0; i < 300; i++) day(jan1.add(Duration(days: i))): 1};
    final monthly = [
      for (var m = 1; m <= 12; m++) Release(version: '1.$m.0', date: DateTime.utc(year, m, 2)),
    ];
    WrappedTitle? title(WrappedRaw r, {Verdict? verdict = Verdict.healthy, Maintenance? maintenance}) =>
        report(r, cohort: cohort, verdict: verdict, maintenance: maintenance).title;

    test('rules apply in order', () {
      final rocket = raw(
        starsNow: 1000,
        starHistory: stars({'2026-05-05': 600}),
        activity: commits(everyDay),
        releases: monthly,
      );
      expect(title(rocket), WrappedTitle.rocket);
      expect(title(raw(activity: commits(everyDay), releases: monthly)), WrappedTitle.workhorse);
      expect(title(raw(activity: commits(everyDay))), WrappedTitle.marathoner);
      expect(title(raw(firstPublished: DateTime.utc(year, 4))), WrappedTitle.newcomer);
      expect(title(raw()), WrappedTitle.steady);
      expect(title(raw(), verdict: Verdict.watch), isNull);
      expect(title(raw(), verdict: null), isNull);
    });

    test('a hard year gets no title, whatever else is true', () {
      final busy = raw(starsNow: 1000, starHistory: stars({'2026-05-05': 600}), activity: commits(everyDay));
      expect(title(busy, verdict: Verdict.atRisk), isNull);
      expect(title(busy, verdict: Verdict.replaceNow), isNull);
    });

    test('comeback needs a quiet January and activity today', () {
      final quiet = raw(releasedBefore: DateTime.utc(2025, 6), activity: commits({'2026-09-01': 3}));
      expect(title(quiet, maintenance: Maintenance.active), WrappedTitle.comeback);
      expect(title(quiet, maintenance: Maintenance.slowing), WrappedTitle.steady);
      final recent = raw(releasedBefore: DateTime.utc(2025, 12), activity: commits({'2026-09-01': 3}));
      expect(title(recent, maintenance: Maintenance.active), WrappedTitle.steady);
      // Its history reaches back to December 7, and shows a commit before January.
      final dec = CommitActivity(
        start: '2025-12-07',
        days: [0, 0, 5, ...List.filled(53 * 7, 0)],
        fetched: '2026-12-05',
      );
      expect(
        title(
          raw(releasedBefore: DateTime.utc(2025, 6), activity: dec),
          maintenance: Maintenance.active,
        ),
        WrappedTitle.steady,
      );
    });

    test('rock needs a Stable verdict and downloads that held', () {
      final up = WeeklySeries(end: '2026-11-29', counts: [for (var i = 0; i < 52; i++) 100 + i]);
      final down = WeeklySeries(end: '2026-11-29', counts: [for (var i = 0; i < 52; i++) 200 - i]);
      expect(title(raw(downloads: up), verdict: Verdict.stable), WrappedTitle.rock);
      expect(title(raw(downloads: down), verdict: Verdict.stable), isNull);
      expect(title(raw(), verdict: Verdict.stable), isNull, reason: 'no downloads to judge by');
    });

    test('a shared repo earns no title from its repo-wide stars or commits', () {
      final shared = raw(
        sharedRepo: true,
        starsNow: 1000,
        starHistory: stars({'2026-05-05': 600}),
        activity: commits(everyDay),
        releases: monthly,
      );
      expect(title(shared), WrappedTitle.steady);
    });
  });

  group('keeping a year as the sources roll on', () {
    test('WeeklySeries.extendedBy puts the older weeks in front', () {
      const old = WeeklySeries(end: '2026-11-29', counts: [1, 2, 3, 4]);
      const fresh = WeeklySeries(end: '2026-12-13', counts: [30, 40, 50, 60]);
      final joined = fresh.extendedBy(old);
      expect(joined.counts, [1, 2, 30, 40, 50, 60]);
      expect(joined.end, '2026-12-13');
      expect(joined.weekEnd(0), DateTime.utc(2026, 11, 8));
      expect(fresh.extendedBy(null).counts, fresh.counts);
      expect(fresh.extendedBy(fresh).counts, fresh.counts);
      expect(fresh.extendedBy(const WeeklySeries(end: '2026-11-28', counts: [9])).counts, fresh.counts);
      expect(
        fresh.extendedBy(const WeeklySeries(end: '2026-06-07', counts: [9])).counts,
        fresh.counts,
        reason: 'a gap between them: the weeks in it are unknown',
      );
    });

    test('extendActivity puts the older days in front', () {
      const old = CommitActivity(
        start: '2025-12-28',
        days: [1, 1, 1, 1, 1, 1, 1, 2, 2, 2, 0, 0, 0, 0],
        fetched: '2026-01-06',
      );
      const fresh = CommitActivity(start: '2026-01-04', days: [3, 3, 3, 3, 3, 3, 3], fetched: '2026-01-10');
      final joined = extendActivity(fresh, old);
      expect(joined.start, '2025-12-28');
      expect(joined.days, [1, 1, 1, 1, 1, 1, 1, 3, 3, 3, 3, 3, 3, 3]);
      expect(joined.fetched, '2026-01-10');
      const later = CommitActivity(start: '2026-01-18', days: [4, 4, 4, 4, 4, 4, 4], fetched: '2026-01-20');
      expect(extendActivity(later, old).start, '2026-01-18', reason: 'old was fetched on the 6th: a gap');
      expect(extendActivity(fresh, null).days, fresh.days);
    });
  });

  test('wrappedShardOf is two hex digits and spreads ids out', () {
    final shards = {for (var i = 0; i < 5000; i++) wrappedShardOf('package_$i')};
    expect(shards.every(RegExp(r'^[0-9a-f]{2}$').hasMatch), isTrue);
    expect(shards.length, greaterThan(250));
    expect(wrappedShardOf('dio'), wrappedShardOf('dio'));
  });

  test('WrappedDuel scores the rounds both sides can play', () {
    final a = report(
      raw(id: 'a', starsNow: 500, starHistory: stars({'2026-03-01': 90}), releases: const []),
      cohort: const WrappedCohort(rank: {'a': 3, 'b': 8}),
    );
    final b = report(
      raw(id: 'b', starsNow: 400, starHistory: stars({'2026-03-01': 120}), releases: const []),
      cohort: const WrappedCohort(rank: {'a': 3, 'b': 8}),
    );
    final duel = WrappedDuel(a, b);
    expect(duel.winner('stars'), 1);
    expect(duel.winner('releases'), isNull, reason: 'a tie');
    expect(duel.winner('commits'), isNull, reason: 'neither has the slide');
    expect(duel.winner('standing'), 0, reason: 'the lower rank number wins');
    expect(duel.score, (1, 1));
  });

  test('a report round-trips through JSON, and a thin one says so', () {
    final full = report(
      raw(
        starsNow: 200,
        starHistory: stars({'2026-03-10': 10}),
        activity: commits({'2026-01-02': 2}),
        releases: [Release(version: '2.0.0', date: DateTime.utc(year, 2))],
        majors: ['2.0.0'],
      ),
      cohort: const WrappedCohort(rank: {'pkg': 4}, rankStart: {'pkg': 6}),
      verdict: Verdict.healthy,
    );
    final back = WrappedReport.fromJson(full.toJson());
    expect(back.toJson(), full.toJson());
    expect((back.dataSlides, back.thin, back.title, back.days), (4, false, WrappedTitle.steady, 339));
    expect(report(raw(releases: const [])).thin, isTrue);
    final rawBack = WrappedRaw.fromJson(raw(starsNow: 5, starHistory: stars({})).toJson());
    expect(rawBack.stars!.days, hasLength(371));
  });
}
