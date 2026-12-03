import 'package:fv_core/fv_core.dart';

/// The steps of a Wrapped story, in order. A report only gets the ones it
/// has data for.
enum StorySlide { opening, stars, shipping, commits, downloads, standing, verdict, card }

/// The slides [r] can show: the opening, each data slide it has, the verdict
/// when there is one, and the card. A thin report goes straight to the card.
List<StorySlide> slidesOf(WrappedReport r) => [
  if (!r.thin) ...[
    StorySlide.opening,
    if (r.stars != null) StorySlide.stars,
    if (r.releases != null) StorySlide.shipping,
    if (r.commits != null) StorySlide.commits,
    if (r.downloads != null) StorySlide.downloads,
    if (r.standing != null) StorySlide.standing,
    if (r.verdict != null || r.title != null) StorySlide.verdict,
  ],
  StorySlide.card,
];

/// The slides of a head to head: the data slides both sides have, between
/// an opening and the result.
List<StorySlide> duelSlidesOf(WrappedReport a, WrappedReport b) => [
  StorySlide.opening,
  if (a.stars != null && b.stars != null) StorySlide.stars,
  if (a.releases != null && b.releases != null) StorySlide.shipping,
  if (a.commits != null && b.commits != null) StorySlide.commits,
  if (a.downloads != null && b.downloads != null) StorySlide.downloads,
  if (a.standing != null && b.standing != null) StorySlide.standing,
  StorySlide.verdict,
  StorySlide.card,
];

/// The words on one slide: a small label, one big number and a line or two
/// of context.
class SlideCopy {
  const SlideCopy({
    required this.eyebrow,
    required this.big,
    required this.label,
    this.say = const ('', ''),
    this.lines = const [],
    this.count,
  });

  final String eyebrow;

  /// The words around [big] that make the slide's one sentence, before and
  /// after it: `('dio picked up', 'stars.')` around `+175`.
  final (String, String) say;

  /// The headline, such as `+1,204` or `Workhorse`.
  final String big;

  /// What [big] measures, such as `GitHub stars gained in 2026`.
  final String label;
  final List<String> lines;

  /// When [big] is a number that can count up: its value, with the
  /// formatter that gives [big] at the end.
  final (int, String Function(int))? count;
}

/// `Jan 1 – Dec 3, 2026`: the days [r] covers.
String coverage(WrappedReport r) => 'Jan 1 – ${fullDate(r.throughDay)}';

String _plural(int n, String one, [String? many]) => '${groupedNumber(n)} ${n == 1 ? one : many ?? '${one}s'}';

String _signed(int n) => n > 0 ? '+${groupedNumber(n)}' : (n < 0 ? '−${groupedNumber(-n)}' : '0');

/// `+38%`, `−4%`, or `no change`.
String signedPercent(double x) {
  final pct = (x * 100).round();
  return pct == 0 ? 'no change' : '${pct > 0 ? '+' : '−'}${groupedNumber(pct.abs())}%';
}

/// `A` or `An`, for the title that follows.
String _article(String word) => word.isNotEmpty && 'aeiou'.contains(word[0].toLowerCase()) ? 'An' : 'A';

String _shortDay(String day) => fullDate(DateTime.parse('${day}T00:00:00Z')).split(',').first;

