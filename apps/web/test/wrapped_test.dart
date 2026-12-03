import 'package:fv_core/fv_core.dart';
import 'package:fv_web/pages/wrapped/card_spec.dart';
import 'package:fv_web/pages/wrapped/share_targets.dart';
import 'package:fv_web/pages/wrapped/story_data.dart';
import 'package:fv_web/pages/wrapped/story_slides.dart';
import 'package:fv_web/pages/wrapped/story_viz.dart';
import 'package:fv_web/pages/wrapped/wrapped_search.dart';
import 'package:test/test.dart';

/// A full report through December 3 (337 days).
WrappedReport _full({String id = 'dio', WrappedTitle? title = WrappedTitle.workhorse}) => WrappedReport(
  id: id,
  name: id,
  year: 2026,
  through: '2026-12-03',
  repo: 'cfug/$id',
  pub: id,
  stars: StarsSlide(
    gained: 1204,
    start: 12000,
    daily: [for (var i = 0; i < 337; i++) i % 5],
    bestMonth: 3,
    bestMonthGained: 310,
    bestDay: '2026-03-14',
    bestDayGained: 42,
  ),
  releases: const ReleasesSlide(count: 14, days: [10, 40, 200], majors: [40], longestGap: 160),
  commits: CommitsSlide(
    total: 520,
    daily: [for (var i = 0; i < 337; i++) i % 7 == 0 ? 0 : 2],
    longestStreak: 6,
    activeWeeks: 48,
    busiestMonth: 5,
    busiestMonthCommits: 70,
  ),
  downloads: DownloadsSlide(weekly: [for (var i = 0; i < 48; i++) 1000 + i * 10], firstEnd: '2026-01-10', change: 0.47),
  standing: const StandingSlide(rank: 30, total: 9000, rankStart: 42),
  verdict: Verdict.healthy,
  title: title,
);

/// A report with one data slide: too thin for a story.
const _thin = WrappedReport(
  id: 'tiny',
  name: 'Tiny',
  year: 2026,
  through: '2026-12-03',
  releases: ReleasesSlide(count: 1, days: [5]),
);

