import 'dart:math' as math;

import 'package:fv_core/fv_core.dart';
import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

import '../../styles/css.dart';
import 'story_data.dart';
import 'story_viz.dart';

/// A slide's colors: its flat background, its text, and the one loud color
/// its highlight and picture use.
typedef SlideColors = ({String bg, String fg, String pop, String onPop});

/// Each slide is one flat, loud color, so stepping on reads as a new page.
SlideColors colorsOf(StorySlide slide) => switch (slide) {
  StorySlide.opening => (bg: '#54C5F8', fg: '#04162B', pop: '#04162B', onPop: '#54C5F8'),
  StorySlide.stars => (bg: '#0B0D12', fg: '#F6F2E9', pop: '#FFD84A', onPop: '#1A1400'),
  StorySlide.shipping => (bg: '#FF6A45', fg: '#1B0B05', pop: '#FFF3D6', onPop: '#1B0B05'),
  StorySlide.commits => (bg: '#2B46FF', fg: '#FFFFFF', pop: '#B8F36B', onPop: '#0C1A04'),
  StorySlide.downloads => (bg: '#B8F36B', fg: '#0C1A04', pop: '#2B46FF', onPop: '#FFFFFF'),
  StorySlide.standing => (bg: '#C9B8FF', fg: '#150B33', pop: '#FF4FA3', onPop: '#FFFFFF'),
  StorySlide.verdict => (bg: '#FFD84A', fg: '#1A1400', pop: '#FF4FA3', onPop: '#FFFFFF'),
  StorySlide.card => (bg: '#0B0D12', fg: '#F6F2E9', pop: '#54C5F8', onPop: '#04162B'),
};

const _months = ['J', 'F', 'M', 'A', 'M', 'J', 'J', 'A', 'S', 'O', 'N', 'D'];

/// Where a slide sits in the stack. `is-on` is the one being shown;
/// `is-under` the one it replaced, which stays in view beneath while the new
/// color sweeps over it; `is-old` the one before that, kept so a quick
/// second step doesn't uncover a bare background.
///
/// The slide being shown also takes one of three sweep classes, by [move]
/// (how many steps have been taken), and keeps it while it is underneath.
/// So a slide stepped past mid-sweep finishes its sweep instead of snapping
/// to full, and a slide that comes back always gets a different class than
/// it last had, which starts its sweep afresh.
String _state(int index, int current, int? previous, int? older, int move) {
  if (index == current) return ' is-on wr-sw${move % 3}';
  if (index == previous) return ' is-under wr-sw${(move - 1) % 3}';
  return index == older ? ' is-old' : '';
}

final _motionName = RegExp(r'\bwr[A-Z][A-Za-z]*');

/// Rules for a [part] of a slide that animates in. One copy for each sweep
/// class, each with its own keyframe names, so the parts keep playing while
/// their slide is underneath (nothing half shown pops in) and play again
/// from the start when the slide comes back.
List<StyleRule> _on(String part, Map<String, String> raw) => [
  for (var n = 0; n < 3; n++)
    rule('.wr-sw$n $part', {
      for (final MapEntry(:key, :value) in raw.entries) key: value.replaceAllMapped(_motionName, (m) => '${m[0]}$n'),
    }),
];

/// The keyframes [_on] names: [name] once for each sweep class.
List<StyleRule> _frames(String name, Map<String, Styles> frames) => [
  for (var n = 0; n < 3; n++) css.keyframes('$name$n', frames),
];

Styles _delay(int ms) => Styles(raw: {'--d': '${ms}ms'});

