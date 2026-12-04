import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

import '../../components/layout/brand_mark.dart';
import '../../styles/css.dart';

/// The 1200×630 picture a profile link unfurls to. It is part of the profile
/// page but never shown there: `tool/hof_og.mjs` sets `data-og` on `<html>`
/// in headless Chrome, which puts it over the page, and screenshots it.
class HofOgCard extends StatelessComponent {
  const HofOgCard({
    required this.year,
    required this.name,
    required this.category,
    required this.text,
    this.sub,
    this.imageUrl,
    this.initials = '',
    this.color = 'var(--surface2)',
    this.round = false,
    this.memorial = false,
    super.key,
  });

  final int year;
  final String name;

  /// The line under the name: a handle or a repo owner.
  final String? sub;
  final String category;

  /// The tagline or the editors' reason.
  final String text;
  final String? imageUrl;

  /// Shown on a [color] tile when there is no image.
  final String initials;
  final String color;

  /// A portrait (round) rather than a logo.
  final bool round;
  final bool memorial;

  @override
  Component build(BuildContext context) {
    final img = imageUrl;
    return div(
      classes: memorial ? 'hof-og memorial' : 'hof-og',
      attributes: {'aria-hidden': 'true'},
      [
        div(classes: 'hof-og-top', [
          div(classes: 'hof-og-brand', [
            const BrandMark(size: 44),
            span([.text('Flutterverse')]),
          ]),
          span(classes: 'hof-og-edition', [.text('Hall of Fame $year')]),
        ]),
        div(classes: 'hof-og-id', [
          div(
            classes: round ? 'hof-og-pic round' : 'hof-og-pic',
            styles: Styles(
              raw: {'background': img == null ? color : '$color url($img) center/cover no-repeat'},
            ),
            [if (img == null) .text(initials)],
          ),
          div(classes: 'hof-og-who', [
            span(classes: 'hof-og-cat', [.text(category)]),
            span(classes: 'hof-og-name', [.text(name)]),
            if (sub case final s?) span(classes: 'hof-og-sub', [.text(s)]),
          ]),
        ]),
        p(classes: 'hof-og-text', [.text(text)]),
      ],
    );
  }

  @css
  static List<StyleRule> get styles => [
    rule('.hof-og', {'display': 'none'}),
    rule('html[data-og] .hof-og', {
      'display': 'flex',
      'flex-direction': 'column',
      'justify-content': 'space-between',
      'position': 'fixed',
      'top': '0',
      'left': '0',
      'z-index': '2147483647',
      'width': '1200px',
      'height': '630px',
      'box-sizing': 'border-box',
      'padding': '56px 72px 60px',
      'background': 'var(--bg)',
      'color': 'var(--ink)',
      'border-bottom': '14px solid #FFC83D',
    }),
    rule('.hof-og-top', {'display': 'flex', 'justify-content': 'space-between', 'align-items': 'center'}),
    rule('.hof-og-brand', {
      'display': 'flex',
      'align-items': 'center',
      'gap': '14px',
      'font-size': '30px',
      'font-weight': '600',
      'letter-spacing': '-0.02em',
    }),
    rule('.hof-og-edition', {
      'font': mono(22),
      'letter-spacing': '0.08em',
      'text-transform': 'uppercase',
      'color': 'var(--warn)',
    }),
    rule('.hof-og-id', {'display': 'flex', 'align-items': 'center', 'gap': '40px'}),
    rule('.hof-og-pic', {
      'width': '176px',
      'height': '176px',
      'flex-shrink': '0',
      'border-radius': '24px',
      'box-shadow': '0 0 0 2px var(--line)',
      'display': 'grid',
      'place-items': 'center',
      'color': '#FFFFFF',
      'font': mono(64, weight: 600),
    }),
    rule('.hof-og-pic.round', {'border-radius': '50%'}),
    rule('.hof-og-who', {
      'display': 'flex',
      'flex-direction': 'column',
      'align-items': 'flex-start',
      'gap': '10px',
      'min-width': '0',
    }),
    rule('.hof-og-cat', {
      'font': mono(22),
      'letter-spacing': '0.06em',
      'text-transform': 'uppercase',
      'padding': '8px 18px',
      'border-radius': '999px',
      'background': 'var(--accent-soft)',
      'color': 'var(--accent)',
    }),
    rule('.hof-og-name', {
      'font-size': '64px',
      'line-height': '1.05',
      'font-weight': '600',
      'letter-spacing': '-0.03em',
      'overflow-wrap': 'anywhere',
    }),
    rule('.hof-og-sub', {'font': mono(26, weight: 400), 'color': 'var(--muted)'}),
    rule('.hof-og-text', {
      'margin': '0',
      'font-size': '30px',
      'line-height': '1.4',
      'color': 'var(--muted)',
      'text-wrap': 'pretty',
      'display': '-webkit-box',
      '-webkit-line-clamp': '3',
      '-webkit-box-orient': 'vertical',
      'overflow': 'hidden',
    }),
    rule('.hof-og.memorial .hof-og-pic', {'filter': 'grayscale(1)'}),
    rule('.hof-og.memorial .hof-og-cat', {
      'background': 'transparent',
      'color': 'var(--ink)',
      'box-shadow': 'inset 0 0 0 2px var(--line)',
    }),
  ];
}
