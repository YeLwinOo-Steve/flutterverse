import 'dart:async';

import 'package:fv_core/fv_core.dart';
import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';
import 'package:universal_web/js_interop.dart';
import 'package:universal_web/web.dart' as web;

import '../../components/ui/canvas_text.dart';
import '../../components/ui/icon.dart';
import '../../components/ui/icons.dart';
import '../../components/ui/seg_control.dart';
import '../../data/data_repo.dart';
import '../../styles/css.dart';
import 'card_spec.dart';
import 'story_data.dart';
import 'story_stage.dart';
import 'wrapped_card.dart';
import 'wrapped_search.dart';

enum _Mode { one, compare }

/// `window.fvWrappedCard(id)`: resolves to [id]'s landscape card as a PNG
/// data URL, or null when it has no report. Only set on `/wrapped/?og=1`.
@JS('fvWrappedCard')
external set _cardHook(JSFunction hook);

/// `/wrapped`'s island. On the bare page it is the search box (one project,
/// or two to compare) beside a sample story playing by itself. With
/// `?p=` it plays that project's story instead, which is how the projects
/// without a page of their own, and every head to head, are reached.
@client
class WrappedFinder extends StatefulComponent {
  const WrappedFinder({required this.year, this.demo, super.key});

  final int year;

  /// The project whose year the sample canvas plays.
  final String? demo;

  @override
  State<WrappedFinder> createState() => _WrappedFinderState();

  @css
  static List<StyleRule> get styles => [
    // Set before first paint for `?p=` links (see `themeBootScript`), so the
    // landing page doesn't flash before the story takes over.
    rule('html.wr-pending .wr-land', {'visibility': 'hidden'}),
    rule('.wr-find', {'display': 'grid', 'grid-template-columns': 'minmax(0,1fr) minmax(0,1fr)', 'gap': '32px'}),
    rule('.wr-find-main', {'display': 'flex', 'flex-direction': 'column', 'gap': '16px', 'min-width': '0'}),
    rule('.wr-search', {
      'height': '52px',
      'display': 'flex',
      'align-items': 'center',
      'gap': '12px',
      'padding': '0 14px',
      'border': '1px solid var(--line)',
      'border-radius': '2px',
      'background': 'var(--surface)',
      'color': 'var(--muted)',
    }),
    rule('.wr-search:focus-within', {'border-color': 'var(--ink)'}),
    rule('.wr-search input', {
      'flex': '1',
      'min-width': '0',
      'border': '0',
      'outline': '0',
      'background': 'none',
      'color': 'var(--ink)',
      'font': sans(16),
    }),
    rule('.wr-versus', {
      'display': 'flex',
      'flex-wrap': 'wrap',
      'align-items': 'center',
      'gap': '8px',
      'font': mono(13),
    }),
    rule('.wr-versus b', {'font-weight': '600', 'color': 'var(--ink)'}),
    rule('.wr-versus button', {
      'border': '0',
      'background': 'none',
      'color': 'var(--muted)',
      'cursor': 'pointer',
      'text-decoration': 'underline',
      'font': 'inherit',
      'padding': '0',
    }),
    rule('.wr-results', {'list-style': 'none', 'margin': '0', 'padding': '0', 'border': '1px solid var(--line)'}),
    rule('.wr-results li + li', {'border-top': '1px solid var(--line)'}),
    rule('.wr-result', {
      'width': '100%',
      'display': 'flex',
      'align-items': 'baseline',
      'gap': '12px',
      'padding': '12px 14px',
      'border': '0',
      'background': 'var(--surface)',
      'color': 'var(--ink)',
      'font': sans(15, weight: 500),
      'text-align': 'left',
      'cursor': 'pointer',
    }),
    rule('.wr-result.on, .wr-result:hover', {'background': 'var(--bg)'}),
    rule('.wr-result .id', {'font': mono(12), 'color': 'var(--muted)'}),
    rule('.wr-result .title', {'margin-left': 'auto', 'font': mono(12), 'color': 'var(--accent)'}),
    rule('.wr-find-note', {'margin': '0', 'font-size': '14px', 'color': 'var(--muted)'}),
    rule('.wr-demo', {'display': 'grid', 'place-items': 'center', 'min-height': '340px'}),
    rule('.wr-wait', {
      'position': 'absolute',
      'inset': '0',
      'display': 'grid',
      'place-items': 'center',
      'font': mono(13),
    }),
    rule('.wr-wait a', {'color': 'var(--accent)', 'text-decoration': 'underline'}),
    // `?og=1`: nothing but the canvas the deploy draws preview images on.
    rule('.wr-og', {'position': 'fixed', 'inset': '0', 'z-index': '2000', 'background': '#061A31'}),
    rule('.wr-og canvas', {'display': 'block', 'width': '1200px', 'height': '630px'}),
    below(860, [
      rule('.wr-find', {'grid-template-columns': 'minmax(0,1fr)'}),
    ]),
  ];
}