/// The frame every slide shares: one sentence with its number highlighted,
/// then a floor of facts and a picture that stand on the same baseline.
Component _slide({
  required StorySlide slide,
  required String state,
  required bool current,
  required String before,
  required String big,
  required String after,
  required Component? chart,
  required List<String> facts,
  List<Component> chrome = const [],
  String? bigId,
  String extra = '',
}) {
  final c = colorsOf(slide);
  return section(
    classes: 'wr-slide wr-s-${slide.name}$state$extra',
    styles: Styles(raw: {'--bg': c.bg, '--fg': c.fg, '--pop': c.pop, '--on-pop': c.onPop}),
    attributes: {if (!current) 'aria-hidden': 'true'},
    [
      h2(classes: 'wr-say', [
        if (before.isNotEmpty) span(classes: 'wr-word', styles: _delay(0), [.text('$before ')]),
        Component.element(tag: 'mark', classes: 'wr-num', id: bigId, children: [.text(big)]),
        // Punctuation hugs the number; words get a space.
        if (after.isNotEmpty)
          span(classes: 'wr-word', styles: _delay(160), [
            .text(RegExp(r'^[.,’]').hasMatch(after) ? after : ' $after'),
          ]),
      ]),
      div(classes: 'wr-floor', [
        if (facts.isNotEmpty)
          ul(classes: 'wr-facts', [
            for (final (n, fact) in facts.indexed) li(styles: _delay(500 + n * 140), [.text(fact)]),
          ])
        else
          span([]),
        div(classes: 'wr-chart', [?chart]),
      ]),
      ...chrome,
    ],
  );
}

/// One slide of a project's story. Every slide is in the page from the
/// start; only the current one shows, and its parts animate in from CSS
/// alone once it does.
class StorySlideView extends StatelessComponent {
  const StorySlideView({
    required this.slide,
    required this.report,
    required this.index,
    required this.current,
    this.previous,
    this.older,
    this.move = 0,
    this.chrome = const [],
    super.key,
  });

  final StorySlide slide;
  final WrappedReport report;
  final int index, current;
  final int? previous, older;
  final int move;

  /// The bars over the slide, drawn in its colors: see `StoryStage`.
  final List<Component> chrome;

  @override
  Component build(BuildContext context) {
    final r = report;
    final copy = copyOf(slide, r);
    return _slide(
      slide: slide,
      state: _state(index, current, previous, older, move),
      current: index == current,
      chrome: chrome,
      extra: slide == StorySlide.verdict && r.title == null ? ' plain' : '',
      before: copy.say.$1,
      big: copy.big,
      after: copy.say.$2,
      bigId: 'wr-big-${slide.name}',
      facts: copy.lines,
      chart: switch (slide) {
        StorySlide.opening => _opening(r),
        StorySlide.stars => _stars(r.stars!, r.year),
        StorySlide.shipping => _shipping(r.releases!, r.year),
        StorySlide.commits => _commits(r.commits!, r),
        StorySlide.downloads => _downloads(r.downloads!),
        StorySlide.standing => _standing(r.standing!),
        StorySlide.verdict => span(classes: 'wr-seal', attributes: {'aria-hidden': 'true'}, []),
        StorySlide.card => null,
      },
    );
  }

  /// Three bars falling into a chevron beside the year.
  Component _opening(WrappedReport r) => div(
    classes: 'wr-open',
    attributes: {'aria-hidden': 'true'},
    [
      span(classes: 'wr-open-year', [.text('${r.year}')]),
      div(classes: 'wr-chev', [
        for (var n = 0; n < 3; n++) i(styles: _delay(300 + n * 130), []),
      ]),
    ],
  );

  /// Stars by month, as blocks stacking into twelve columns.
  Component _stars(StarsSlide s, int year) {
    final columns = blockColumns(monthSums(s.daily, year));
    final hot = s.bestMonth == null ? null : s.bestMonth! - 1;
    return div(
      classes: 'wr-blocks',
      attributes: {'aria-hidden': 'true'},
      [
        for (final (m, count) in columns.indexed)
          div(classes: 'wr-col${m == hot ? ' hot' : ''}', [
            span(classes: 'wr-tick-name', [.text(_months[m])]),
            for (var row = 0; row < count; row++) i(styles: _delay(m * 40 + row * 70), []),
          ]),
      ],
    );
  }

