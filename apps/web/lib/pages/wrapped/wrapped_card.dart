import 'dart:math' as math;

import 'package:fv_core/fv_core.dart';
import 'package:universal_web/js_interop.dart';
import 'package:universal_web/web.dart' as web;

import '../../components/ui/canvas_text.dart';
import 'card_spec.dart';
import 'story_data.dart';
import 'story_viz.dart';

String _sans(num size, [int weight = 600]) => "$weight ${size.round()}px 'Geist',sans-serif";
String _mono(num size) => "500 ${size.round()}px 'Geist Mono',monospace";

/// The story's display face: Archivo at its widest and heaviest.
String _display(num size) => "900 expanded ${size.round()}px 'Archivo','Geist',sans-serif";

/// A rectangle on the card, in canvas pixels.
typedef _Box = ({double x, double y, double w, double h});

/// Where things go on a card of one format: a block of words on the card's
/// own color and one solid panel of the accent color that holds the picture.
/// Wide cards put them side by side; tall ones stack words, panel, numbers.
/// Text sizes are multiples of [unit], so the formats share one drawing
/// function, and everything hangs off the same [pad].
class _Layout {
  const _Layout({
    required this.unit,
    required this.pad,
    required this.textWidth,
    required this.panel,
    required this.eyebrowY,
    required this.nameY,
    required this.ruleY,
    required this.footY,
  });

  final double unit, pad, textWidth, eyebrowY, nameY, ruleY, footY;
  final _Box panel;

  factory _Layout.of(CardFormat f) {
    final w = f.width.toDouble(), h = f.height.toDouble();
    return switch (f) {
      CardFormat.landscape => _Layout(
        unit: 1,
        pad: 56,
        textWidth: w * 0.58 - 112,
        panel: (x: w * 0.58, y: 0, w: w * 0.42, h: h),
        eyebrowY: 84,
        nameY: 232,
        ruleY: 404,
        footY: 580,
      ),
      CardFormat.square => _Layout(
        unit: 1.2,
        pad: 72,
        textWidth: w - 144,
        panel: (x: 0, y: 430, w: w, h: 320),
        eyebrowY: 112,
        nameY: 268,
        ruleY: 806,
        footY: h - 62,
      ),
      CardFormat.story => _Layout(
        unit: 1.5,
        pad: 84,
        textWidth: w - 168,
        panel: (x: 0, y: 700, w: w, h: 620),
        eyebrowY: 210,
        nameY: 420,
        ruleY: 1400,
        // Stories keep their bottom edge for the app's own controls.
        footY: h - 220,
      ),
    };
  }

  /// The panel, inset by the card's padding: where the picture is drawn.
  _Box get art {
    // A full-width band needs less air above and below than a side panel.
    final inset = panel.x == 0 ? pad * 0.6 : pad;
    return (x: panel.x + pad, y: panel.y + inset, w: panel.w - pad * 2, h: panel.h - inset * 2);
  }
}

double _luminance(String hex) {
  double channel(int at) {
    final v = int.parse(hex.substring(at, at + 2), radix: 16) / 255;
    return v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  }

  return 0.2126 * channel(1) + 0.7152 * channel(3) + 0.0722 * channel(5);
}

/// The color to draw with on top of the accent: whichever of the card's own
/// two colors stands out more against it.
String _onAccent(CardPalette p) {
  final accent = _luminance(p.accent);
  double contrast(String c) {
    final l = _luminance(c);
    return (math.max(l, accent) + 0.05) / (math.min(l, accent) + 0.05);
  }

  return contrast(p.bg) >= contrast(p.fg) ? p.bg : p.fg;
}

/// The card's flat background and its panel of accent color.
void _frame(web.CanvasRenderingContext2D c, CardFormat f, CardPalette p, _Box panel) {
  c
    ..fillStyle = p.bg.toJS
    ..fillRect(0, 0, f.width, f.height)
    ..fillStyle = p.accent.toJS
    ..fillRect(panel.x, panel.y, panel.w, panel.h);
}