/// The copy for [slide] of [r]'s story. Only call it for a slide in
/// [slidesOf]: the data it reads is there by then.
SlideCopy copyOf(StorySlide slide, WrappedReport r) {
  final repoNote = r.sharedRepo && r.repo != null
      ? 'Counted for all of ${r.repo}, which holds other packages too.'
      : null;
  switch (slide) {
    case StorySlide.opening:
      return SlideCopy(
        eyebrow: 'Flutterverse Wrapped ${r.year}',
        say: ('', '’s ${r.year}, wrapped.'),
        big: r.name,
        label: 'Its ${r.year} in Flutter, slide by slide.',
        lines: [coverage(r)],
      );
    case StorySlide.stars:
      final s = r.stars!;
      return SlideCopy(
        eyebrow: 'Stars',
        say: s.gained >= 0
            ? ('${r.name} picked up', s.gained == 1 ? 'star.' : 'stars.')
            : ('${r.name} went', 'on stars.'),
        big: _signed(s.gained),
        count: (s.gained, _signed),
        label: 'GitHub stars gained in ${r.year}',
        lines: [
          if (s.bestMonth != null) 'Best month: ${monthName(s.bestMonth)}, ${_signed(s.bestMonthGained!)}',
          if (s.bestDay != null && s.bestDayGained! > 1)
            'Best day: ${_shortDay(s.bestDay!)}, ${_signed(s.bestDayGained!)}',
          ?repoNote,
        ],
      );
    case StorySlide.shipping:
      final s = r.releases!;
      return SlideCopy(
        eyebrow: 'Shipping',
        say: ('${r.name} shipped', s.count == 1 ? 'release.' : 'releases.'),
        big: groupedNumber(s.count),
        count: (s.count, groupedNumber),
        label: '${s.count == 1 ? 'release' : 'releases'} on pub.dev in ${r.year}',
        lines: [
          if (s.majors.isNotEmpty) _plural(s.majors.length, 'new major version'),
          if (s.longestGap case final g?) 'Longest gap between releases: ${_plural(g, 'day')}',
          if (s.count == 0) 'Nothing was published this year.',
        ],
      );
    case StorySlide.commits:
      final c = r.commits!;
      return SlideCopy(
        eyebrow: 'Commits',
        say: ('', c.total == 1 ? 'commit went in.' : 'commits went in.'),
        big: groupedNumber(c.total),
        count: (c.total, groupedNumber),
        label: '${c.total == 1 ? 'commit' : 'commits'} in ${r.year}',
        lines: [
          if (c.longestStreak > 1) 'Longest streak: ${_plural(c.longestStreak, 'day')} in a row',
          if (c.busiestMonth != null)
            'Busiest month: ${monthName(c.busiestMonth)}, ${_plural(c.busiestMonthCommits!, 'commit')}',
          ?repoNote,
        ],
      );
    case StorySlide.downloads:
      final d = r.downloads!;
      return SlideCopy(
        eyebrow: 'Downloads',
        say: ('Now at', 'downloads a week.'),
        big: compactNumber(d.last),
        label: 'downloads a week, from ${compactNumber(d.first)} in January',
        lines: [
          if (d.change case final c?) '${signedPercent(c)} since January',
          'Peak week: ${compactNumber(d.weekly[d.peakWeek])}, ending ${_shortDay(Snapshot.dayOf(d.weekEnd(d.peakWeek)))}',
        ],
      );
    case StorySlide.standing:
      final s = r.standing!;
      return SlideCopy(
        eyebrow: 'Standing',
        say: ('It stands at', 'of ${groupedNumber(s.total)} by stars.'),
        big: '#${groupedNumber(s.rank)}',
        label: 'by stars, of ${groupedNumber(s.total)} ranked projects',
        lines: [
          switch (s.climbed) {
            null => 'New to the ranking this year',
            0 => 'The same place as on January 1',
            final n when n > 0 => 'Up ${_plural(n, 'place')} since January 1',
            final n => 'Down ${_plural(-n, 'place')} since January 1',
          },
          'Top ${s.topPercent}%',
        ],
      );
    case StorySlide.verdict:
      final verdict = r.verdict, title = r.title;
      return SlideCopy(
        eyebrow: title == null ? 'Verdict today' : 'Its ${r.year} title',
        say: title != null ? (_article(title.label), 'year.') : ('Pubspec Doctor says', 'today.'),
        big: title?.label ?? verdict?.label ?? notAvailable,
        label: title?.blurb ?? 'The same verdict Pubspec Doctor gives it today. No title this year.',
        lines: [if (title != null && verdict != null) 'Doctor verdict today: ${r.rising ? 'Rising' : verdict.label}'],
      );
    case StorySlide.card:
      return SlideCopy(eyebrow: 'Share it', big: r.name, label: 'Make the card yours, then post it.');
  }
}