  /// The year as a line, with a bar rising on each release day.
  Component _shipping(ReleasesSlide s, int year) {
    final days = DateTime.utc(year + 1).difference(DateTime.utc(year)).inDays;
    final step = s.days.isEmpty ? 0 : math.min(70, 1200 ~/ s.days.length);
    return div(
      classes: 'wr-timeline',
      attributes: {'aria-hidden': 'true'},
      [
        div(classes: 'wr-ticks', [
          for (final (n, day) in s.days.indexed)
            i(
              classes: s.majors.contains(day) ? 'major' : null,
              styles: Styles(raw: {'left': '${(day * 100 / days).toStringAsFixed(2)}%', '--d': '${n * step}ms'}),
              [],
            ),
        ]),
        div(classes: 'wr-months', [
          for (final m in _months) span(classes: 'wr-tick-name', [.text(m)]),
        ]),
      ],
    );
  }

  /// Every day of the year as a square: two half-years, side by side on a
  /// wide screen and stacked on a narrow one.
  Component _commits(CommitsSlide c, WrappedReport r) {
    final levels = heatLevels(c.daily);
    final offset = firstWeekday(r.year);
    final total = DateTime.utc(r.year + 1).difference(DateTime.utc(r.year)).inDays;
    const perHalf = 27 * 7;
    Component cell(int slot) {
      final day = slot - offset;
      if (day < 0 || day >= total) return i(classes: 'gap', []);
      final level = day < levels.length ? levels[day] : 0;
      return i(classes: day >= r.days ? 'later' : 'l$level', styles: _delay(slot ~/ 7 * 16), []);
    }

    return div(
      classes: 'wr-heats',
      attributes: {'aria-hidden': 'true'},
      [
        for (var half = 0; half < 2; half++)
          div(classes: 'wr-heat', [
            for (var slot = half * perHalf; slot < (half + 1) * perHalf; slot++) cell(slot),
          ]),
      ],
    );
  }

  /// Weekly downloads as bars growing from the floor.
  Component _downloads(DownloadsSlide d) {
    final heights = shares(thin(d.weekly, 26));
    final peak = heights.indexOf(heights.fold(0.0, math.max));
    return div(
      classes: 'wr-bars',
      attributes: {'aria-hidden': 'true'},
      [
        for (final (n, h) in heights.indexed)
          i(
            classes: n == peak ? 'hot' : null,
            styles: Styles(raw: {'height': '${math.max(3, h * 100).toStringAsFixed(1)}%', '--d': '${n * 34}ms'}),
            [],
          ),
      ],
    );
  }

  /// A track from last place to first, with the project moving from where
  /// it began the year to where it stands.
  Component _standing(StandingSlide s) {
    // First place is at the right end.
    double spot(int rank) => 1 - ladderSpot(rank, s.total);
    String pct(double v) => '${(v * 100).toStringAsFixed(2)}%';
    final now = spot(s.rank), start = s.rankStart == null ? null : spot(s.rankStart!);
    return div(
      classes: 'wr-track',
      attributes: {'aria-hidden': 'true'},
      [
        div(classes: 'wr-track-line', [
          if (start != null && s.rankStart != s.rank)
            span(
              classes: 'wr-was',
              styles: Styles(raw: {'left': pct(start)}),
              [],
            ),
          span(
            classes: 'wr-now',
            styles: Styles(raw: {'--from': pct(start ?? 0), '--to': pct(now)}),
            [],
          ),
        ]),
        div(classes: 'wr-track-ends', [
          span(classes: 'wr-tick-name', [.text('#${groupedNumber(s.total)}')]),
          span(classes: 'wr-tick-name', [.text('#1')]),
        ]),
      ],
    );
  }