/// A filled rounded rectangle.
void _round(web.CanvasRenderingContext2D c, double x, double y, double w, double h, double r) {
  final k = math.min(r, math.min(w, h) / 2);
  c
    ..beginPath()
    ..moveTo(x + k, y)
    ..arcTo(x + w, y, x + w, y + h, k)
    ..arcTo(x + w, y + h, x, y + h, k)
    ..arcTo(x, y + h, x, y, k)
    ..arcTo(x, y, x + w, y, k)
    ..closePath()
    ..fill();
}

/// A horizontal rule.
void _rule(web.CanvasRenderingContext2D c, double x, double y, double w, String color, [double weight = 2]) {
  c
    ..fillStyle = color.toJS
    ..fillRect(x, y, w, weight);
}

/// [text] in the display face at the largest size up to [size] that fits
/// [maxWidth], so a long package name shrinks instead of being cut.
void _fitDisplay(
  web.CanvasRenderingContext2D c,
  String text,
  double x,
  double y, {
  required double size,
  required double maxWidth,
  required String color,
  String align = 'left',
}) {
  var s = size;
  c.font = _display(s);
  final width = c.measureText(text).width;
  if (width > maxWidth) s = math.max(size * 0.3, s * maxWidth / width);
  canvasText(c, text, x, y, font: _display(s), color: color, align: align);
}

/// A many-pointed seal with the year in it.
void _seal(web.CanvasRenderingContext2D c, _Box box, CardPalette p, WrappedReport r) {
  final cx = box.x + box.w / 2, cy = box.y + box.h / 2;
  final outer = math.min(box.w, box.h) / 2, inner = outer * 0.8;
  const points = 14;
  c
    ..fillStyle = _onAccent(p).toJS
    ..beginPath();
  for (var i = 0; i < points * 2; i++) {
    final radius = i.isEven ? outer : inner, angle = math.pi * i / points - math.pi / 2;
    final x = cx + radius * math.cos(angle), y = cy + radius * math.sin(angle);
    i == 0 ? c.moveTo(x, y) : c.lineTo(x, y);
  }
  c
    ..closePath()
    ..fill();
  _fitDisplay(
    c,
    '${r.year}',
    cx,
    cy + outer * 0.13,
    size: outer * 0.42,
    maxWidth: inner * 1.5,
    color: p.accent,
    align: 'center',
  );
}

/// Stars by month as twelve bars standing on the box's bottom edge and
/// filling its width, the best month solid and the rest faint.
void _blocks(web.CanvasRenderingContext2D c, _Box box, CardPalette p, StarsSlide stars, int year) {
  final heights = shares(monthSums(stars.daily, year));
  final gap = box.w * 0.022, bar = (box.w - gap * 11) / 12;
  c.fillStyle = _onAccent(p).toJS;
  for (final (m, share) in heights.indexed) {
    final height = math.max(bar * 0.2, share * box.h);
    c.globalAlpha = stars.bestMonth == m + 1 ? 1 : 0.3;
    _round(c, box.x + m * (bar + gap), box.y + box.h - height, bar, height, bar * 0.16);
  }
  c.globalAlpha = 1;
}

/// The year's commits as squares, a column to a week: one long strip where
/// the box is wide, two half-years stacked where that draws them bigger.
void _heat(web.CanvasRenderingContext2D c, _Box box, CardPalette p, CommitsSlide commits, WrappedReport r) {
  final levels = heatLevels(commits.daily);
  final offset = firstWeekday(r.year);
  const k = 0.16; // gap, as a share of a cell
  double cellFor(int bands) {
    final weeks = (54 / bands).ceil(), rows = bands * 7 + (bands - 1);
    return math.min(box.w / (weeks + (weeks - 1) * k), box.h / (rows + (rows - 1) * k));
  }

  final bands = cellFor(2) > cellFor(1) ? 2 : 1;
  final weeks = (54 / bands).ceil();
  final cell = cellFor(bands), gap = cell * k, step = cell + gap;
  final rows = bands * 7 + (bands - 1);
  final left = box.x + (box.w - (weeks * step - gap)) / 2;
  final top = box.y + (box.h - (rows * step - gap)) / 2;
  c.fillStyle = _onAccent(p).toJS;
  for (var day = 0; day < levels.length && day < r.days; day++) {
    final slot = day + offset, week = slot ~/ 7, band = week ~/ weeks;
    c.globalAlpha = 0.12 + 0.22 * levels[day];
    _round(c, left + (week % weeks) * step, top + (band * 8 + slot % 7) * step, cell, cell, cell * 0.22);
  }
  c.globalAlpha = 1;
}

