import 'package:fv_core/fv_core.dart';
import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

import '../../components/ui/icon.dart';
import '../../components/ui/icons.dart';
import '../../components/ui/seg_control.dart';
import '../../styles/css.dart';
import 'card_spec.dart';
import 'share_targets.dart';

/// What the person asked the card panel to do.
enum CardAction { share, download, copyImage, copyLink, copyBadge }

/// The story's last step: the card, the controls that change it, and the
/// ways to post it. It holds no state: the story owns the [spec] and draws
/// the card onto the `#wr-card` canvas.
class CardPanel extends StatelessComponent {
  const CardPanel({
    required this.report,
    required this.spec,
    required this.onSpec,
    required this.onAction,
    required this.onTarget,
    required this.caption,
    this.duel = false,
    this.shareSheet = false,
    this.notice,
    this.detailHref,
    super.key,
  });

  final WrappedReport report;
  final CardSpec spec;
  final void Function(CardSpec) onSpec;
  final void Function(CardAction) onAction;
  final void Function(ShareTarget) onTarget;

  /// The text that goes with the post, shown so it can be read first.
  final String caption;

  /// A head to head's card: only its size and colors can change.
  final bool duel;

  /// The browser has a share sheet, so offer it first.
  final bool shareSheet;

  /// A short confirmation, such as `Image copied`.
  final String? notice;

  /// The project's page on the site.
  final String? detailHref;

  @override
  Component build(BuildContext context) {
    final stats = statsOf(report), motifs = motifsOf(report);
    return section(classes: 'wr-panel', [
      div(classes: 'wr-preview ${spec.format.name}', [
        Component.element(
          tag: 'canvas',
          id: 'wr-card',
          // The size is stated here as well as set when drawing: a rebuild
          // would otherwise strip it, and a canvas whose size changes is
          // wiped.
          attributes: {
            'width': '${spec.format.width}',
            'height': '${spec.format.height}',
            'role': 'img',
            'aria-label': 'Share card: $caption',
          },
        ),
      ]),
      div(classes: 'wr-controls', [
        _group('Size', [
          SegControl<CardFormat>(
            label: 'Card size',
            options: [for (final f in CardFormat.values) (f, f.label)],
            selected: spec.format,
            onSelect: (f) => onSpec(spec.copyWith(format: f)),
          ),
          span(classes: 'wr-note', [.text('${spec.format.width} × ${spec.format.height} · ${spec.format.use}')]),
        ]),
        _group('Colors', [
          div(classes: 'wr-swatches', [
            for (final p in CardPalette.values)
              button(
                classes: 'wr-swatch${p == spec.palette ? ' on' : ''}',
                type: ButtonType.button,
                attributes: {'aria-pressed': '${p == spec.palette}', 'aria-label': '${p.label} colors'},
                styles: Styles(raw: {'background': p.bg, 'color': p.accent}),
                onClick: () => onSpec(spec.copyWith(palette: p)),
                [span([])],
              ),
          ]),
        ]),
        if (!duel && stats.length > 1)
          _group('Numbers (up to 3)', [
            div(classes: 'wr-chips', [
              for (final s in stats)
                button(
                  classes: 'chip${spec.stats.contains(s) ? ' on' : ''}',
                  type: ButtonType.button,
                  attributes: {'aria-pressed': '${spec.stats.contains(s)}'},
                  onClick: () => onSpec(spec.toggle(s)),
                  [.text(s.label)],
                ),
            ]),
          ]),
        if (!duel && motifs.length > 1)
          _group('Art', [
            SegControl<CardMotif>(
              label: 'Card art',
              options: [for (final m in motifs) (m, m.label)],
              selected: spec.motif,
              onSelect: (m) => onSpec(spec.copyWith(motif: m)),
            ),
          ]),
        div(classes: 'wr-actions', [
          if (shareSheet) _action(CardAction.share, 'Share', Icons.external, primary: true),
          _action(CardAction.download, 'Download PNG', Icons.download, primary: !shareSheet),
          _action(CardAction.copyImage, 'Copy image', Icons.copy),
          _action(CardAction.copyLink, 'Copy link', Icons.copy),
        ]),
        _group('Post the link to', [
          div(classes: 'wr-chips', [
            for (final t in ShareTarget.values)
              button(classes: 'chip', type: ButtonType.button, onClick: () => onTarget(t), [.text(t.label)]),
          ]),
          p(classes: 'wr-caption', [.text('“$caption”')]),
        ]),
        div(classes: 'wr-foot', [
          span(classes: 'wr-notice', attributes: {'aria-live': 'polite'}, [.text(notice ?? '')]),
          if (!duel)
            button(classes: 'wr-link', type: ButtonType.button, onClick: () => onAction(CardAction.copyBadge), [
              .text('Copy README badge'),
            ]),
          if (detailHref case final href?) a(classes: 'wr-link', href: href, [.text('${report.name} on Flutterverse')]),
          a(classes: 'wr-link', href: '/wrapped', [.text('Try another package')]),
        ]),
      ]),
    ]);
  }

