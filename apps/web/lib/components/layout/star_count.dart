import 'dart:convert';

import 'package:fv_core/fv_core.dart';
import 'package:http/http.dart' as http;
import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';
import 'package:universal_web/web.dart' as web;

import '../../styles/css.dart';
import '../ui/icon.dart';
import '../ui/icons.dart';

/// The repository this site is built from, as `owner/name`.
const sourceRepo = 'YeLwinOo-Steve/flutterverse';

/// The repository's star count, beside the GitHub mark in the header.
///
/// Asked of GitHub in the browser, so it is never a build old. Empty until
/// the answer arrives; the last answer is kept for an hour, so a returning
/// visitor sees it at once and GitHub's hourly limit is never near.
@client
class StarCount extends StatefulComponent {
  const StarCount({super.key});

  @override
  State<StarCount> createState() => _StarCountState();

  @css
  static List<StyleRule> get styles => [
    rule('.gh-stars', {
      'display': 'flex',
      'align-items': 'center',
      'gap': '5px',
      'font': mono(12.5),
      'color': 'var(--ink)',
    }),
    rule('.gh-stars:empty', {'display': 'none'}),
    rule('.gh-stars .icon', {'color': 'var(--muted)'}),
  ];
}

class _StarCountState extends State<StarCount> {
  static const _key = 'fv-stars';
  static const _fresh = Duration(hours: 1);

  int? _stars;

  @override
  void initState() {
    super.initState();
    if (!kIsWeb) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    try {
      // Stored as `<count>:<epoch ms>`.
      final cached = web.window.localStorage.getItem(_key)?.split(':');
      if (cached case [final n, final at]) {
        _stars = int.tryParse(n);
        if (_stars != null && now - (int.tryParse(at) ?? 0) < _fresh.inMilliseconds) return;
      }
    } on Object {
      // Storage is blocked; ask GitHub each visit.
    }
    _load(now);
  }

  Future<void> _load(int now) async {
    try {
      final res = await http.get(
        Uri.https('api.github.com', '/repos/$sourceRepo'),
        headers: {'Accept': 'application/vnd.github+json'},
      );
      if (res.statusCode != 200) return;
      final n = (jsonDecode(res.body) as Map<String, Object?>)['stargazers_count'];
      if (n is! int || !mounted) return;
      setState(() => _stars = n);
      web.window.localStorage.setItem(_key, '$n:$now');
    } on Object {
      // Offline or rate limited: the button stays as it was.
    }
  }

  @override
  Component build(BuildContext context) {
    return span(classes: 'gh-stars', [
      if (_stars case final n?) ...[
        const Icon(Icons.star, size: 13, filled: true),
        .text(compactNumber(n)),
      ],
    ]);
  }
}