void main() {
  group('slides', () {
    test('a full report gets every slide, in order', () {
      expect(slidesOf(_full()), StorySlide.values);
    });

    test('a thin report goes straight to the card', () {
      expect(slidesOf(_thin), [StorySlide.card]);
    });

    test('a head to head keeps only the rounds both sides have', () {
      final slides = duelSlidesOf(_full(), _thin);
      expect(slides, [StorySlide.opening, StorySlide.shipping, StorySlide.verdict, StorySlide.card]);
    });

    test('every slide of a report has copy, and counts end on the headline', () {
      final r = _full();
      for (final slide in slidesOf(r)) {
        final copy = copyOf(slide, r);
        expect(copy.big, isNotEmpty, reason: slide.name);
        if (copy.count case (final value, final format)?) expect(format(value), copy.big, reason: slide.name);
      }
      expect(copyOf(StorySlide.stars, r).big, '+1,204');
    });

    test('a shared repo says whose stars they are', () {
      final shared = WrappedReport(
        id: 'a',
        name: 'a',
        year: 2026,
        through: '2026-12-03',
        repo: 'org/mono',
        sharedRepo: true,
        stars: _full().stars,
      );
      expect(copyOf(StorySlide.stars, shared).lines.join(' '), contains('org/mono'));
    });
  });

  group('pictures', () {
    test('daily counts sum into their months', () {
      final sums = monthSums([for (var i = 0; i < 60; i++) 1], 2026);
      expect(sums.sublist(0, 3), [31, 28, 1]);
      expect(sums.sublist(3), everyElement(0));
      // A leap year's February takes 29.
      expect(monthSums([for (var i = 0; i < 60; i++) 1], 2028)[1], 29);
    });

    test('block columns scale to the tallest and never hide a busy month', () {
      expect(blockColumns([0, 1, 50, 100]), [0, 1, 4, 8]);
      expect(blockColumns([0, 0]), [0, 0]);
      expect(blockColumns([3, 6], rows: 4), [2, 4]);
    });

    test('shares are of the largest value', () {
      expect(shares([0, 5, 10]), [0, 0.5, 1]);
      expect(shares([0, 0]), [0, 0]);
    });

    test('heat levels rank the busy days, leaving quiet ones at zero', () {
      expect(heatLevels([0, 1, 2, 3, 400]), [0, 1, 2, 3, 4]);
      expect(heatLevels([0, 0]), [0, 0]);
      expect(heatLevels([7, 7]), [4, 4]);
    });

    test('thinning keeps the peak of each run', () {
      expect(thin([1, 9, 2, 3, 8, 1], 3), [9, 3, 8]);
      expect(thin([1, 2], 26), [1, 2]);
      expect(thin([for (var i = 0; i < 52; i++) i], 26), hasLength(26));
    });

    test('the ladder runs from first to last', () {
      expect(ladderSpot(1, 100), 0);
      expect(ladderSpot(100, 100), 1);
      expect(ladderSpot(1, 1), 0);
    });

    test('2026 starts on a Thursday', () => expect(firstWeekday(2026), 4));

    test('every slide has its own colors and a sentence around its number', () {
      final r = _full();
      expect({for (final s in StorySlide.values) colorsOf(s).bg}.length, greaterThanOrEqualTo(7));
      for (final slide in slidesOf(r).where((s) => s != StorySlide.card)) {
        final (before, after) = copyOf(slide, r).say;
        expect('$before$after', isNotEmpty, reason: slide.name);
      }
      expect(copyOf(StorySlide.stars, r).say, ('dio picked up', 'stars.'));
    });

    test('a head to head says who took each round', () {
      final duel = WrappedDuel(_full(), _thin);
      for (final slide in duelSlidesOf(duel.a, duel.b).where((s) => s != StorySlide.card)) {
        expect(duelSayOf(slide, duel).big, isNotEmpty, reason: slide.name);
      }
    });

    test('head to head bars are shares of the longer one; a better rank is longer', () {
      final a = _full(), b = _full(id: 'http');
      expect(duelBarsOf(StorySlide.stars, a, b), (1.0, 1.0));
      expect(duelBarsOf(StorySlide.stars, a, _thin), (1.0, 0.0));
      expect(duelBarsOf(StorySlide.opening, a, b), isNull);
      const low = WrappedReport(
        id: 'low',
        name: 'low',
        year: 2026,
        through: '2026-12-03',
        standing: StandingSlide(rank: 4500, total: 9000),
      );
      final (ahead, behind) = duelBarsOf(StorySlide.standing, a, low)!;
      expect(ahead, 1);
      expect(behind, lessThan(0.6));
    });
  });

  group('card spec', () {
    test('the default takes the first three stats', () {
      expect(CardSpec.of(_full()).stats, [CardStat.stars, CardStat.releases, CardStat.climbed]);
      expect(CardSpec.of(_full()).code, 'l-m-srp-r');
    });

    test('a code round-trips', () {
      final r = _full();
      final spec = CardSpec.of(r).copyWith(
        format: CardFormat.story,
        palette: CardPalette.ink,
        stats: [CardStat.commits, CardStat.rank],
        motif: CardMotif.heat,
      );
      final back = CardSpec.parse(spec.code, r);
      expect(back.code, spec.code);
      expect(back.stats, [CardStat.commits, CardStat.rank]);
    });

    test('a bad or unavailable part falls back to the default', () {
      expect(CardSpec.parse('nonsense', _full()).code, 'l-m-srp-r');
      expect(CardSpec.parse(null, _full()).code, 'l-m-srp-r');
      // Tiny has no stars or commits: those stats and motifs aren't its to show.
      final spec = CardSpec.parse('s-d-sc-h', _thin);
      expect(spec.format, CardFormat.square);
      expect(spec.palette, CardPalette.daylight);
      expect(spec.stats, [CardStat.releases]);
      expect(spec.motif, CardMotif.ring);
    });

    test('toggling keeps between one and three stats', () {
      var spec = CardSpec.of(_full());
      spec = spec.toggle(CardStat.commits);
      expect(spec.stats, [CardStat.releases, CardStat.climbed, CardStat.commits]);
      spec = spec.toggle(CardStat.releases).toggle(CardStat.climbed);
      expect(spec.stats, [CardStat.commits]);
      expect(spec.toggle(CardStat.commits).stats, [CardStat.commits]);
    });

    test('a fall in rank is not offered as places climbed', () {
      const fell = WrappedReport(
        id: 'x',
        name: 'x',
        year: 2026,
        through: '2026-12-03',
        standing: StandingSlide(rank: 50, total: 100, rankStart: 40),
      );
      expect(statsOf(fell), [CardStat.rank]);
    });
  });

  group('sharing', () {
    test('the caption is built from the report', () {
      expect(shareCaption(_full()), "dio's 2026: +1.2k stars, 14 releases, up 12 places. A Workhorse year.");
      expect(shareCaption(_thin), "Tiny's 2026: 1 release.");
    });

    test('a head to head caption carries the score', () {
      expect(duelCaption(WrappedDuel(_full(), _thin)), 'dio vs Tiny in 2026: 1–0.');
    });

    test('paths: a page of its own, the query form, and a head to head', () {
      expect(wrappedPath('dio', paged: true), '/wrapped/dio/');
      expect(wrappedPath('dio', paged: true, spec: 's-i-sr-l'), '/wrapped/dio/?c=s-i-sr-l');
      expect(wrappedPath('tiny', paged: false), '/wrapped/?p=tiny');
      expect(wrappedPath('dio', paged: true, versus: 'tiny'), '/wrapped/?vs=tiny&p=dio');
    });

    test('every target composes an https link that carries the page link', () {
      const link = 'https://flutterverse.org/wrapped/dio/';
      for (final target in ShareTarget.values) {
        final uri = target.compose(text: 'dio in 2026', link: link);
        expect(uri.scheme, 'https', reason: target.name);
        expect(uri.queryParameters.values.join(' '), contains(link), reason: target.name);
      }
    });

    test('the badge links to the story', () {
      final badge = wrappedBadge('dio', 2026, 'https://flutterverse.org', paged: true);
      expect(badge, startsWith('[![Flutterverse Wrapped 2026](https://img.shields.io/badge/'));
      expect(badge, endsWith('(https://flutterverse.org/wrapped/dio/)'));
    });
  });

  group('search', () {
    const entries = [
      WrappedEntry(id: 'flutter_bloc', page: true),
      WrappedEntry(id: 'bloc', title: WrappedTitle.rock, page: true),
      WrappedEntry(id: 'hydrated_bloc'),
      WrappedEntry(id: 'appflowy', name: 'AppFlowy', page: true),
    ];

    test('an exact match leads, then prefixes, then the rest', () {
      expect(findWrapped(entries, 'bloc').map((e) => e.id), ['bloc', 'flutter_bloc', 'hydrated_bloc']);
      expect(findWrapped(entries, 'flu').map((e) => e.id), ['flutter_bloc']);
    });

    test('names match too, whatever the case', () {
      expect(findWrapped(entries, ' APPFLOWY ').single.id, 'appflowy');
    });

    test('a blank query finds nothing, and the limit holds', () {
      expect(findWrapped(entries, '  '), isEmpty);
      expect(findWrapped(entries, 'bloc', limit: 2), hasLength(2));
    });

    test('picking goes to the page when there is one', () {
      expect(entryHref(entries[1]), '/wrapped/bloc/');
      expect(entryHref(entries[2]), '/wrapped/?p=hydrated_bloc');
      expect(entryHref(entries[1], versus: 'hydrated_bloc'), '/wrapped/?vs=hydrated_bloc&p=bloc');
    });

    test('the query reads p, vs, c and og', () {
      final q = WrappedQuery.of(Uri.parse('https://x.test/wrapped/?p=dio&vs=http&c=l-m-s-r'));
      expect((q.id, q.versus, q.spec, q.og), ('dio', 'http', 'l-m-s-r', false));
      expect(WrappedQuery.of(Uri.parse('https://x.test/wrapped/?p=dio&og=1')).og, isTrue);
      // Against itself, or with nothing to play, there's no head to head.
      expect(WrappedQuery.of(Uri.parse('https://x.test/wrapped/?p=dio&vs=dio')).versus, isNull);
      final bare = WrappedQuery.of(Uri.parse('https://x.test/wrapped/?vs=dio&og=1'));
      expect((bare.id, bare.versus, bare.og), (null, null, true));
    });
  });
}
