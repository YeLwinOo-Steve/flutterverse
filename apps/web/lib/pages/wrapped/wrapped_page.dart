import 'package:fv_core/fv_core.dart';
import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

import '../../styles/css.dart';
import 'story_data.dart';
import 'wrapped_finder.dart';
import 'wrapped_story.dart';

/// `/wrapped`: what Wrapped is, the search, and the featured years. Only
/// the search and its sample canvas are an island; the rest is static so
/// the page reads (and links) without script.
class WrappedPage extends StatelessComponent {
  const WrappedPage({required this.index, super.key});

  final WrappedIndex index;

  /// How many featured years the page links to.
  static const featured = 24;

  @override
  Component build(BuildContext context) {
    final paged = [
      for (final e in index.entries)
        if (e.page) e,
    ];
    final titled = [
      for (final e in paged)
        if (e.title != null) e,
    ];
    // Titled years first: they're the ones worth opening.
    final shown = [...titled, ...paged.where((e) => e.title == null)].take(featured).toList();
    return div(classes: 'wr-land', [
      header(classes: 'wr-land-head', [
        span(classes: 'eyebrow accent', [.text('Flutterverse Wrapped ${index.year}')]),
        h1(classes: 'page-title', [.text('A year of open source, told in seven slides.')]),
        p(classes: 'lede', [
          .text(
            'Stars gained, releases shipped, commits and downloads for every tracked Flutter and Dart '
            'project, told as a short story with a card to share. Data through ${fullDate(DateTime.parse('${index.through}T00:00:00Z'))}.',
          ),
        ]),
      ]),
      WrappedFinder(year: index.year, demo: (titled.firstOrNull ?? paged.firstOrNull)?.id),
      if (shown.isNotEmpty)
        section(classes: 'wr-feat', [
          h2(classes: 'section-title', [.text('Years worth opening')]),
          ul(classes: 'wr-feat-list', [
            for (final e in shown)
              li([
                a(href: '/wrapped/${e.id}/', [
                  span(classes: 'name', [.text(e.name)]),
                  span(classes: 'title', [.text(e.title?.label ?? '${index.year}')]),
                ]),
              ]),
          ]),
        ]),
      section(classes: 'wr-how', [
        h2(classes: 'section-title', [.text('How it’s counted')]),
        ul([
          li([
            .text('Stars are the ones a repo still holds, by the day each was given. Unstarred ones aren’t counted.'),
          ]),
          li([
            .text('Releases come from pub.dev’s version list; commits and downloads from the daily Flutterverse data.'),
          ]),
          li([
            .text('Packages that share one repo don’t get that repo’s stars or commits: those belong to all of them.'),
          ]),
          li([
            .text(
              'A missing number is left out, never shown as zero. A project with little data gets a shorter story.',
            ),
          ]),
        ]),
      ]),
    ]);
  }

  @css
  static List<StyleRule> get styles => [
    rule('.wr-land', {'display': 'flex', 'flex-direction': 'column', 'gap': '40px'}),
    rule('.wr-land-head', {'display': 'flex', 'flex-direction': 'column', 'gap': '12px', 'max-width': '720px'}),
    rule('.wr-feat, .wr-how', {'display': 'flex', 'flex-direction': 'column', 'gap': '16px'}),
    rule('.wr-feat-list', {
      'list-style': 'none',
      'margin': '0',
      'padding': '0',
      'display': 'grid',
      'grid-template-columns': 'repeat(auto-fill, minmax(220px, 1fr))',
      'gap': '8px',
    }),
    rule('.wr-feat-list a', {
      'display': 'flex',
      'align-items': 'baseline',
      'justify-content': 'space-between',
      'gap': '12px',
      'padding': '12px 14px',
      'border': '1px solid var(--line)',
      'border-radius': '2px',
      'background': 'var(--surface)',
      'color': 'var(--ink)',
    }),
    rule('.wr-feat-list a:hover', {'border-color': 'var(--ink)'}),
    rule('.wr-feat-list .name', {
      'font-weight': '500',
      'min-width': '0',
      'overflow': 'hidden',
      'text-overflow': 'ellipsis',
      'white-space': 'nowrap',
    }),
    rule('.wr-feat-list .title', {'font': mono(12), 'color': 'var(--accent)', 'white-space': 'nowrap'}),
    rule('.wr-how ul', {
      'margin': '0',
      'padding-left': '18px',
      'display': 'flex',
      'flex-direction': 'column',
      'gap': '8px',
      'max-width': '720px',
      'color': 'var(--muted)',
      'font-size': '15px',
      'line-height': '1.5',
    }),
    below(640, [
      rule('.wr-land .page-title', {'font-size': '34px'}),
    ]),
  ];
}

/// `/wrapped/<id>`: one project's story. Under the stage, which covers the
/// screen once the script runs, is the same year in plain words, for readers
/// and crawlers without script.
class WrappedStoryPage extends StatelessComponent {
  const WrappedStoryPage({required this.report, super.key});

  final WrappedReport report;

  @override
  Component build(BuildContext context) {
    final r = report;
    final slides = [
      for (final s in slidesOf(r))
        if (s != StorySlide.opening && s != StorySlide.card) s,
    ];
    return div(classes: 'wr-plain', [
      header(classes: 'wr-land-head', [
        span(classes: 'eyebrow accent', [.text('Flutterverse Wrapped ${r.year}')]),
        h1(classes: 'page-title', [.text('${r.name} in ${r.year}')]),
        p(classes: 'lede', [.text('${coverage(r)}. ${r.title == null ? '' : '${r.title!.label}: ${r.title!.blurb}'}')]),
      ]),
      dl(classes: 'wr-plain-list', [
        for (final slide in slides)
          () {
            final copy = copyOf(slide, r);
            return div([
              dt([.text(copy.label)]),
              dd([
                b([.text(copy.big)]),
                for (final line in copy.lines) span([.text(line)]),
              ]),
            ]);
          }(),
      ]),
      p([
        a(classes: 'link-more', href: '/p/${r.id}/', [.text('${r.name}’s full stats →')]),
      ]),
      WrappedStory(report: r),
    ]);
  }

  @css
  static List<StyleRule> get styles => [
    rule('.wr-plain', {'display': 'flex', 'flex-direction': 'column', 'gap': '32px', 'max-width': '720px'}),
    rule('.wr-plain-list', {'margin': '0', 'display': 'flex', 'flex-direction': 'column'}),
    rule('.wr-plain-list > div', {
      'display': 'flex',
      'flex-direction': 'column',
      'gap': '6px',
      'padding': '16px 0',
      'border-top': '1px solid var(--line)',
    }),
    rule('.wr-plain-list dt', {'font': mono(12), 'color': 'var(--muted)'}),
    rule('.wr-plain-list dd', {'margin': '0', 'display': 'flex', 'flex-direction': 'column', 'gap': '4px'}),
    rule('.wr-plain-list b', {'font-size': '28px', 'font-weight': '600', 'letter-spacing': '-0.02em'}),
    rule('.wr-plain-list span', {'color': 'var(--muted)', 'font-size': '15px'}),
  ];
}
