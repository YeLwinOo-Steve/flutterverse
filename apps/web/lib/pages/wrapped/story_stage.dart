import 'dart:async';

import 'package:fv_core/fv_core.dart';
import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';
import 'package:universal_web/js_interop.dart';
import 'package:universal_web/web.dart' as web;

import '../../components/layout/seo.dart';
import '../../components/ui/canvas_text.dart';
import '../../components/ui/icon.dart';
import '../../components/ui/icons.dart';
import '../../data/track.dart';
import '../../styles/css.dart';
import '../../styles/theme.dart';
import 'card_panel.dart';
import 'card_spec.dart';
import 'share_actions.dart';
import 'share_targets.dart';
import 'story_data.dart';
import 'story_slides.dart';
import 'wrapped_card.dart';

/// How long a slide stays before the story moves on by itself.
const _slideTime = Duration(milliseconds: 7200);
const _openingTime = Duration(milliseconds: 4200);

/// The reader asked the system for less motion: numbers don't count up.
bool prefersReducedMotion() {
  try {
    return web.window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  } on Object {
    return false;
  }
}

/// A Wrapped story: full-screen slides of flat, loud color that play by
/// themselves, each one sentence around its number, and the share card at
/// the end. With a [rival] it's a head to head. Tap, swipe or use
/// the arrow keys to step; the pause button holds a slide.
///
/// Not an island itself: `WrappedStory` and `WrappedFinder` wrap it.
class StoryStage extends StatefulComponent {
  const StoryStage({
    required this.report,
    this.rival,
    this.paged = false,
    this.specCode,
    this.embedded = false,
    super.key,
  });

  final WrappedReport report;
  final WrappedReport? rival;

  /// [report] has its own page at `/wrapped/<id>`, which links point to.
  final bool paged;

  /// A card look carried in the link (`?c=`).
  final String? specCode;

  /// A sample playing inside a page: no card, no keys, and it loops.
  final bool embedded;

  @override
  State<StoryStage> createState() => _StoryStageState();