class _WrappedFinderState extends State<WrappedFinder> {
  WrappedQuery _query = const WrappedQuery();

  // Story mode.
  WrappedReport? _report, _rival;
  bool _storyFailed = false;

  // Search mode.
  _Mode _mode = _Mode.one;
  String _text = '';
  int _selected = 0;
  WrappedIndex? _index;
  bool _indexFailed = false;
  WrappedEntry? _first;
  String? _missing;

  // The sample canvas.
  WrappedReport? _demo;

  @override
  void initState() {
    super.initState();
    if (!kIsWeb) return;
    _query = WrappedQuery.of(Uri.base);
    if (_query.og) {
      _cardHook = ((JSString id) => _ogCard(id.toDart).toJS).toJS;
      Timer.run(() => web.document.documentElement?.setAttribute('data-wr-og', 'ready'));
    } else if (_query.id != null) {
      _loadStory();
    } else {
      web.document.documentElement?.classList.remove('wr-pending');
      _loadIndex();
      _loadDemo();
    }
  }

  @override
  void dispose() {
    super.dispose();
  }

  Future<void> _loadStory() async {
    final id = _query.id!, versus = _query.versus;
    try {
      final reports = await Future.wait([
        DataRepo.wrappedReport(id),
        if (versus != null) DataRepo.wrappedReport(versus),
      ]);
      if (!mounted) return;
      final report = reports[0];
      if (report == null) return _fallBack(id);
      // A rival that has no report leaves the first project's own story.
      setState(() {
        _report = report;
        _rival = reports.length > 1 ? reports[1] : null;
      });
    } on Object {
      if (mounted) setState(() => _storyFailed = true);
    } finally {
      web.document.documentElement?.classList.remove('wr-pending');
    }
  }

  /// No report for [id]: show the search page, saying so.
  void _fallBack(String id) {
    setState(() {
      _query = const WrappedQuery();
      _missing = id;
    });
    _loadIndex();
    _loadDemo();
  }

  /// Draws [id]'s preview image and hands it back as a PNG data URL. The
  /// deploy calls this once per page from one tab (`tool/wrapped_og.mjs`),
  /// so a thousand images cost one page load.
  Future<JSString?> _ogCard(String id) async {
    await canvasFontsReady();
    final report = await DataRepo.wrappedReport(id);
    final canvas = web.document.getElementById('wr-og') as web.HTMLCanvasElement?;
    if (report == null || canvas == null) return null;
    final spec = CardSpec.of(report);
    drawWrappedCard(cardContext(canvas, spec.format), report, spec);
    return canvas.toDataURL('image/png').toJS;
  }

  void _loadIndex() {
    DataRepo.wrappedIndex().then(
      (index) {
        if (mounted) setState(() => _index = index);
      },
      onError: (Object _) {
        if (mounted) setState(() => _indexFailed = true);
      },
    );
  }

  Future<void> _loadDemo() async {
    final id = component.demo;
    if (id == null) return;
    try {
      final report = await DataRepo.wrappedReport(id);
      if (report == null || !mounted) return;
      // A report too thin for a story has nothing to play.
      if (slidesOf(report).length < 3) return;
      setState(() => _demo = report);
    } on Object {
      // The sample is decoration: the search works without it.
    }
  }

  List<WrappedEntry> get _results {
    final entries = _index?.entries ?? const <WrappedEntry>[];
    return [
      for (final e in findWrapped(entries, _text, limit: 9))
        if (e.id != _first?.id) e,
    ].take(8).toList();
  }

  void _pick(WrappedEntry entry) {
    if (_mode == _Mode.compare && _first == null) {
      setState(() {
        _first = entry;
        _text = '';
        _selected = 0;
      });
      return;
    }
    final first = _mode == _Mode.compare ? _first : null;
    web.window.location.href = first == null ? entryHref(entry) : entryHref(first, versus: entry.id);
  }