  @css
  static List<StyleRule> get styles => [
    // ---- The frame: one grid, one set of margins ----------------------
    rule('.wr-slide', {
      'position': 'absolute',
      'inset': '0',
      'display': 'flex',
      'flex-direction': 'column',
      'padding': 'var(--wr-top) var(--wr-side) var(--wr-bottom)',
      'background': 'var(--bg)',
      'color': 'var(--fg)',
      'visibility': 'hidden',
      'overflow': 'hidden',
    }),
    rule('.wr-slide.is-old', {'visibility': 'visible', 'z-index': '0'}),
    rule('.wr-slide.is-under', {'visibility': 'visible', 'z-index': '1'}),
    rule('.wr-slide.is-on', {'visibility': 'visible', 'z-index': '2'}),
    for (var n = 0; n < 3; n++) rule('.wr-slide.wr-sw$n', {'animation': 'wrSweep$n .7s cubic-bezier(.7,0,.2,1) both'}),
    rule('.wr-say', {
      'margin': '0',
      'max-width': '17ch',
      'font-family': "'Archivo','Geist',sans-serif",
      'font-weight': '900',
      'font-stretch': '125%',
      'font-size': 'clamp(30px, min(7.2cqw, 12.5cqh), 128px)',
      'line-height': '1.02',
      'letter-spacing': '-0.035em',
      'overflow-wrap': 'anywhere',
    }),
    rule('.wr-word', {'display': 'inline'}),
    rule('.wr-num', {
      'display': 'inline-block',
      'padding': '0 .18em',
      'border-radius': '.1em',
      'background': 'var(--pop)',
      'color': 'var(--on-pop)',
      'font-variant-numeric': 'tabular-nums',
      'text-align': 'center',
      'transform-origin': 'left center',
    }),
    // Facts and picture share a baseline: the bottom of the floor.
    rule('.wr-floor', {
      'margin-top': 'auto',
      'display': 'grid',
      'grid-template-columns': 'minmax(0, 1fr) minmax(0, 2fr)',
      'gap': '0 6cqw',
      'align-items': 'end',
    }),
    rule('.wr-facts', {
      'list-style': 'none',
      'margin': '0',
      'padding': '12px 0 0',
      'border-top': '2px solid var(--fg)',
      'display': 'flex',
      'flex-direction': 'column',
      'gap': '4px',
      'font': "500 clamp(13px, 1.5cqw, 20px)/1.35 'Geist',sans-serif",
    }),
    rule('.wr-chart', {'min-width': '0', 'display': 'flex', 'justify-content': 'flex-end', 'align-items': 'flex-end'}),
    rule('.wr-chart > *', {'flex': '1', 'min-width': '0'}),
    rule('.wr-tick-name', {
      'font': mono(11),
      'font-size': 'clamp(10px, 1cqw, 13px)',
      'text-align': 'center',
      'opacity': '.7',
    }),

    // ---- Motion: a slide's parts animate in as it sweeps in ------------
    // The new color comes in behind a slanted edge, like the Flutter mark.
    // Three names for the one sweep: see [_state].
    for (var n = 0; n < 3; n++)
      css.keyframes('wrSweep$n', {
        'from': Styles(raw: {'clip-path': 'polygon(0 0, 0 0, -28% 100%, -28% 100%)'}),
        'to': Styles(raw: {'clip-path': 'polygon(0 0, 128% 0, 100% 100%, -28% 100%)'}),
      }),
    ..._on('.wr-dash i', {'animation': 'wrGrowX var(--time) linear both'}),
    ..._on('.wr-word', {
      'animation': 'wrIn .5s cubic-bezier(.2,.8,.2,1) both',
      'animation-delay': 'calc(300ms + var(--d, 0ms))',
    }),
    ..._on('.wr-num', {'animation': 'wrStamp .5s cubic-bezier(.2,1.4,.3,1) 380ms both'}),
    ..._on('.wr-facts', {'animation': 'wrRule .6s cubic-bezier(.2,.8,.2,1) 600ms both'}),
    ..._on('.wr-facts li', {
      'animation': 'wrIn .5s cubic-bezier(.2,.8,.2,1) both',
      'animation-delay': 'calc(300ms + var(--d, 0ms))',
    }),
    ..._frames('wrIn', {
      'from': Styles(raw: {'opacity': '0', 'transform': 'translateY(.5em)'}),
    }),
    ..._frames('wrStamp', {
      'from': Styles(raw: {'opacity': '0', 'transform': 'scale(.6) rotate(-4deg)'}),
    }),
    ..._frames('wrRule', {
      'from': Styles(raw: {'border-color': 'transparent'}),
    }),
    ..._frames('wrStack', {
      '0%': Styles(raw: {'opacity': '0', 'transform': 'translateY(-240%)'}),
      '70%': Styles(raw: {'opacity': '1', 'transform': 'translateY(8%)'}),
      '100%': Styles(raw: {'opacity': '1', 'transform': 'none'}),
    }),
    ..._frames('wrGrowY', {
      'from': Styles(raw: {'transform': 'scaleY(0)'}),
    }),
    ..._frames('wrGrowX', {
      'from': Styles(raw: {'transform': 'scaleX(0)'}),
    }),
    ..._frames('wrPop', {
      '0%': Styles(raw: {'opacity': '0', 'transform': 'scale(.2)'}),
      '70%': Styles(raw: {'opacity': '1', 'transform': 'scale(1.15)'}),
      '100%': Styles(raw: {'opacity': '1', 'transform': 'none'}),
    }),
    ..._frames('wrTurn', {
      'to': Styles(raw: {'transform': 'rotate(360deg)'}),
    }),
    ..._frames('wrMove', {
      'from': Styles(raw: {'left': 'var(--from)'}),
      'to': Styles(raw: {'left': 'var(--to)'}),
    }),

    // ---- Opening ------------------------------------------------------
    rule('.wr-open', {'display': 'flex', 'align-items': 'flex-end', 'justify-content': 'flex-end', 'gap': '3cqw'}),
    rule('.wr-open-year', {
      'font': "900 clamp(48px, min(15cqw, 26cqh), 260px)/0.78 'Archivo','Geist',sans-serif",
      'font-stretch': '125%',
      'letter-spacing': '-0.05em',
      'color': 'transparent',
      '-webkit-text-stroke': 'max(1.5px, .18cqw) var(--fg)',
    }),
    ..._on('.wr-open-year', {'animation': 'wrIn .8s cubic-bezier(.2,.8,.2,1) .45s both'}),
    rule('.wr-chev', {
      'position': 'relative',
      'flex': 'none',
      'width': 'clamp(54px, min(11cqw, 19cqh), 190px)',
      'aspect-ratio': '10 / 12',
    }),
    rule('.wr-chev i', {
      'position': 'absolute',
      'left': '0',
      'width': '100%',
      'height': '30%',
      'background': 'var(--fg)',
      'clip-path': 'polygon(34% 0, 100% 0, 66% 100%, 0 100%)',
    }),
    rule('.wr-chev i:nth-child(1)', {'top': '0'}),
    rule('.wr-chev i:nth-child(2)', {'top': '35%', 'left': '-30%', 'background': '#FFFFFF'}),
    rule('.wr-chev i:nth-child(3)', {'top': '70%'}),
    ..._on('.wr-chev i', {
      'animation': 'wrStack .7s cubic-bezier(.3,.9,.3,1) both',
      'animation-delay': 'var(--d, 0ms)',
    }),

    // ---- Stars: blocks ------------------------------------------------
    // Eight rows of squares: the width is capped so they fit the height.
    rule('.wr-blocks', {
      'max-width': 'min(100%, 66cqh)',
      'display': 'grid',
      'grid-template-columns': 'repeat(12, 1fr)',
      'gap': '.6cqw',
      'align-items': 'end',
    }),
    rule('.wr-col', {'display': 'flex', 'flex-direction': 'column-reverse', 'gap': '.6cqw'}),
    rule('.wr-col i', {
      'display': 'block',
      'aspect-ratio': '1',
      'border-radius': '20%',
      'background': 'color-mix(in srgb, var(--fg) 26%, transparent)',
    }),
    rule('.wr-col.hot i', {'background': 'var(--pop)'}),
    ..._on('.wr-col i', {
      'animation': 'wrStack .55s cubic-bezier(.3,.9,.3,1) both',
      'animation-delay': 'calc(650ms + var(--d, 0ms))',
    }),

    // ---- Shipping: bars along the year --------------------------------
    rule('.wr-timeline', {'display': 'flex', 'flex-direction': 'column', 'gap': '6px'}),
    rule('.wr-ticks', {'position': 'relative', 'height': 'min(34cqh, 30cqw)', 'border-bottom': '3px solid var(--fg)'}),
    rule('.wr-ticks i', {
      'position': 'absolute',
      'bottom': '0',
      'width': 'max(6px, 1cqw)',
      'transform': 'translateX(-50%)',
      'height': '58%',
      'border-radius': '99px 99px 0 0',
      'background': 'var(--fg)',
      'transform-origin': 'bottom',
    }),
    rule('.wr-ticks i.major', {'height': '100%', 'background': 'var(--pop)'}),
    ..._on('.wr-ticks i', {
      'animation': 'wrTick .5s cubic-bezier(.2,1.4,.3,1) both',
      'animation-delay': 'calc(650ms + var(--d, 0ms))',
    }),
    ..._frames('wrTick', {
      'from': Styles(raw: {'transform': 'translateX(-50%) scaleY(0)'}),
    }),
    rule('.wr-months', {'display': 'grid', 'grid-template-columns': 'repeat(12, 1fr)'}),

    // ---- Commits: the year as squares ---------------------------------
    rule('.wr-heats', {
      'max-width': 'min(100%, 78cqh)',
      'display': 'flex',
      'flex-direction': 'column',
      'gap': 'clamp(8px, 1.4cqw, 20px)',
    }),
    rule('.wr-heat', {
      'flex': '1',
      'min-width': '0',
      'display': 'grid',
      'grid-auto-flow': 'column',
      'grid-template-rows': 'repeat(7, 1fr)',
      'grid-auto-columns': '1fr',
      'gap': '.35cqw',
    }),
    rule('.wr-heat i', {
      'display': 'block',
      'aspect-ratio': '1',
      'border-radius': '22%',
      'background': 'color-mix(in srgb, var(--fg) 14%, transparent)',
    }),
    rule('.wr-heat i.gap', {'background': 'none'}),
    rule('.wr-heat i.later', {
      'background': 'none',
      'box-shadow': 'inset 0 0 0 1px color-mix(in srgb, var(--fg) 22%, transparent)',
    }),
    rule('.wr-heat i.l1', {'background': 'color-mix(in srgb, var(--pop) 38%, transparent)'}),
    rule('.wr-heat i.l2', {'background': 'color-mix(in srgb, var(--pop) 60%, transparent)'}),
    rule('.wr-heat i.l3', {'background': 'color-mix(in srgb, var(--pop) 82%, transparent)'}),
    rule('.wr-heat i.l4', {'background': 'var(--pop)'}),
    ..._on('.wr-heat i:not(.gap)', {
      'animation': 'wrPop .4s ease both',
      'animation-delay': 'calc(650ms + var(--d, 0ms))',
    }),

    // ---- Downloads: bars ----------------------------------------------
    rule('.wr-bars', {
      'height': 'min(38cqh, 34cqw)',
      'display': 'flex',
      'align-items': 'flex-end',
      'gap': '.5cqw',
      'border-bottom': '3px solid var(--fg)',
    }),
    rule('.wr-bars i', {
      'flex': '1',
      'border-radius': '.4cqw .4cqw 0 0',
      'background': 'var(--fg)',
      'transform-origin': 'bottom',
    }),
    rule('.wr-bars i.hot', {'background': 'var(--pop)'}),
    ..._on('.wr-bars i', {
      'animation': 'wrGrowY .7s cubic-bezier(.2,1.2,.3,1) both',
      'animation-delay': 'calc(650ms + var(--d, 0ms))',
    }),

    // ---- Standing: the track ------------------------------------------
    rule('.wr-track', {
      'display': 'flex',
      'flex-direction': 'column',
      'gap': '10px',
      '--dot': 'clamp(28px, 5.4cqw, 84px)',
    }),
    rule('.wr-track-line', {
      'position': 'relative',
      'height': 'var(--dot)',
      'margin': '0 calc(var(--dot) / 2)',
      'background': 'linear-gradient(var(--fg), var(--fg)) center / 100% 4px no-repeat',
    }),
    rule('.wr-was, .wr-now', {
      'position': 'absolute',
      'top': '0',
      'width': 'var(--dot)',
      'height': 'var(--dot)',
      'margin-left': 'calc(var(--dot) / -2)',
      'border-radius': '50%',
    }),
    rule('.wr-was', {'background': 'var(--bg)', 'box-shadow': 'inset 0 0 0 3px var(--fg)'}),
    rule('.wr-now', {'left': 'var(--to)', 'background': 'var(--pop)'}),
    ..._on('.wr-now', {'animation': 'wrMove 1.3s cubic-bezier(.6,0,.2,1) 700ms both'}),
    rule('.wr-track-ends', {'display': 'flex', 'justify-content': 'space-between'}),

    // ---- Verdict: the seal --------------------------------------------
    rule('.wr-chart > .wr-seal', {
      'flex': 'none',
      'width': 'min(38cqh, 34cqw)',
      'aspect-ratio': '1',
      'background': 'var(--pop)',
      'clip-path':
          'polygon(50% 0,58% 13%,71% 5%,74% 20%,89% 18%,85% 33%,99% 39%,89% 50%,99% 61%,85% 67%,89% 82%,74% 80%,71% 95%,58% 87%,50% 100%,42% 87%,29% 95%,26% 80%,11% 82%,15% 67%,1% 61%,11% 50%,1% 39%,15% 33%,11% 18%,26% 20%,29% 5%,42% 13%)',
    }),
    ..._on('.wr-seal', {'animation': 'wrPop .7s ease .6s both, wrTurn 26s linear infinite'}),
    // A hard year is told plainly: no seal, and the verdict isn't dressed up.
    rule('.wr-s-verdict.plain .wr-seal', {'display': 'none'}),

    // ---- Narrow screens: the floor stacks, picture above facts --------
    below(760, [
      rule('.wr-floor', {'grid-template-columns': 'minmax(0, 1fr)', 'gap': '20px 0'}),
      rule('.wr-chart', {'order': '-1'}),
      rule('.wr-say', {'font-size': 'clamp(34px, 11.5cqw, 64px)', 'max-width': 'none'}),
      rule('.wr-heats', {'max-width': '100%'}),
      rule('.wr-heat', {'gap': '.6cqw'}),
      rule('.wr-blocks', {'max-width': '100%', 'gap': '1.2cqw'}),
      rule('.wr-col', {'gap': '1.2cqw'}),
      rule('.wr-bars', {'gap': '1cqw', 'height': '30cqh'}),
      rule('.wr-ticks', {'height': '26cqh'}),
      rule('.wr-ticks i', {'width': '9px'}),
      rule('.wr-chart > .wr-seal', {'width': '52cqw'}),
    ]),
    css.media(MediaQuery.raw('(prefers-reduced-motion: reduce)'), [
      rule('.wr-slide :not(.wr-dash > i), .wr-slide', {'animation': 'none !important'}),
    ]),
  ];
}