  @css
  static List<StyleRule> get styles => [
    rule('html.wr-lock', {'overflow': 'hidden'}),
    // The stage is the whole screen. Everything in it is sized from the
    // stage itself (`cqw`/`cqh`) and hangs off one set of margins, so the
    // chrome, the sentence and the floor all share the same left edge.
    rule('.wr-stage', {
      ...darkTokens,
      '--wr-side': 'clamp(20px, 6cqw, 96px)',
      '--wr-head': 'clamp(56px, 9cqh, 76px)',
      '--wr-top': 'calc(var(--wr-head) + clamp(12px, 5cqh, 56px))',
      '--wr-foot': 'clamp(52px, 9cqh, 72px)',
      '--wr-bottom': 'calc(var(--wr-foot) + clamp(12px, 4cqh, 40px))',
      'position': 'fixed',
      'inset': '0',
      'z-index': '1000',
      'overflow': 'hidden',
      'container-type': 'size',
      'background': 'var(--bg, #0B0D12)',
      'color': 'var(--fg, #F6F2E9)',
      'user-select': 'none',
      '-webkit-tap-highlight-color': 'transparent',
    }),
    // A sample playing inside a page: a box in the flow, not the screen.
    rule('.wr-stage.embedded', {
      'position': 'relative',
      'inset': 'auto',
      'z-index': '0',
      'width': '100%',
      'aspect-ratio': '16 / 10',
      'border-radius': '16px',
      '--wr-head': '52px',
      '--wr-foot': '32px',
    }),
    rule('.wr-top', {
      'position': 'absolute',
      'top': '0',
      'left': 'var(--wr-side)',
      'right': 'var(--wr-side)',
      'height': 'var(--wr-head)',
      'display': 'flex',
      'align-items': 'center',
      'gap': '12px',
      'z-index': '5',
      'font': mono(12),
      'letter-spacing': '0.08em',
      'text-transform': 'uppercase',
      'transition': 'color .4s',
    }),
    rule('.wr-brand', {
      'color': 'inherit',
      'min-width': '0',
      'overflow': 'hidden',
      'text-overflow': 'ellipsis',
      'white-space': 'nowrap',
    }),
    rule('.wr-brand:hover', {'color': 'inherit', 'text-decoration': 'underline'}),
    rule('.wr-top-end', {
      'margin-left': 'auto',
      'display': 'flex',
      'gap': '8px',
      'align-items': 'center',
      'flex': 'none',
    }),
    rule('.wr-count', {'margin-right': '6px', 'font-variant-numeric': 'tabular-nums', 'white-space': 'nowrap'}),
    rule('.wr-pill', {
      'height': '32px',
      'min-width': '32px',
      'padding': '0 12px',
      'display': 'grid',
      'place-items': 'center',
      'border': '1px solid currentColor',
      'border-radius': '99px',
      'background': 'none',
      'color': 'inherit',
      'font': 'inherit',
      'letter-spacing': 'inherit',
      'text-transform': 'inherit',
      'cursor': 'pointer',
    }),
    rule('.wr-pill:hover', {'background': 'color-mix(in srgb, currentColor 14%, transparent)', 'color': 'inherit'}),
    rule('a.wr-pill', {'padding': '0'}),
    // Tapping the left third goes back, the rest goes on.
    rule('.wr-zone', {
      'position': 'absolute',
      'top': 'var(--wr-head)',
      'bottom': 'var(--wr-foot)',
      'z-index': '4',
      'background': 'none',
      'border': '0',
      'padding': '0',
      'cursor': 'pointer',
    }),
    rule('.wr-zone.prev', {'left': '0', 'width': '30%', 'cursor': 'w-resize'}),
    rule('.wr-zone.next', {'right': '0', 'width': '70%', 'cursor': 'e-resize'}),
    rule('.wr-stage.embedded .wr-zone.next', {'width': '100%', 'top': '0', 'bottom': '0', 'cursor': 'pointer'}),
    rule('.wr-zone:focus-visible', {'outline': '2px solid currentColor', 'outline-offset': '-8px'}),
    // Along the bottom: a dash for each step, between the buttons that
    // step back and on.
    rule('.wr-steps', {
      'position': 'absolute',
      'left': 'var(--wr-side)',
      'right': 'var(--wr-side)',
      'bottom': '0',
      'height': 'var(--wr-foot)',
      'z-index': '5',
      'display': 'flex',
      'align-items': 'center',
      'justify-content': 'center',
      'gap': '16px',
    }),
    rule('.wr-dashes', {'flex': '0 1 auto', 'min-width': '0', 'display': 'flex', 'gap': '6px'}),
    rule('.wr-dash', {
      'flex': 'none',
      'width': 'clamp(12px, 3.4cqw, 28px)',
      'height': '4px',
      'border-radius': '2px',
      'overflow': 'hidden',
      'background': 'color-mix(in srgb, var(--fg) 22%, transparent)',
    }),
    rule('.wr-dash.is-done', {'background': 'var(--pop)'}),
    rule('.wr-dash i', {
      'display': 'block',
      'height': '100%',
      'background': 'var(--pop)',
      'transform-origin': 'left',
      'animation': 'wrGrowX var(--time) linear both',
    }),
    rule('.wr-stage.is-paused .wr-dash i', {'animation-play-state': 'paused'}),
    rule('.wr-step', {
      'flex': 'none',
      'width': '36px',
      'height': '36px',
      'display': 'grid',
      'place-items': 'center',
      'border': '1px solid currentColor',
      'border-radius': '50%',
      'background': 'none',
      'color': 'inherit',
      'padding': '0',
      'cursor': 'pointer',
    }),
    rule('.wr-step:hover:not(:disabled)', {'background': 'color-mix(in srgb, currentColor 14%, transparent)'}),
    rule('.wr-step:disabled', {'opacity': '.3', 'cursor': 'default'}),
    // The card step scrolls, on the same margins.
    rule('.wr-stage.on-card', {'user-select': 'auto'}),
    below(760, [
      rule('.wr-stage.embedded', {'aspect-ratio': '4 / 5'}),
      rule('.wr-count-name, .wr-brand-year', {'display': 'none'}),
    ]),
  ];
}

class _StoryStageState extends State<StoryStage> {
  late final List<StorySlide> _slides;
  late final WrappedDuel? _duel;
  late CardSpec _spec;
  int _i = 0;
  int? _previous;
  bool _paused = false;
  String? _notice;
  Timer? _noticeTimer, _countTimer, _clock;
  final _watch = Stopwatch();
  JSFunction? _onKey;
  double? _touchX;
  bool _finished = false;

  WrappedReport get _r => component.report;
  StorySlide get _slide => _slides[_i];
  bool get _onCard => _slide == StorySlide.card;
  Duration get _time => _slide == StorySlide.opening ? _openingTime : _slideTime;