/// Draws [r]'s share card on [c], whose canvas must be [spec]'s format in
/// size. One function for every format, palette and motif, so the preview
/// image, the download and the story's last step can't drift apart.
void drawWrappedCard(web.CanvasRenderingContext2D c, WrappedReport r, CardSpec spec) {
  final f = spec.format, p = spec.palette;
  final l = _Layout.of(f);
  final u = l.unit, x = l.pad, right = l.pad + l.textWidth;
  final on = _onAccent(p);
  _frame(c, f, p, l.panel);

  // The panel: its picture, and a line saying what the picture is.
  final art = l.art;
  final label = switch (spec.motif) {
    CardMotif.line when r.stars != null => 'STARS BY MONTH',
    CardMotif.heat when r.commits != null => 'COMMITS BY DAY',
    _ => null,
  };
  final labelRoom = label == null ? 0.0 : 40 * u;
  final _Box picture = (x: art.x, y: art.y + labelRoom, w: art.w, h: art.h - labelRoom);
  if (label != null) canvasText(c, label, art.x, art.y + 16 * u, font: _mono(20 * u), color: on);
  switch (spec.motif) {
    case CardMotif.line when r.stars != null:
      _blocks(c, picture, p, r.stars!, r.year);
    case CardMotif.heat when r.commits != null:
      _heat(c, picture, p, r.commits!, r);
    default:
      _seal(c, picture, p, r);
  }

  // The words: who, and what kind of year.
  canvasText(c, 'FLUTTERVERSE WRAPPED', x, l.eyebrowY, font: _mono(20 * u), color: p.fg);
  canvasText(c, '${r.year}', right, l.eyebrowY, font: _mono(20 * u), color: p.fg, align: 'right');
  _fitDisplay(c, r.name, x, l.nameY, size: 104 * u, maxWidth: l.textWidth, color: p.fg);
  final verdict = r.verdict == null ? null : (r.rising ? 'Rising' : r.verdict!.label);
  final headline = r.title?.label ?? verdict;
  if (headline != null) {
    final font = _sans(24 * u, 700);
    final chipTop = l.nameY + 30 * u, chipHeight = 44 * u;
    c.font = font;
    final chipWidth = c.measureText(headline).width + 32 * u;
    c.fillStyle = p.accent.toJS;
    _round(c, x, chipTop, chipWidth, chipHeight, 8 * u);
    canvasText(c, headline, x + 16 * u, chipTop + 31 * u, font: font, color: on);
    final under = r.title == null ? 'Pubspec Doctor verdict today' : r.title!.blurb;
    final underFont = _sans(22 * u, 500);
    canvasText(
      c,
      fitText(c, under, underFont, l.textWidth),
      x,
      chipTop + chipHeight + 36 * u,
      font: underFont,
      color: p.muted,
    );
  }

  // The numbers: three columns under one rule, whatever is in them.
  _rule(c, x, l.ruleY, l.textWidth, p.fg, 2 * u);
  final column = l.textWidth / 3;
  final stats = [for (final s in spec.stats) ?statOf(s, r)];
  for (final (n, s) in stats.indexed) {
    final sx = x + column * n;
    _fitDisplay(c, s.value, sx, l.ruleY + 74 * u, size: 54 * u, maxWidth: column - 20 * u, color: p.fg);
    canvasText(c, s.caption, sx, l.ruleY + 104 * u, font: _sans(20 * u, 500), color: p.muted);
  }

  canvasText(c, 'flutterverse.org/wrapped', x, l.footY, font: _mono(20 * u), color: p.fg);
  if (r.title != null && verdict != null) {
    canvasText(c, 'Verdict: $verdict', right, l.footY, font: _sans(20 * u, 500), color: p.muted, align: 'right');
  }
}