/// One slide of a head to head: who leads, said in a sentence, over the
/// two projects' numbers and bars.
class DuelSlideView extends StatelessComponent {
  const DuelSlideView({
    required this.slide,
    required this.duel,
    required this.index,
    required this.current,
    this.previous,
    this.older,
    this.move = 0,
    this.chrome = const [],
    super.key,
  });

  final StorySlide slide;
  final WrappedDuel duel;
  final int index, current;
  final int? previous, older;
  final int move;

  /// The bars over the slide, drawn in its colors: see `StoryStage`.
  final List<Component> chrome;

  @override
  Component build(BuildContext context) {
    final a = duel.a, b = duel.b;
    final (sa, sb) = duel.score;
    final round = roundOf(slide);
    final say = duelSayOf(slide, duel);
    final copy = duelCopyOf(slide, a, b);
    final bars = duelBarsOf(slide, a, b);
    final result = slide == StorySlide.verdict;
    final winner = result ? (sa == sb ? null : (sa > sb ? 0 : 1)) : (round == null ? null : duel.winner(round));
    return _slide(
      slide: slide,
      state: _state(index, current, previous, older, move),
      current: index == current,
      chrome: chrome,
      extra: ' wr-duel',
      before: say.before,
      big: say.big,
      after: say.after,
      facts: [
        if (round != null) copy.label,
        if (slide == StorySlide.opening) 'Two projects, the same ${a.year}, round by round.',
        if (result) '${sa + sb} rounds decided, of ${duel.rounds.length}.',
      ],
      chart: slide == StorySlide.opening
          ? null
          : div(classes: 'wr-sides', [
              _side(a.name, result ? '$sa' : copy.a, 0, winner, result ? _share(sa, sb) : bars?.$1),
              _side(b.name, result ? '$sb' : copy.b, 1, winner, result ? _share(sb, sa) : bars?.$2),
            ]),
    );
  }