  @override
  void initState() {
    super.initState();
    final rival = component.rival;
    _duel = rival == null ? null : WrappedDuel(_r, rival);
    _slides = [
      for (final s in rival == null ? slidesOf(_r) : duelSlidesOf(_r, rival))
        if (!component.embedded || s != StorySlide.card) s,
    ];
    _spec = CardSpec.parse(component.specCode, _r);
    if (!kIsWeb) return;
    if (!component.embedded) {
      web.document.documentElement?.classList.add('wr-lock');
      _onKey = _key.toJS;
      web.window.addEventListener('keydown', _onKey);
      track('wrapped_viewed', {'id': _r.id, 'slides': _slides.length, 'paged': component.paged});
      if (rival != null) track('wrapped_compare', {'a': _r.id, 'b': rival.id});
    }
    _watch.start();
    _clock = Timer.periodic(const Duration(milliseconds: 100), (_) => _tick());
    _countUp();
    if (_onCard) _reachedCard();
  }

  @override
  void dispose() {
    _noticeTimer?.cancel();
    _countTimer?.cancel();
    _clock?.cancel();
    if (kIsWeb && !component.embedded) {
      web.document.documentElement?.classList.remove('wr-lock');
      web.window.removeEventListener('keydown', _onKey);
    }
    super.dispose();
  }

  /// Moves on when the slide has had its time. The card waits for the
  /// reader, and so does a story with a single slide.
  void _tick() {
    if (_paused || _onCard || _slides.length < 2 || _watch.elapsed < _time) return;
    if (_i < _slides.length - 1) {
      _goTo(_i + 1);
    } else if (component.embedded) {
      _goTo(0);
    }
  }

  void _key(web.KeyboardEvent e) {
    // Leave typing and the card's own controls alone.
    final tag = (e.target as web.Element?)?.tagName ?? '';
    if (tag == 'INPUT' || tag == 'TEXTAREA' || tag == 'SELECT') return;
    switch (e.key) {
      case 'ArrowRight' || 'PageDown':
        _go(1);
      case 'ArrowLeft' || 'PageUp':
        _go(-1);
      case ' ' when !_onCard && tag != 'BUTTON' && tag != 'A':
        e.preventDefault();
        _togglePause();
      case 'Escape':
        web.window.location.href = _backHref;
    }
  }

  void _togglePause() {
    setState(() => _paused = !_paused);
    _paused ? _watch.stop() : _watch.start();
  }

  void _go(int delta) => _goTo(_i + delta);

  void _goTo(int index) {
    final next = index.clamp(0, _slides.length - 1);
    if (next == _i) return;
    setState(() {
      _previous = _i;
      _i = next;
      _paused = false;
    });
    _watch
      ..reset()
      ..start();
    _countUp();
    if (_onCard) _reachedCard();
  }

  void _reachedCard() {
    if (!_finished) {
      _finished = true;
      track('wrapped_finished', {'id': _r.id});
    }
    Timer.run(_drawCard);
  }

  /// Counts the slide's number up as it lands, after its setup line.
  void _countUp() {
    _countTimer?.cancel();
    if (component.embedded || component.rival != null || prefersReducedMotion()) return;
    final copy = copyOf(_slide, _r);
    final count = copy.count;
    if (count == null) return;
    final (value, format) = count;
    final name = _slide.name;
    // The number is stamped in just after the color sweeps over.
    const wait = 420;
    final started = DateTime.now();
    _countTimer = Timer.periodic(const Duration(milliseconds: 16), (timer) {
      final t = ((DateTime.now().difference(started).inMilliseconds - wait) / 1100).clamp(0.0, 1.0);
      final eased = 1 - (1 - t) * (1 - t) * (1 - t);
      web.document.getElementById('wr-big-$name')?.textContent = format((value * eased).round());
      if (t >= 1) timer.cancel();
    });
  }

  Future<void> _drawCard() async {
    await canvasFontsReady();
    final canvas = web.document.getElementById('wr-card');
    if (canvas == null || !mounted) return;
    final c = cardContext(canvas as web.HTMLCanvasElement, _spec.format);
    if (_duel case final duel?) {
      drawDuelCard(c, duel, _spec.format, _spec.palette);
    } else {
      drawWrappedCard(c, _r, _spec);
    }
  }

