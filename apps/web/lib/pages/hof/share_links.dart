import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

import '../../components/layout/seo.dart';
import '../../styles/css.dart';
import '../wrapped/share_logos.dart';
import '../wrapped/share_targets.dart';
import 'hof_share.dart';

/// One link per platform that opens its compose page with [share]'s caption
/// and profile link filled in. Plain links, so they work without script.
///
/// Each is the platform's mark on its own color. On a card they are small;
/// [large] is the profile page's row.
class ShareLinks extends StatelessComponent {
  const ShareLinks({required this.share, required this.name, this.large = false, super.key});

  final HofShare share;

  /// Who or what is shared, for the links' accessible names.
  final String name;
  final bool large;

  @override
  Component build(BuildContext context) {
    final link = pageUrl(share.path);
    return div(classes: large ? 'hof-share large' : 'hof-share', [
      if (!large) span(classes: 'hof-share-label', [.text('Share')]),
      for (final t in hofShareTargets) _target(t, t.compose(text: share.caption, link: link)),
    ]);
  }

  Component _target(ShareTarget target, Uri compose) {
    final logo = logoOf(target);
    final glyph = shareGlyph(target);
    return a(
      href: compose.toString(),
      target: Target.blank,
      classes: 'hof-share-to',
      attributes: {'rel': 'noopener', 'aria-label': 'Share $name on ${target.label}', 'title': target.label},
      styles: Styles(raw: {'background': logo.bg, 'color': logo.fg}),
      [
        svg(
          viewBox: glyph.viewBox,
          width: (large ? 18 : 14).px,
          height: (large ? 18 : 14).px,
          attributes: {'aria-hidden': 'true'},
          [
            path(d: glyph.path, attributes: {'style': 'fill:currentColor'}, []),
          ],
        ),
      ],
    );
  }

  @css
  static List<StyleRule> get styles => [
    rule('.hof-share', {'display': 'flex', 'align-items': 'center', 'gap': '6px'}),
    rule('.hof-share-label', {
      'font': mono(11),
      'letter-spacing': '0.06em',
      'text-transform': 'uppercase',
      'color': 'var(--muted)',
      'margin-right': '4px',
    }),
    rule('.hof-share-to', {
      'width': '32px',
      'height': '32px',
      'display': 'grid',
      'place-items': 'center',
      'flex-shrink': '0',
      'border-radius': '8px',
      'transition': 'transform .15s, filter .15s',
    }),
    rule('.hof-share-to:hover, .hof-share-to:active', {'transform': 'scale(.95)', 'filter': 'brightness(1.12)'}),
    rule('.hof-share.large', {'gap': '8px'}),
    rule('.hof-share.large .hof-share-to', {
      'width': '56px',
      'height': '44px',
      'border-radius': '12px',
    }),
  ];
}