  static double _share(int mine, int theirs) => math.max(mine, theirs) == 0 ? 0 : mine / math.max(mine, theirs);

  Component _side(String name, String value, int side, int? winner, double? bar) => div(
    classes: 'wr-side${winner == side ? ' won' : ''}',
    styles: _delay(side * 200),
    [
      span(classes: 'wr-side-name', [.text(name)]),
      span(classes: 'wr-side-bar', [
        i(styles: Styles(raw: {'width': '${math.max(1.5, (bar ?? 0) * 100).toStringAsFixed(1)}%'}), []),
      ]),
      span(classes: 'wr-side-num', [.text(value)]),
    ],
  );

  @css
  static List<StyleRule> get styles => [
    // Name, bar and number on one line, the two rows sharing columns.
    rule('.wr-sides', {
      'display': 'grid',
      'grid-template-columns': 'max-content minmax(0, 1fr) max-content',
      'gap': '14px 18px',
    }),
    rule('.wr-side', {
      'display': 'grid',
      'grid-column': '1 / -1',
      'grid-template-columns': 'subgrid',
      'align-items': 'center',
    }),
    rule('.wr-side-name', {
      'max-width': '22cqw',
      'font': "700 clamp(14px, 1.7cqw, 24px)/1.1 'Archivo','Geist',sans-serif",
      'overflow': 'hidden',
      'text-overflow': 'ellipsis',
      'white-space': 'nowrap',
    }),
    rule('.wr-side-bar', {
      'height': 'clamp(18px, 3.4cqh, 40px)',
      'border-radius': '4px',
      'background': 'color-mix(in srgb, var(--fg) 14%, transparent)',
      'overflow': 'hidden',
    }),
    rule('.wr-side-bar i', {
      'display': 'block',
      'height': '100%',
      'background': 'var(--fg)',
      'transform-origin': 'left',
    }),
    rule('.wr-side.won .wr-side-bar i', {'background': 'var(--pop)'}),
    rule('.wr-side-num', {
      'font': "900 clamp(20px, 3cqw, 44px)/1 'Archivo','Geist',sans-serif",
      'font-stretch': '125%',
      'font-variant-numeric': 'tabular-nums',
      'text-align': 'right',
      'opacity': '.6',
    }),
    rule('.wr-side.won .wr-side-num', {'opacity': '1'}),
    ..._on('.wr-side', {
      'animation': 'wrIn .5s cubic-bezier(.2,.8,.2,1) both',
      'animation-delay': 'calc(600ms + var(--d, 0ms))',
    }),
    ..._on('.wr-side-bar i', {
      'animation': 'wrGrowX .9s cubic-bezier(.2,.9,.2,1) both',
      'animation-delay': 'calc(800ms + var(--d, 0ms))',
    }),
    below(760, [
      rule('.wr-side-name', {'max-width': '30cqw'}),
    ]),
  ];
}