  void _setSpec(CardSpec spec) {
    setState(() => _spec = spec);
    Timer.run(_drawCard);
  }

  void _say(String notice) {
    // Any rebuild of the card step can wipe the canvas, so draw it again.
    setState(() => _notice = notice);
    Timer.run(_drawCard);
    _noticeTimer?.cancel();
    _noticeTimer = Timer(const Duration(seconds: 4), () {
      if (!mounted) return;
      setState(() => _notice = null);
      Timer.run(_drawCard);
    });
  }

  String get _backHref => component.rival == null ? '/p/${_r.id}' : '/wrapped';
  String get _caption => _duel == null ? shareCaption(_r) : duelCaption(_duel);

  /// The link a post carries: the card's look rides along when it isn't
  /// the default, so the link reopens the same card.
  String get _link {
    final custom = _duel == null && _spec.code != CardSpec.of(_r).code ? _spec.code : null;
    return '$siteUrl${wrappedPath(_r.id, paged: component.paged, spec: custom, versus: component.rival?.id)}';
  }

  Map<String, Object> get _cardProps => {
    'id': _r.id,
    'format': _spec.format.name,
    'palette': _spec.palette.name,
    'motif': _spec.motif.name,
    'compare': _duel != null,
  };

  Future<void> _act(CardAction action) async {
    final canvas = web.document.getElementById('wr-card') as web.HTMLCanvasElement?;
    switch (action) {
      case CardAction.download:
        if (canvas == null) return;
        downloadCanvas(canvas, cardFileName(_r, _spec.format));
        track('wrapped_card_downloaded', _cardProps);
        _say('Saved ${cardFileName(_r, _spec.format)}');
      case CardAction.copyImage:
        if (canvas == null) return;
        final ok = await copyCanvas(canvas);
        if (ok) track('wrapped_shared', {..._cardProps, 'target': 'copy_image'});
        _say(ok ? 'Image copied. Paste it into your post.' : 'This browser can’t copy images. Download it instead.');
      case CardAction.copyLink:
        if (await copyText(_link)) {
          track('wrapped_shared', {..._cardProps, 'target': 'copy_link'});
          _say('Link copied');
        }
      case CardAction.copyBadge:
        if (await copyText(wrappedBadge(_r.id, _r.year, siteUrl, paged: component.paged))) {
          track('wrapped_shared', {..._cardProps, 'target': 'badge'});
          _say('Badge Markdown copied. Paste it into your README.');
        }
      case CardAction.share:
        if (canvas == null) return;
        final ok = await shareCanvas(canvas, fileName: cardFileName(_r, _spec.format), text: _caption, url: _link);
        if (ok) track('wrapped_shared', {..._cardProps, 'target': 'share_sheet'});
    }
  }

  void _post(ShareTarget target) {
    openCompose(target.compose(text: _caption, link: _link));
    track('wrapped_shared', {..._cardProps, 'target': target.name});
    _say('Opened ${target.label}. To attach the card, download it first: ${target.format.label} fits best there.');
  }

  void _touch(web.Event e, {required bool start}) {
    try {
      final x = (e as web.TouchEvent).changedTouches.item(0)?.clientX.toDouble();
      if (start) {
        _touchX = x;
      } else if (_touchX != null && x != null && (x - _touchX!).abs() > 48 && _slide != StorySlide.card) {
        _go(x < _touchX! ? 1 : -1);
        // The tap zones would count the lifted finger as a tap too.
        e.preventDefault();
      }
    } on Object {
      // No touch details: the tap zones still work.
    }
  }

