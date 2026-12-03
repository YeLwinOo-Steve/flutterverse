import 'package:fv_core/fv_core.dart';

import 'share_targets.dart';

/// The entries matching [query], best first: an exact id or name, then ones
/// that start with it, then ones that contain it. Within a group the index's
/// own order (most starred first) is kept. Empty for a blank query.
List<WrappedEntry> findWrapped(List<WrappedEntry> entries, String query, {int limit = 8}) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return const [];
  final exact = <WrappedEntry>[], starts = <WrappedEntry>[], contains = <WrappedEntry>[];
  for (final e in entries) {
    final id = e.id.toLowerCase(), name = e.name.toLowerCase();
    if (id == q || name == q) {
      exact.add(e);
    } else if (id.startsWith(q) || name.startsWith(q)) {
      starts.add(e);
    } else if (id.contains(q) || name.contains(q)) {
      contains.add(e);
    }
  }
  return [...exact, ...starts, ...contains].take(limit).toList();
}

/// Where picking [entry] goes: its own page when it has one, else the
/// landing page with its id. With [versus], the head to head against it.
String entryHref(WrappedEntry entry, {String? versus}) => wrappedPath(entry.id, paged: entry.page, versus: versus);

/// What a link to `/wrapped/` asks for, read from its query.
class WrappedQuery {
  const WrappedQuery({this.id, this.versus, this.spec, this.og = false});

  /// `?p=`: the project whose story to play.
  final String? id;

  /// `?vs=`: the project to compare it with.
  final String? versus;

  /// `?c=`: the card's look.
  final String? spec;

  /// `?og=1`: show nothing but the card canvas, for the deploy's script
  /// that draws every page's preview image.
  final bool og;

  factory WrappedQuery.of(Uri uri) {
    String? clean(String? v) => v == null || v.trim().isEmpty ? null : v.trim();
    final q = uri.queryParameters;
    final id = clean(q['p']), versus = clean(q['vs']);
    return WrappedQuery(
      id: id,
      // A project against itself is just its own story.
      versus: id == null || versus == id ? null : versus,
      spec: clean(q['c']),
      og: q['og'] == '1',
    );
  }
}
