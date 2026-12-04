import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

import '../../components/layout/seo.dart';
import '../../components/ui/copy_button.dart';
import '../../styles/css.dart';
import 'hof_share.dart';
import 'share_links.dart';

/// `/hall-of-fame/dev/<handle>` and `/hall-of-fame/project/<id>`: one
/// inductee's [card] with the ways to share it. The page exists so a shared
/// link has its own title and preview image ([og], a `HofOgCard`).
class HofProfilePage extends StatelessComponent {
  const HofProfilePage({
    required this.year,
    required this.name,
    required this.share,
    required this.card,
    required this.og,
    super.key,
  });

  final int year;
  final String name;
  final HofShare share;
  final Component card;
  final Component og;

  @override
  Component build(BuildContext context) {
    return div(classes: 'hof-profile', [
      a(href: '/hall-of-fame', classes: 'link-more', [.text('← Hall of Fame')]),
      div(classes: 'hof-profile-head', [
        span(classes: 'eyebrow wide warn', styles: Styles(raw: {'font-size': '12px'}), [.text('Hall of Fame $year')]),
        h1(classes: 'page-title', [.text(name)]),
      ]),
      div(classes: 'hof-profile-body', [
        div(classes: 'hof-profile-card', [card]),
        div(classes: 'hof-profile-share', [
          h2(classes: 'hof-profile-title', [.text('Share this profile')]),
          p(classes: 'lede', [.text('The link shows up as a card with the name, award and picture.')]),
          ShareLinks(share: share, name: name, large: true),
          CopyButton(text: pageUrl(share.path), label: 'Copy link', event: 'hof_link_copy'),
          p(classes: 'hof-profile-caption', [.text('“${share.caption}”')]),
        ]),
      ]),
      og,
    ]);
  }

  @css
  static List<StyleRule> get styles => [
    rule('.hof-profile', {'display': 'flex', 'flex-direction': 'column', 'gap': '24px'}),
    rule('.hof-profile-head', {
      'display': 'flex',
      'flex-direction': 'column',
      'gap': '8px',
      'padding-bottom': '24px',
      'border-bottom': '1px solid var(--line)',
    }),
    rule('.hof-profile-body', {
      'display': 'grid',
      'grid-template-columns': 'minmax(0,480px) minmax(0,360px)',
      'gap': '32px',
      'align-items': 'start',
    }),
    // A project card sits in a bordered grid on the main page; here it
    // stands alone.
    rule('.hof-profile-card > .inductee', {
      'border': '1px solid var(--line)',
      'border-radius': '2px',
      'background': 'var(--surface)',
    }),
    rule('.hof-profile-share', {
      'display': 'flex',
      'flex-direction': 'column',
      'align-items': 'flex-start',
      'gap': '16px',
    }),
    rule('.hof-profile-title', {'margin': '0', 'font-size': '20px', 'font-weight': '600', 'letter-spacing': '-0.02em'}),
    rule('.hof-profile-caption', {'margin': '0', 'font-size': '14px', 'line-height': '1.5', 'color': 'var(--muted)'}),
    below(900, [
      rule('.hof-profile-body', {'grid-template-columns': 'minmax(0,1fr)'}),
    ]),
  ];
}