  @override
  Component build(BuildContext context) {
    final rival = component.rival, duel = _duel;
    if (_onCard) return _cardStep();
    final colors = colorsOf(_slide);
    final total = _slides.length;
    String two(int n) => n.toString().padLeft(2, '0');
    return div(
      classes: 'wr-stage${component.embedded ? ' embedded' : ''}${_paused ? ' is-paused' : ''}',
      styles: Styles(
        raw: {
          '--bg': colors.bg,
          '--fg': colors.fg,
          '--pop': colors.pop,
          '--time': '${_time.inMilliseconds}ms',
        },
      ),
      events: {'touchstart': (e) => _touch(e, start: true), 'touchend': (e) => _touch(e, start: false)},
      [
        for (final (n, slide) in _slides.indexed)
          if (duel != null)
            DuelSlideView(slide: slide, duel: duel, index: n, current: _i, previous: _previous)
          else
            StorySlideView(slide: slide, report: _r, index: n, current: _i, previous: _previous),
        header(classes: 'wr-top', [
          a(classes: 'wr-brand', href: '/wrapped', [
            const .text('Wrapped '),
            span(classes: 'wr-brand-year', [.text('${_r.year} ')]),
            .text('· ${rival == null ? _r.name : '${_r.name} vs ${rival.name}'}'),
          ]),
          div(classes: 'wr-top-end', [
            span(classes: 'wr-count', [
              .text('${two(_i + 1)} / ${two(total)}'),
              span(classes: 'wr-count-name', [.text(' · ${_slide.name}')]),
            ]),
            if (!component.embedded) ...[
              button(classes: 'wr-pill', type: ButtonType.button, onClick: _togglePause, [
                .text(_paused ? 'Play' : 'Pause'),
              ]),
              a(
                classes: 'wr-pill',
                href: _backHref,
                attributes: {'aria-label': 'Close'},
                [
                  const Icon(Icons.close, size: 12),
                ],
              ),
            ],
          ]),
        ]),
        if (!component.embedded) ...[
          button(
            classes: 'wr-zone prev',
            type: ButtonType.button,
            // The buttons below do the same for keyboards and readers.
            attributes: {'aria-hidden': 'true', 'tabindex': '-1'},
            onClick: () => _go(-1),
            [],
          ),
          button(
            classes: 'wr-zone next',
            type: ButtonType.button,
            // The buttons below do the same for keyboards and readers.
            attributes: {'aria-hidden': 'true', 'tabindex': '-1'},
            onClick: () => _go(1),
            [],
          ),
        ] else
          a(
            classes: 'wr-zone next',
            href: wrappedPath(_r.id, paged: component.paged, versus: rival?.id),
            attributes: {'aria-label': 'Play ${_r.name}’s ${_r.year}'},
            [],
          ),
        footer(classes: 'wr-steps', [
          if (!component.embedded)
            button(
              classes: 'wr-step',
              type: ButtonType.button,
              disabled: _i == 0,
              attributes: {'aria-label': 'Previous'},
              onClick: () => _go(-1),
              [const Icon(Icons.chevronLeft, size: 16)],
            ),
          div(
            classes: 'wr-dashes',
            attributes: {'aria-hidden': 'true'},
            [
              for (var n = 0; n < total; n++)
                span(classes: 'wr-dash${n < _i ? ' is-done' : ''}', [
                  // Keyed by the move, so the dash fills afresh each time.
                  if (n == _i) i(key: ValueKey('dash-$_i-$_previous'), []),
                ]),
            ],
          ),
          if (!component.embedded)
            button(
              classes: 'wr-step',
              type: ButtonType.button,
              disabled: _i == total - 1,
              attributes: {'aria-label': 'Next'},
              onClick: () => _go(1),
              [const Icon(Icons.chevronRight, size: 16)],
            ),
        ]),
      ],
    );
  }

  /// The last step: the card and its controls, on the same margins.
  Component _cardStep() {
    final rival = component.rival;
    final colors = colorsOf(StorySlide.card);
    return div(
      classes: 'wr-stage on-card',
      styles: Styles(raw: {'--bg': colors.bg, '--fg': colors.fg, '--pop': colors.pop}),
      [
        header(classes: 'wr-top', [
          a(classes: 'wr-brand', href: '/wrapped', [
            const .text('Wrapped '),
            span(classes: 'wr-brand-year', [.text('${_r.year} ')]),
            .text('· ${rival == null ? _r.name : '${_r.name} vs ${rival.name}'}'),
          ]),
          div(classes: 'wr-top-end', [
            if (_slides.length > 1)
              button(classes: 'wr-pill', type: ButtonType.button, onClick: () => _goTo(0), [.text('Replay')]),
            a(
              classes: 'wr-pill',
              href: _backHref,
              attributes: {'aria-label': 'Close'},
              [
                const Icon(Icons.close, size: 12),
              ],
            ),
          ]),
        ]),
        CardPanel(
          report: _r,
          spec: _spec,
          onSpec: _setSpec,
          onAction: _act,
          onTarget: _post,
          caption: _caption,
          duel: _duel != null,
          shareSheet: kIsWeb && hasShareSheet,
          notice: _notice,
          detailHref: rival == null ? '/p/${_r.id}' : null,
        ),
      ],
    );
  }
}