  Component _group(String label, List<Component> children) => div(classes: 'wr-group', [
    span(classes: 'wr-group-label', [.text(label)]),
    ...children,
  ]);

  Component _action(CardAction action, String label, String icon, {bool primary = false}) => button(
    classes: 'btn small${primary ? ' primary' : ''}',
    type: ButtonType.button,
    onClick: () => onAction(action),
    [Icon(icon, size: 15), .text(label)],
  );

  @css
  static List<StyleRule> get styles => [
    rule('.wr-panel', {
      'position': 'absolute',
      // Under the top bar and on its margins, so the card's left edge and
      // the controls' right edge line up with the bar's two ends.
      'inset': 'var(--wr-head) 0 0',
      'z-index': '3',
      'overflow-y': 'auto',
      'padding': '12px var(--wr-side) 48px',
      'display': 'grid',
      'grid-template-columns': 'minmax(0,1.2fr) minmax(0,1fr)',
      'gap': '48px',
      'color': 'var(--ink)',
      'align-items': 'start',
      'animation': 'wrRise .7s cubic-bezier(.2,.8,.2,1) both',
    }),
    css.keyframes('wrRise', {
      'from': Styles(raw: {'opacity': '0', 'transform': 'translateY(36px)'}),
    }),
    rule('.wr-preview', {'display': 'flex', 'justify-content': 'flex-start', 'position': 'sticky', 'top': '0'}),
    rule('.wr-preview canvas', {
      'display': 'block',
      'max-width': '100%',
      'max-height': 'calc(100cqh - var(--wr-head) - 60px)',
      'border-radius': '6px',
      'box-shadow': '0 0 0 1px var(--line), 0 24px 80px rgba(0,0,0,.45)',
    }),
    // Every group is a label over its controls, the same distance apart,
    // with a rule between: one column, one rhythm.
    rule('.wr-controls', {'display': 'flex', 'flex-direction': 'column', 'min-width': '0'}),
    rule('.wr-controls > *', {'padding': '16px 0', 'border-top': '1px solid var(--line)'}),
    rule('.wr-controls > :first-child', {'padding-top': '0', 'border-top': '0'}),
    rule('.wr-group', {'display': 'flex', 'flex-direction': 'column', 'gap': '10px', 'align-items': 'flex-start'}),
    rule('.wr-group-label', {
      'font': mono(11),
      'letter-spacing': '0.08em',
      'text-transform': 'uppercase',
      'color': 'var(--muted)',
    }),
    rule('.wr-note, .wr-caption', {'font-size': '13px', 'color': 'var(--muted)'}),
    rule('.wr-caption', {'max-width': '52ch'}),
    rule('.wr-chips, .wr-actions, .wr-swatches', {'display': 'flex', 'flex-wrap': 'wrap', 'gap': '8px'}),
    rule('.wr-swatch', {
      'width': '40px',
      'height': '40px',
      'border-radius': '50%',
      'border': '1px solid var(--line)',
      'cursor': 'pointer',
      'display': 'grid',
      'place-items': 'center',
      'padding': '0',
    }),
    rule('.wr-swatch span', {'width': '12px', 'height': '12px', 'border-radius': '50%', 'background': 'currentColor'}),
    rule('.wr-swatch.on', {'outline': '2px solid var(--ink)', 'outline-offset': '2px'}),
    rule('.wr-foot', {
      'display': 'flex',
      'flex-wrap': 'wrap',
      'gap': '6px 18px',
      'align-items': 'center',
      'font-size': '14px',
      'padding-top': '4px',
    }),
    rule('.wr-notice', {'flex-basis': '100%', 'min-height': '20px', 'color': 'var(--accent)', 'font': mono(12)}),
    rule('.wr-link', {
      'background': 'none',
      'border': '0',
      'padding': '0',
      'font-size': '14px',
      'color': 'var(--ink)',
      'text-decoration': 'underline',
      'text-underline-offset': '3px',
      'cursor': 'pointer',
    }),
    below(860, [
      rule('.wr-panel', {
        'grid-template-columns': 'minmax(0,1fr)',
        'gap': '24px',
        'padding': '4px var(--wr-side) 32px',
      }),
      rule('.wr-preview', {'position': 'static', 'justify-content': 'center'}),
      rule('.wr-preview canvas', {'max-height': '46dvh'}),
    ]),
    css.media(MediaQuery.raw('(prefers-reduced-motion: reduce)'), [
      rule('.wr-panel', {'animation': 'none'}),
    ]),
  ];
}