/// Draws a head to head's card: both names, each round, and the score in
/// the accent panel.
void drawDuelCard(web.CanvasRenderingContext2D c, WrappedDuel duel, CardFormat f, CardPalette p) {
  final w = f.width.toDouble(), h = f.height.toDouble();
  final wide = f == CardFormat.landscape;
  final l = _Layout.of(f);
  final u = l.unit, x = l.pad, right = l.pad + l.textWidth;
  final on = _onAccent(p);
  final a = duel.a, b = duel.b;
  final (sa, sb) = duel.score;
  // Tall cards give the score a shorter band, so the rounds fit under it.
  final _Box panel = switch (f) {
    CardFormat.landscape => l.panel,
    CardFormat.square => (x: 0, y: 330, w: w, h: 300),
    CardFormat.story => (x: 0, y: 560, w: w, h: 480),
  };
  _frame(c, f, p, panel);

  canvasText(c, 'FLUTTERVERSE WRAPPED', x, l.eyebrowY, font: _mono(20 * u), color: p.fg);
  canvasText(c, '${a.year} · HEAD TO HEAD', right, l.eyebrowY, font: _mono(20 * u), color: p.fg, align: 'right');

  final nameSize = (wide ? 46 : 54) * u;
  var y = l.eyebrowY + (wide ? 76 : 100) * u;
  _fitDisplay(c, a.name, x, y, size: nameSize, maxWidth: l.textWidth, color: p.fg);
  y += nameSize * 1.15;
  canvasText(c, 'vs', x, y, font: _sans(nameSize * 0.5, 500), color: p.muted);
  final vsWidth = (c..font = _sans(nameSize * 0.5, 500)).measureText('vs ').width + 6 * u;
  _fitDisplay(c, b.name, x + vsWidth, y, size: nameSize, maxWidth: l.textWidth - vsWidth, color: p.fg);

  // The score, centered in the panel.
  final cx = panel.x + panel.w / 2, cy = panel.y + panel.h / 2;
  final scoreSize = math.min(panel.h * 0.5, panel.w * 0.3);
  _fitDisplay(
    c,
    '$sa–$sb',
    cx,
    cy + scoreSize * 0.3,
    size: scoreSize,
    maxWidth: panel.w - l.pad * 2,
    color: on,
    align: 'center',
  );
  canvasText(c, 'ROUNDS WON', cx, cy + scoreSize * 0.3 + 44 * u, font: _mono(20 * u), color: on, align: 'center');

  // The rounds: each side's number either end of a rule, the winner's in
  // the accent.
  final rows = [
    for (final slide in duelSlidesOf(a, b))
      if (roundOf(slide) case final round?) (duelCopyOf(slide, a, b), duel.winner(round)),
  ];
  final top = wide ? y + 34 * u : panel.y + panel.h + 30 * u;
  final step = math.min((wide ? 52 : 70) * u, (l.footY - 40 * u - top) / math.max(rows.length, 1));
  final valueFont = _sans(math.min(28 * u, step * 0.5), 700), labelFont = _sans(math.min(17 * u, step * 0.32), 500);
  var rowY = top;
  for (final (copy, winner) in rows) {
    _rule(c, x, rowY, l.textWidth, p.line, u);
    final base = rowY + step * 0.66;
    canvasText(c, copy.a, x, base, font: valueFont, color: winner == 0 ? p.accent : p.fg);
    canvasText(c, copy.b, right, base, font: valueFont, color: winner == 1 ? p.accent : p.fg, align: 'right');
    canvasText(
      c,
      fitText(c, copy.label, labelFont, l.textWidth * 0.42),
      x + l.textWidth / 2,
      base,
      font: labelFont,
      color: p.muted,
      align: 'center',
    );
    rowY += step;
  }

  canvasText(c, 'flutterverse.org/wrapped', x, l.footY, font: _mono(20 * u), color: p.fg);
  if (!wide || h > 600) {
    final note = fitText(c, coverage(a), _sans(20 * u, 500), l.textWidth - 330 * u);
    canvasText(c, note, right, l.footY, font: _sans(20 * u, 500), color: p.muted, align: 'right');
  }
}

/// Sizes [canvas] for [format] and returns its context.
web.CanvasRenderingContext2D cardContext(web.HTMLCanvasElement canvas, CardFormat format) {
  canvas
    ..width = format.width
    ..height = format.height;
  return canvas.getContext('2d') as web.CanvasRenderingContext2D;
}
