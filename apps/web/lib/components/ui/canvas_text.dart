import 'package:universal_web/js_interop.dart';
import 'package:universal_web/web.dart' as web;

/// Draws [s] on [c] at ([x], [y]) in a CSS [font] and [color]. Shared by the
/// share cards, which are drawn on a canvas so they cost nothing to serve.
void canvasText(
  web.CanvasRenderingContext2D c,
  String s,
  num x,
  num y, {
  required String font,
  required String color,
  String align = 'left',
}) {
  c
    ..font = font
    ..fillStyle = color.toJS
    ..textAlign = align
    ..fillText(s, x, y);
}

/// [s], cut with an ellipsis to fit [maxWidth] pixels in [font].
String fitText(web.CanvasRenderingContext2D c, String s, String font, num maxWidth) {
  c.font = font;
  if (c.measureText(s).width <= maxWidth) return s;
  var out = s;
  while (out.isNotEmpty && c.measureText('$out…').width > maxWidth) {
    out = out.substring(0, out.length - 1);
  }
  return '$out…';
}

/// Resolves once the site's fonts are ready to draw with, so a card made
/// right after page load doesn't come out in a fallback font. Never fails.
Future<void> canvasFontsReady() async {
  try {
    await Future.wait([
      web.document.fonts.load("600 48px 'Geist'").toDart,
      web.document.fonts.load("400 24px 'Geist'").toDart,
      web.document.fonts.load("500 22px 'Geist Mono'").toDart,
      web.document.fonts.load("900 expanded 48px 'Archivo'").toDart,
    ]).timeout(const Duration(seconds: 3));
  } on Object {
    // Draw with whatever is loaded.
  }
}