  void _key(web.Event event) {
    final e = event as web.KeyboardEvent;
    final results = _results;
    switch (e.key) {
      case 'ArrowDown' when results.isNotEmpty:
        e.preventDefault();
        setState(() => _selected = (_selected + 1) % results.length);
      case 'ArrowUp' when results.isNotEmpty:
        e.preventDefault();
        setState(() => _selected = (_selected - 1 + results.length) % results.length);
      case 'Enter' when results.isNotEmpty:
        e.preventDefault();
        _pick(results[_selected.clamp(0, results.length - 1)]);
    }
  }

  @override
  Component build(BuildContext context) {
    if (_query.og) return div(classes: 'wr-og', [Component.element(tag: 'canvas', id: 'wr-og')]);
    if (_query.id case final id?) {
      final report = _report;
      if (report != null) return StoryStage(report: report, rival: _rival, specCode: _query.spec);
      return div(classes: 'wr-stage', [
        div(classes: 'wr-wait', [
          if (_storyFailed)
            p([
              .text('Couldn’t load $id’s Wrapped. '),
              a(href: '/wrapped', [.text('Back to Wrapped')]),
            ])
          else
            p([.text('Loading $id’s ${component.year}…')]),
        ]),
      ]);
    }
    return _finder();
  }

  Component _finder() {
    final results = _results;
    final typed = _text.trim().isNotEmpty;
    final comparing = _mode == _Mode.compare;
    final placeholder = !comparing
        ? 'Search a package or project'
        : (_first == null ? 'Search the first project' : 'Now the one to compare it with');
    return div(classes: 'wr-find', [
      div(classes: 'wr-find-main', [
        SegControl<_Mode>(
          label: 'What to wrap',
          options: const [(_Mode.one, 'One project'), (_Mode.compare, 'Head to head')],
          selected: _mode,
          onSelect: (mode) => setState(() {
            _mode = mode;
            _first = null;
            _selected = 0;
          }),
        ),
        if (_first case final first? when comparing)
          div(classes: 'wr-versus', [
            b([.text(first.name)]),
            span([.text('vs …')]),
            button(type: ButtonType.button, onClick: () => setState(() => _first = null), [.text('change')]),
          ]),
        label(classes: 'wr-search', [
          const Icon(Icons.search, size: 16),
          input<String>(
            value: _text,
            attributes: {'placeholder': placeholder, 'aria-label': placeholder, 'autocomplete': 'off'},
            events: {'keydown': _key},
            onInput: (v) => setState(() {
              _text = v;
              _selected = 0;
            }),
          ),
        ]),
        if (results.isNotEmpty)
          ul(classes: 'wr-results', [
            for (final (i, entry) in results.indexed)
              li([
                button(
                  classes: 'wr-result${i == _selected ? ' on' : ''}',
                  type: ButtonType.button,
                  onClick: () => _pick(entry),
                  [
                    span([.text(entry.name)]),
                    if (entry.name != entry.id) span(classes: 'id', [.text(entry.id)]),
                    if (entry.title case final title?) span(classes: 'title', [.text(title.label)]),
                  ],
                ),
              ]),
          ]),
        if (_missing case final id? when !typed)
          p(classes: 'wr-find-note', [.text('There’s no ${component.year} Wrapped for “$id”. Try a search.')]),
        if (_indexFailed)
          p(classes: 'wr-find-note', [.text('Couldn’t load the list. Check your connection and reload.')])
        else if (typed && _index == null)
          p(classes: 'wr-find-note', [.text('Loading…')])
        else if (typed && results.isEmpty)
          p(classes: 'wr-find-note', [.text('No tracked project matches “${_text.trim()}”.')])
        else if (!typed)
          p(classes: 'wr-find-note', [
            .text(
              comparing
                  ? 'Pick two projects to set their years side by side, round by round.'
                  : 'Every tracked project has one${_index == null ? '' : ': ${groupedNumber(_index!.entries.length)} so far'}.',
            ),
          ]),
      ]),
      _demoPanel(),
    ]);
  }

  Component _demoPanel() {
    final report = _demo;
    return div(classes: 'wr-demo', [
      if (report != null) StoryStage(report: report, paged: true, embedded: true),
    ]);
  }
}
