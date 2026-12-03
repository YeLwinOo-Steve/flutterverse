import 'package:fv_core/fv_core.dart';

/// The sizes a card comes in, each for a kind of post.
enum CardFormat {
  landscape('l', 'Landscape', 1200, 630, 'X, LinkedIn, link previews'),
  square('s', 'Square', 1080, 1080, 'Instagram, Threads'),
  story('t', 'Story', 1080, 1920, 'Stories, Reels, Shorts');

  const CardFormat(this.code, this.label, this.width, this.height, this.use);
  final String code, label, use;
  final int width, height;
}

/// A card's colors. A card is an image, so it never follows the site theme.
enum CardPalette {
  midnight('m', 'Ink', '#0B0D12', '#F6F2E9', '#A39F95', '#FFD84A', '#2A2D35'),
  daylight('d', 'Sky', '#54C5F8', '#04162B', '#17486B', '#FFFFFF', '#3FA9DC'),
  sky('s', 'Blue', '#2B46FF', '#FFFFFF', '#CDD3FF', '#B8F36B', '#4C63FF'),
  ink('i', 'Lime', '#B8F36B', '#0C1A04', '#3E5A1F', '#2B46FF', '#9BD650');

  const CardPalette(this.code, this.label, this.bg, this.fg, this.muted, this.accent, this.line);
  final String code, label, bg, fg, muted, accent, line;
}

/// The picture in the card's panel.
enum CardMotif {
  ring('r', 'Seal'),
  line('l', 'Star blocks'),
  heat('h', 'Commit grid');

  const CardMotif(this.code, this.label);
  final String code, label;
}

/// A number a card can show.
enum CardStat {
  stars('s', 'Stars gained'),
  releases('r', 'Releases'),
  climbed('p', 'Places climbed'),
  commits('c', 'Commits'),
  downloads('d', 'Weekly downloads'),
  rank('k', 'Rank');

  const CardStat(this.code, this.label);
  final String code, label;
}

/// The value of [stat] for [r] with its caption, or null when [r] doesn't
/// have it. A fall in rank isn't offered as "places climbed".
({String value, String caption})? statOf(CardStat stat, WrappedReport r) => switch (stat) {
  CardStat.stars when r.stars != null => (
    value: '${r.stars!.gained >= 0 ? '+' : '−'}${compactNumber(r.stars!.gained.abs())}',
    caption: 'stars',
  ),
  CardStat.releases when r.releases != null => (
    value: groupedNumber(r.releases!.count),
    caption: r.releases!.count == 1 ? 'release' : 'releases',
  ),
  CardStat.climbed when (r.standing?.climbed ?? 0) > 0 => (
    value: '↑${groupedNumber(r.standing!.climbed!)}',
    caption: r.standing!.climbed == 1 ? 'place' : 'places',
  ),
  CardStat.commits when r.commits != null => (
    value: compactNumber(r.commits!.total),
    caption: r.commits!.total == 1 ? 'commit' : 'commits',
  ),
  CardStat.downloads when r.downloads != null => (value: compactNumber(r.downloads!.last), caption: 'downloads / week'),
  CardStat.rank when r.standing != null => (value: '#${groupedNumber(r.standing!.rank)}', caption: 'by stars'),
  _ => null,
};

/// The stats [r] has, in the order they're offered.
List<CardStat> statsOf(WrappedReport r) => [
  for (final s in CardStat.values)
    if (statOf(s, r) != null) s,
];

/// The motifs [r] has data for. The ring always works.
List<CardMotif> motifsOf(WrappedReport r) => [
  CardMotif.ring,
  if (r.stars != null && r.stars!.gained > 0) CardMotif.line,
  if (r.commits != null && r.commits!.total > 0) CardMotif.heat,
];

/// How one card looks: its size, colors, numbers and art. It round-trips
/// through a short code (`l-m-srp-r`) so a shared link can carry it.
class CardSpec {
  const CardSpec({
    this.format = CardFormat.landscape,
    this.palette = CardPalette.midnight,
    this.stats = const [],
    this.motif = CardMotif.ring,
  });

  final CardFormat format;
  final CardPalette palette;

  /// Up to three, in display order.
  final List<CardStat> stats;
  final CardMotif motif;

  /// The default card for [r]: the first three stats it has.
  factory CardSpec.of(WrappedReport r) => CardSpec(stats: statsOf(r).take(3).toList());

  String get code => '${format.code}-${palette.code}-${stats.map((s) => s.code).join()}-${motif.code}';

  /// Reads a [code], falling back to [r]'s default for any part that is
  /// missing, unknown or not available for [r].
  factory CardSpec.parse(String? code, WrappedReport r) {
    final base = CardSpec.of(r);
    final parts = (code ?? '').split('-');
    if (parts.length != 4) return base;
    T pick<T extends Enum>(List<T> values, String Function(T) codeOf, String c, T fallback) =>
        values.where((v) => codeOf(v) == c).firstOrNull ?? fallback;
    final available = statsOf(r), motifs = motifsOf(r);
    final stats = {
      for (final c in parts[2].split('')) ...CardStat.values.where((s) => s.code == c && available.contains(s)),
    }.take(3).toList();
    final motif = pick(CardMotif.values, (m) => m.code, parts[3], base.motif);
    return CardSpec(
      format: pick(CardFormat.values, (f) => f.code, parts[0], base.format),
      palette: pick(CardPalette.values, (p) => p.code, parts[1], base.palette),
      stats: stats.isEmpty ? base.stats : stats,
      motif: motifs.contains(motif) ? motif : base.motif,
    );
  }

  CardSpec copyWith({CardFormat? format, CardPalette? palette, List<CardStat>? stats, CardMotif? motif}) => CardSpec(
    format: format ?? this.format,
    palette: palette ?? this.palette,
    stats: stats ?? this.stats,
    motif: motif ?? this.motif,
  );

  /// This spec with [stat] switched on or off. At most three stay on: adding
  /// a fourth drops the oldest; the last one can't be switched off.
  CardSpec toggle(CardStat stat) {
    if (stats.contains(stat)) {
      return stats.length == 1 ? this : copyWith(stats: [...stats]..remove(stat));
    }
    final next = [...stats, stat];
    return copyWith(stats: next.length > 3 ? next.sublist(next.length - 3) : next);
  }
}

/// `dio-wrapped-2026-square.png`.
String cardFileName(WrappedReport r, CardFormat format) => '${r.id}-wrapped-${r.year}-${format.name}.png';