/// The two numbers a head to head shows on [slide], left then right, and
/// what they measure.
({String a, String b, String label}) duelCopyOf(StorySlide slide, WrappedReport a, WrappedReport b) => switch (slide) {
  StorySlide.stars => (
    a: _signed(a.stars!.gained),
    b: _signed(b.stars!.gained),
    label: 'GitHub stars gained in ${a.year}',
  ),
  StorySlide.shipping => (
    a: groupedNumber(a.releases!.count),
    b: groupedNumber(b.releases!.count),
    label: 'releases on pub.dev in ${a.year}',
  ),
  StorySlide.commits => (
    a: groupedNumber(a.commits!.total),
    b: groupedNumber(b.commits!.total),
    label: 'commits in ${a.year}',
  ),
  StorySlide.downloads => (
    a: compactNumber(a.downloads!.last),
    b: compactNumber(b.downloads!.last),
    label: 'downloads in the latest week',
  ),
  StorySlide.standing => (
    a: '#${groupedNumber(a.standing!.rank)}',
    b: '#${groupedNumber(b.standing!.rank)}',
    label: 'rank by stars today',
  ),
  _ => (a: a.name, b: b.name, label: ''),
};

/// A head to head slide's sentence: the words before and after the
/// highlighted part, and that part (who leads, or the score).
({String before, String big, String after}) duelSayOf(StorySlide slide, WrappedDuel duel) {
  final a = duel.a, b = duel.b;
  final (sa, sb) = duel.score;
  const what = {
    'stars': 'stars gained',
    'releases': 'releases',
    'commits': 'commits',
    'downloads': 'weekly downloads',
    'standing': 'rank',
  };
  switch (slide) {
    case StorySlide.opening:
      return (before: a.name, big: 'vs', after: '${b.name}.');
    case StorySlide.verdict:
      return sa == sb
          ? (before: 'It’s a draw,', big: '$sa–$sb', after: '')
          : (before: '${sa > sb ? a.name : b.name} takes ${a.year},', big: sa > sb ? '$sa–$sb' : '$sb–$sa', after: '');
    case StorySlide.card:
      return (before: '', big: '$sa–$sb', after: '');
    default:
      final round = roundOf(slide)!;
      return switch (duel.winner(round)) {
        null => (before: 'Level on', big: what[round]!, after: '.'),
        final w => (before: '', big: w == 0 ? a.name : b.name, after: 'leads on ${what[round]}.'),
      };
  }
}

/// How long each side's bar is on [slide] of a head to head, 0–1 of the
/// longer one. A better rank is a longer bar. Null for a slide with no bars.
(double, double)? duelBarsOf(StorySlide slide, WrappedReport a, WrappedReport b) {
  (double, double) of(num? x, num? y) {
    final top = [x ?? 0, y ?? 0, 0].reduce((p, q) => p > q ? p : q);
    return top <= 0 ? (0, 0) : (((x ?? 0) / top).clamp(0, 1).toDouble(), ((y ?? 0) / top).clamp(0, 1).toDouble());
  }

  double placed(StandingSlide? s) => s == null ? 0 : 1 - (s.rank - 1) / s.total;
  return switch (slide) {
    StorySlide.stars => of(a.stars?.gained, b.stars?.gained),
    StorySlide.shipping => of(a.releases?.count, b.releases?.count),
    StorySlide.commits => of(a.commits?.total, b.commits?.total),
    StorySlide.downloads => of(a.downloads?.last, b.downloads?.last),
    StorySlide.standing => of(placed(a.standing), placed(b.standing)),
    _ => null,
  };
}

/// The [WrappedDuel] round name for [slide], or null for a slide that isn't
/// a round.
String? roundOf(StorySlide slide) => switch (slide) {
  StorySlide.stars => 'stars',
  StorySlide.shipping => 'releases',
  StorySlide.commits => 'commits',
  StorySlide.downloads => 'downloads',
  StorySlide.standing => 'standing',
  _ => null,
};
