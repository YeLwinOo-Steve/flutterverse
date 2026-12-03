import 'package:fv_core/fv_core.dart';
import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

import '../../components/ui/icon.dart';
import '../../components/ui/icons.dart';
import '../../styles/css.dart';
import 'card_spec.dart';
import 'share_logos.dart';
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
    final format = spec.format;
    return section(classes: 'wr-panel', [
      div(classes: 'wr-preview ${format.name}', [
        Component.element(
          tag: 'canvas',
          id: 'wr-card',
          // The size is stated here as well as set when drawing: a rebuild
          // would otherwise strip it, and a canvas whose size changes is
          // wiped.
          attributes: {
            'width': '${format.width}',
            'height': '${format.height}',
            'role': 'img',
            'aria-label': 'Share card: $caption',
          },
        ),
        span(classes: 'wr-preview-note', [.text('${format.width} × ${format.height} · ${format.use}')]),
      ]),
      // The options scroll; the ways to send the card stay put under them.
      div(classes: 'wr-sheet', [
        div(classes: 'wr-scroll', [
          h3(classes: 'wr-sheet-title', [.text('Make it yours')]),
          // Size and colors share a line where there is room for both.
          div(classes: 'wr-pair', [
            _row('Size', format.label, [
              for (final f in CardFormat.values)
                _option(f.label, f == format, () => onSpec(spec.copyWith(format: f)), shape: f.name),
            ]),
            _row('Colors', spec.palette.label, [
              for (final p in CardPalette.values)
                button(
                  classes: 'wr-swatch${p == spec.palette ? ' on' : ''}',
                  type: ButtonType.button,
                  attributes: {'aria-pressed': '${p == spec.palette}', 'aria-label': '${p.label} colors'},
                  // The card in small: its ground, and the panel its art sits on.
                  styles: Styles(raw: {'background': 'linear-gradient(90deg, ${p.bg} 58%, ${p.accent} 58%)'}),
                  onClick: () => onSpec(spec.copyWith(palette: p)),
                  [],
                ),
            ]),
          ]),
          if (!duel && motifs.length > 1)
            _row('Art', spec.motif.label, classes: 'wr-arts', [for (final m in motifs) _art(m)]),
          if (!duel && stats.length > 1)
            _row('Numbers', '${spec.stats.length} of ${stats.length < 3 ? stats.length : 3}', [
              for (final s in stats)
                _option(s.label, spec.stats.contains(s), () => onSpec(spec.toggle(s)), check: true),
            ]),
          div(classes: 'wr-foot', [
            if (!duel)
              button(classes: 'wr-link', type: ButtonType.button, onClick: () => onAction(CardAction.copyBadge), [
                .text('Copy README badge'),
              ]),
            if (detailHref case final href?)
              a(classes: 'wr-link', href: href, [.text('${report.name} on Flutterverse')]),
            a(classes: 'wr-link', href: '/wrapped', [.text('Try another package')]),
          ]),
        ]),
        div(classes: 'wr-dock', [
          h3(classes: 'wr-sheet-title', [.text('Share it')]),
          span(classes: 'wr-notice', attributes: {'aria-live': 'polite'}, [.text(notice ?? '')]),
          div(classes: 'wr-send-row', [
            if (shareSheet)
              _action(CardAction.share, 'Share', null, Icons.external, primary: true)
            else
              _action(CardAction.download, 'Download PNG', null, Icons.download, primary: true),
            if (shareSheet) _action(CardAction.download, 'Download', 'PNG', Icons.download),
            _action(CardAction.copyImage, 'Copy image', 'Image', Icons.copy),
            _action(CardAction.copyLink, 'Copy link', 'Link', Icons.link),
          ]),
          span(classes: 'wr-row-label', [.text('Post the link to')]),
          div(classes: 'wr-targets', [for (final t in ShareTarget.values) _target(t)]),
          p(classes: 'wr-caption', [.text('“$caption”')]),
        ]),
      ]),
    ]);
  }

  /// A platform's button: its mark, on its own color.
  Component _target(ShareTarget target) {
    final logo = logoOf(target);
    return button(
      classes: 'wr-target',
      type: ButtonType.button,
      attributes: {'aria-label': 'Post to ${target.label}', 'title': target.label},
      styles: Styles(raw: {'background': logo.bg, 'color': logo.fg}),
      onClick: () => onTarget(target),
      [
        svg(
          viewBox: '0 0 24 24',
          width: 18.px,
          height: 18.px,
          attributes: {'aria-hidden': 'true'},
          [
            path(d: logo.path, attributes: {'style': 'fill:currentColor'}, []),
          ],
        ),
      ],
    );
  }

  /// One choice: what it sets and what it is set to on the left, the
  /// options on the right.
  Component _row(String label, String value, List<Component> options, {String? classes}) => div(classes: 'wr-row', [
    div(classes: 'wr-row-head', [
      span(classes: 'wr-row-label', [.text(label)]),
      span(classes: 'wr-row-value', [.text(value)]),
    ]),
    div(classes: ['wr-opts', ?classes].join(' '), attributes: {'role': 'group', 'aria-label': label}, options),
  ]);

  /// A card art, shown as a small picture of itself in the card's colors.
  Component _art(CardMotif motif) {
    final on = motif == spec.motif;
    return button(
      classes: 'wr-art${on ? ' on' : ''}',
      type: ButtonType.button,
      attributes: {'aria-pressed': '$on'},
      styles: Styles(raw: {'--art-bg': spec.palette.accent, '--art-fg': spec.palette.bg}),
      onClick: () => onSpec(spec.copyWith(motif: motif)),
      [
        span(classes: 'wr-art-pic ${motif.name}', [
          switch (motif) {
            CardMotif.ring => i([]),
            // Months of stars, as columns.
            CardMotif.line => span([
              for (final h in const [35, 55, 45, 80, 100, 60, 70]) i(styles: Styles(raw: {'height': '$h%'}), []),
            ]),
            // Weeks of commits, some busier than others.
            CardMotif.heat => span([
              for (final o in const [2, 6, 3, 9, 4, 2, 7, 5, 9, 3, 6, 2, 8, 4, 9, 6, 3, 7, 2, 5, 8])
                i(styles: Styles(raw: {'opacity': '.$o'}), []),
            ]),
          },
        ]),
        span(classes: 'wr-art-name', [.text(motif.label)]),
      ],
    );
  }

  /// An option that is on or off. [shape] draws a card size's outline
  /// beside it; [check] ticks it when it is one of several that can be on.
  Component _option(String label, bool on, void Function() onClick, {String? shape, bool check = false}) => button(
    classes: 'wr-opt${on ? ' on' : ''}',
    type: ButtonType.button,
    attributes: {'aria-pressed': '$on'},
    onClick: onClick,
    [
      if (shape != null) i(classes: 'wr-shape $shape', []),
      if (check && on) const Icon(Icons.tick, size: 13),
      .text(label),
    ],
  );

  /// [short] is what the button says on a narrow screen.
  Component _action(CardAction action, String label, String? short, String icon, {bool primary = false}) => button(
    classes: 'wr-act${primary ? ' primary' : ''}',
    type: ButtonType.button,
    attributes: {'aria-label': label},
    onClick: () => onAction(action),
    [
      Icon(icon, size: 16),
      span(classes: short == null ? null : 'wr-wide', [.text(label)]),
      if (short != null) span(classes: 'wr-narrow', [.text(short)]),
    ],
  );

  @css
  static List<StyleRule> get styles => [
    rule('.wr-panel', {
      'position': 'absolute',
      // Under the top bar and on its margins, so the card's left edge and
      // the sheet's right edge line up with the bar's two ends.
      'inset': 'var(--wr-head) 0 0',
      'z-index': '3',
      'overflow': 'hidden',
      'padding': '12px var(--wr-side) 28px',
      'display': 'grid',
      'grid-template-columns': 'minmax(0,1fr) minmax(360px,520px)',
      'grid-template-rows': 'minmax(0,1fr)',
      'gap': 'clamp(28px, 5cqw, 72px)',
      'color': 'var(--fg)',
      'align-items': 'center',
      'animation': 'wrRise .7s cubic-bezier(.2,.8,.2,1) both',
    }),
    css.keyframes('wrRise', {
      'from': Styles(raw: {'opacity': '0', 'transform': 'translateY(36px)'}),
    }),
    // The card stays put, in the middle of its side.
    rule('.wr-preview', {
      'min-height': '0',
      'display': 'flex',
      'flex-direction': 'column',
      'align-items': 'center',
      'justify-content': 'center',
      'gap': '14px',
    }),
    rule('.wr-preview canvas', {
      'display': 'block',
      'max-width': '100%',
      'max-height': 'calc(100cqh - var(--wr-head) - 110px)',
      'border-radius': '10px',
      'box-shadow': '0 0 0 1px color-mix(in srgb, var(--fg) 14%, transparent), 0 30px 90px rgba(0,0,0,.55)',
    }),
    rule('.wr-preview-note', {'font': mono(11), 'letter-spacing': '0.06em', 'color': 'var(--muted)'}),

    // ---- The sheet: two short lists, what to change and where to send --
    rule('.wr-sheet', {
      '--edge': 'color-mix(in srgb, var(--fg) 16%, transparent)',
      'display': 'flex',
      'flex-direction': 'column',
      'min-width': '0',
      'min-height': '0',
      'max-height': '100%',
      'overflow': 'hidden',
      'border-radius': '18px',
      'background': 'color-mix(in srgb, var(--fg) 5%, transparent)',
      'box-shadow': 'inset 0 0 0 1px var(--edge)',
    }),
    rule('.wr-scroll', {
      'flex': '1 1 auto',
      'min-height': '0',
      'overflow-y': 'auto',
      'overscroll-behavior': 'contain',
      'padding': '4px 22px 16px',
    }),
    rule('.wr-dock', {
      'flex': 'none',
      'display': 'flex',
      'flex-direction': 'column',
      'gap': '10px',
      'padding': '0 22px 18px',
      'border-top': '1px solid var(--edge)',
      'background': 'color-mix(in srgb, var(--fg) 4%, transparent)',
    }),
    rule('.wr-dock .wr-sheet-title', {'margin': '16px 0 0'}),
    rule('.wr-sheet-title', {
      'margin': '18px 0 6px',
      'font-family': "'Archivo','Geist',sans-serif",
      'font-weight': '900',
      'font-stretch': '125%',
      'font-size': '20px',
      'letter-spacing': '-0.02em',
    }),
    rule('.wr-row', {
      'display': 'flex',
      'flex-direction': 'column',
      'gap': '9px',
      'min-width': '0',
      'padding': '11px 0',
      'border-top': '1px solid var(--edge)',
    }),
    rule('.wr-pair', {'display': 'flex', 'flex-wrap': 'wrap', 'column-gap': '16px'}),
    rule('.wr-pair .wr-opts', {'gap': '5px'}),
    rule('.wr-pair .wr-opt', {'padding': '0 10px'}),
    rule('.wr-pair > .wr-row', {'flex': '1 1 auto'}),
    rule('.wr-pair > .wr-row:first-child', {'border-top': '0'}),
    rule('.wr-row-head', {
      'display': 'flex',
      'justify-content': 'space-between',
      'align-items': 'baseline',
      'gap': '12px',
    }),
    rule('.wr-row-label', {
      'font': mono(11),
      'letter-spacing': '0.08em',
      'text-transform': 'uppercase',
      'color': 'var(--muted)',
    }),
    rule('.wr-row-value', {'font-size': '13px', 'font-weight': '600'}),
    rule('.wr-opts', {'display': 'flex', 'flex-wrap': 'wrap', 'gap': '6px'}),
    // ---- Art: each choice is a small picture of itself ----------------
    rule('.wr-arts', {'display': 'grid', 'grid-template-columns': 'repeat(3, minmax(0,1fr))', 'gap': '10px'}),
    rule('.wr-art', {
      'display': 'flex',
      'flex-direction': 'column',
      'gap': '7px',
      'padding': '0',
      'border': '0',
      'background': 'none',
      'color': 'var(--muted)',
      'font': sans(12, weight: 500),
      'text-align': 'left',
      'cursor': 'pointer',
    }),
    rule('.wr-art.on', {'color': 'var(--fg)'}),
    rule('.wr-art-pic', {
      'height': '52px',
      'display': 'grid',
      'place-items': 'center',
      'border-radius': '10px',
      'background': 'var(--art-bg)',
      'box-shadow': 'inset 0 0 0 1px var(--edge)',
      'transition': 'transform .2s cubic-bezier(.2,1.4,.3,1)',
    }),
    rule('.wr-art:hover .wr-art-pic', {'transform': 'scale(1.05)'}),
    rule('.wr-art:active .wr-art-pic', {'transform': 'scale(.97)'}),
    rule('.wr-art.on .wr-art-pic', {'outline': '2px solid var(--fg)', 'outline-offset': '2px'}),
    rule('.wr-art-pic i', {'display': 'block', 'background': 'var(--art-fg)'}),
    rule('.wr-art-pic.ring i', {
      'width': '38px',
      'height': '38px',
      'clip-path':
          'polygon(50% 0,58% 13%,71% 5%,74% 20%,89% 18%,85% 33%,99% 39%,89% 50%,99% 61%,85% 67%,89% 82%,74% 80%,71% 95%,58% 87%,50% 100%,42% 87%,29% 95%,26% 80%,11% 82%,15% 67%,1% 61%,11% 50%,1% 39%,15% 33%,11% 18%,26% 20%,29% 5%,42% 13%)',
    }),
    rule('.wr-art-pic.line > span', {'height': '34px', 'display': 'flex', 'align-items': 'flex-end', 'gap': '3px'}),
    rule('.wr-art-pic.line i', {'width': '6px', 'border-radius': '1.5px'}),
    rule('.wr-art-pic.heat > span', {'display': 'grid', 'grid-template-columns': 'repeat(7, 7px)', 'gap': '3px'}),
    rule('.wr-art-pic.heat i', {'width': '7px', 'height': '7px', 'border-radius': '1.5px'}),
    // A tile for each place the link can go, in that place's own color.
    rule('.wr-targets', {
      'display': 'grid',
      'grid-auto-flow': 'column',
      'grid-auto-columns': 'minmax(0,1fr)',
      'gap': '8px',
    }),
    rule('.wr-target', {
      'height': '44px',
      'display': 'grid',
      'place-items': 'center',
      'padding': '0',
      'border': '0',
      'border-radius': '12px',
      'box-shadow': 'inset 0 0 0 1px color-mix(in srgb, #fff 22%, transparent)',
      'cursor': 'pointer',
      'transition': 'transform .15s, filter .15s',
    }),
    rule('.wr-target:hover', {'transform': 'translateY(-3px)', 'filter': 'brightness(1.12)'}),
    rule('.wr-target:active', {'transform': 'scale(.94)'}),
    rule('.wr-opt', {
      'height': '34px',
      'padding': '0 12px',
      'display': 'inline-flex',
      'align-items': 'center',
      'gap': '7px',
      'border': '0',
      'border-radius': '99px',
      'box-shadow': 'inset 0 0 0 1px var(--edge)',
      'background': 'none',
      'color': 'var(--fg)',
      'font': sans(13, weight: 500),
      'white-space': 'nowrap',
      'cursor': 'pointer',
      'transition': 'background .15s, color .15s',
    }),
    rule('.wr-opt:hover', {'background': 'color-mix(in srgb, var(--fg) 10%, transparent)'}),
    rule('.wr-opt.on', {'background': 'var(--fg)', 'color': 'var(--bg)', 'box-shadow': 'none'}),
    rule('.wr-shape', {'flex': 'none', 'border': '1.5px solid currentColor', 'border-radius': '2px'}),
    rule('.wr-shape.landscape', {'width': '17px', 'height': '9px'}),
    rule('.wr-shape.square', {'width': '11px', 'height': '11px'}),
    rule('.wr-shape.story', {'width': '8px', 'height': '14px'}),
    rule('.wr-swatch', {
      'width': '40px',
      'height': '30px',
      'border-radius': '7px',
      'border': '0',
      'box-shadow': 'inset 0 0 0 1px var(--edge)',
      'cursor': 'pointer',
      'padding': '0',
      'transition': 'transform .2s cubic-bezier(.2,1.4,.3,1)',
    }),
    rule('.wr-swatch:hover', {'transform': 'scale(1.12)'}),
    rule('.wr-swatch:active', {'transform': 'scale(.96)'}),
    rule('.wr-swatch.on', {'outline': '2px solid var(--fg)', 'outline-offset': '2px'}),

    // ---- Sending ------------------------------------------------------
    rule('.wr-send-row', {'display': 'flex', 'flex-wrap': 'wrap', 'gap': '8px'}),
    rule('.wr-act', {
      'flex': '1 1 0',
      'height': '44px',
      'padding': '0 14px',
      'display': 'inline-flex',
      'align-items': 'center',
      'justify-content': 'center',
      'gap': '8px',
      'border': '0',
      'border-radius': '12px',
      'box-shadow': 'inset 0 0 0 1px var(--edge)',
      'background': 'color-mix(in srgb, var(--fg) 8%, transparent)',
      'color': 'var(--fg)',
      'font': sans(14, weight: 600),
      'white-space': 'nowrap',
      'cursor': 'pointer',
      'transition': 'background .15s, transform .15s',
    }),
    rule('.wr-act:hover', {'background': 'color-mix(in srgb, var(--fg) 16%, transparent)'}),
    rule('.wr-act:active', {'transform': 'scale(.97)'}),
    // The one loud button: it takes the first line to itself.
    rule('.wr-act.primary', {
      'flex': '1 1 100%',
      'height': '52px',
      'background': 'var(--pop)',
      'color': '#04162B',
      'box-shadow': 'none',
      'font-size': '16px',
    }),
    rule('.wr-act.primary:hover', {'background': 'color-mix(in srgb, var(--pop) 86%, #fff)'}),
    rule('.wr-narrow', {'display': 'none'}),
    rule('.wr-notice', {'color': 'var(--pop)', 'font': mono(12)}),
    rule('.wr-notice:empty', {'display': 'none'}),
    rule('.wr-caption', {'margin': '0', 'font-size': '13px', 'line-height': '1.5', 'color': 'var(--muted)'}),
    rule('.wr-foot', {
      'display': 'flex',
      'flex-wrap': 'wrap',
      'gap': '6px 18px',
      'padding-top': '14px',
      'border-top': '1px solid var(--edge)',
    }),
    rule('.wr-link', {
      'background': 'none',
      'border': '0',
      'padding': '0',
      'font-size': '13px',
      'color': 'var(--muted)',
      'text-decoration': 'underline',
      'text-underline-offset': '3px',
      'cursor': 'pointer',
    }),
    rule('.wr-link:hover', {'color': 'var(--fg)'}),

    // ---- One column: the card on top, the ways to send it at the foot,
    // and the options scrolling between them -----------------------------
    below(860, [
      rule('.wr-panel', {'display': 'flex', 'flex-direction': 'column', 'gap': '0', 'padding': '0'}),
      rule('.wr-preview', {
        'flex': 'none',
        'gap': '8px',
        'padding': '4px var(--wr-side) 12px',
        'border-bottom': '1px solid color-mix(in srgb, var(--fg) 16%, transparent)',
      }),
      rule('.wr-preview canvas', {
        'max-height': '30cqh',
        'border-radius': '6px',
        'box-shadow': '0 0 0 1px color-mix(in srgb, var(--fg) 14%, transparent)',
      }),
      rule('.wr-sheet', {
        'flex': '1 1 auto',
        'max-height': 'none',
        'border-radius': '0',
        'background': 'none',
        'box-shadow': 'none',
      }),
      rule('.wr-scroll', {'padding': '0 var(--wr-side) 20px'}),
      rule('.wr-scroll .wr-sheet-title', {'display': 'none'}),
      rule('.wr-dock', {
        'gap': '8px',
        'padding': '10px var(--wr-side) calc(12px + env(safe-area-inset-bottom))',
      }),
      rule('.wr-dock .wr-sheet-title, .wr-dock .wr-caption, .wr-dock .wr-row-label', {'display': 'none'}),
      rule('.wr-send-row', {'flex-wrap': 'nowrap'}),
      rule('.wr-act', {'flex': '0 0 auto', 'height': '46px', 'padding': '0 12px'}),
      rule('.wr-act.primary', {'flex': '1 1 auto', 'height': '46px', 'font-size': '15px'}),
      rule('.wr-target', {'height': '40px'}),
      rule('.wr-wide', {'display': 'none'}),
      rule('.wr-narrow', {'display': 'inline'}),
    ]),
    css.media(MediaQuery.raw('(prefers-reduced-motion: reduce)'), [
      rule('.wr-panel', {'animation': 'none'}),
    ]),
  ];
}
