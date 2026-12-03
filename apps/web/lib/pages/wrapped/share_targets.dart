import 'package:fv_core/fv_core.dart';

import 'card_spec.dart';

/// Where a card's link can be posted with one click. Each opens that
/// platform's own compose page with the text filled in; nothing is posted
/// until the person presses send there.
enum ShareTarget {
  x('X', CardFormat.landscape),
  linkedin('LinkedIn', CardFormat.landscape),
  bluesky('Bluesky', CardFormat.landscape),
  threads('Threads', CardFormat.square),
  reddit('Reddit', CardFormat.landscape),
  whatsapp('WhatsApp', CardFormat.square),
  telegram('Telegram', CardFormat.square);

  const ShareTarget(this.label, this.format);
  final String label;

  /// The card size that suits it, offered when the person picks the target.
  final CardFormat format;

  /// The compose URL for [text] and [link]. Platforms that take one field
  /// get the link at the end of the text; LinkedIn takes only the link.
  Uri compose({required String text, required String link}) {
    final both = '$text $link';
    return switch (this) {
      x => Uri.https('x.com', '/intent/post', {'text': text, 'url': link}),
      linkedin => Uri.https('www.linkedin.com', '/sharing/share-offsite/', {'url': link}),
      bluesky => Uri.https('bsky.app', '/intent/compose', {'text': both}),
      threads => Uri.https('www.threads.net', '/intent/post', {'text': both}),
      reddit => Uri.https('www.reddit.com', '/submit', {'url': link, 'title': text}),
      whatsapp => Uri.https('wa.me', '/', {'text': both}),
      telegram => Uri.https('t.me', '/share/url', {'url': link, 'text': text}),
    };
  }
}

/// The one line that goes with a card, built from the report so the numbers
/// are never typed by hand: `dio's 2026: +1.2k stars, 14 releases, up 12
/// places. A Workhorse year.`
String shareCaption(WrappedReport r) {
  final facts = [
    if (r.stars case final s? when s.gained > 0) '+${compactNumber(s.gained)} stars',
    if (r.releases case final s? when s.count > 0) '${groupedNumber(s.count)} ${s.count == 1 ? 'release' : 'releases'}',
    if (r.standing?.climbed case final c? when c > 0) 'up ${groupedNumber(c)} ${c == 1 ? 'place' : 'places'}',
    if (r.commits case final c? when c.total > 0) '${compactNumber(c.total)} commits',
  ].take(3).toList();
  final title = r.title == null ? '' : ' A ${r.title!.label} year.';
  return facts.isEmpty
      ? "${r.name}'s ${r.year} on Flutterverse.$title"
      : "${r.name}'s ${r.year}: ${facts.join(', ')}.$title";
}

/// The caption for a head to head: `riverpod vs bloc in 2026: 3–2.`
String duelCaption(WrappedDuel duel) {
  final (a, b) = duel.score;
  return '${duel.a.name} vs ${duel.b.name} in ${duel.a.year}: $a–$b.';
}

/// The path of [id]'s Wrapped: its own page when it has one ([paged]), else
/// the landing page with the id in the query. [spec] is added when it isn't
/// the default, so the link reopens the same card.
String wrappedPath(String id, {required bool paged, String? spec, String? versus}) {
  final query = {'p': ?(paged ? null : id), 'vs': ?versus, 'c': ?spec};
  final path = paged && versus == null ? '/wrapped/$id/' : '/wrapped/';
  if (versus != null) query['p'] = id;
  return query.isEmpty ? path : '$path?${Uri(queryParameters: query).query}';
}

/// The Markdown for a README badge linking to [id]'s Wrapped.
String wrappedBadge(String id, int year, String siteUrl, {required bool paged}) {
  final label = Uri.encodeComponent('Flutterverse Wrapped').replaceAll('-', '--');
  return '[![Flutterverse Wrapped $year](https://img.shields.io/badge/$label-$year-0468D7)]'
      '($siteUrl${wrappedPath(id, paged: paged)})';
}
