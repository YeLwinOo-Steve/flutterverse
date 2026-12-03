import 'dart:async';

import 'package:universal_web/js_interop.dart';
import 'package:universal_web/web.dart' as web;

/// [canvas] as a PNG, or null if the browser can't encode it.
Future<web.Blob?> canvasBlob(web.HTMLCanvasElement canvas) {
  final done = Completer<web.Blob?>();
  try {
    canvas.toBlob(((web.Blob? blob) => done.complete(blob)).toJS, 'image/png');
  } on Object {
    done.complete(null);
  }
  return done.future;
}

/// Saves [canvas] as a PNG named [fileName].
void downloadCanvas(web.HTMLCanvasElement canvas, String fileName) {
  web.HTMLAnchorElement()
    ..href = canvas.toDataURL('image/png')
    ..download = fileName
    ..click();
}

/// Puts [canvas] on the clipboard as an image, to paste into a post or a
/// chat. False where the browser doesn't allow it (Firefox, by default).
Future<bool> copyCanvas(web.HTMLCanvasElement canvas) async {
  try {
    final blob = await canvasBlob(canvas);
    if (blob == null) return false;
    final item = web.ClipboardItem({'image/png': blob}.jsify() as JSObject);
    await web.window.navigator.clipboard.write([item].toJS).toDart;
    return true;
  } on Object {
    return false;
  }
}

Future<bool> copyText(String text) async {
  try {
    await web.window.navigator.clipboard.writeText(text).toDart;
    return true;
  } on Object {
    return false;
  }
}

@JS('navigator.share')
external JSFunction? get _share;

/// Whether the browser has a share sheet (phones, and Safari on a Mac).
bool get hasShareSheet {
  try {
    return _share != null;
  } on Object {
    return false;
  }
}

/// Opens the system share sheet with [canvas] attached as a PNG, so it can
/// go straight to Instagram, WhatsApp or anything else installed. Falls
/// back to sharing the text and link where files aren't accepted. False
/// when nothing was shared (no share sheet, or the person closed it).
Future<bool> shareCanvas(
  web.HTMLCanvasElement canvas, {
  required String fileName,
  required String text,
  required String url,
}) async {
  if (!hasShareSheet) return false;
  final nav = web.window.navigator;
  try {
    final blob = await canvasBlob(canvas);
    if (blob != null) {
      final file = web.File([blob].toJS, fileName, web.FilePropertyBag(type: 'image/png'));
      final withFile = web.ShareData(text: '$text $url', files: [file].toJS);
      if (nav.canShare(withFile)) {
        await nav.share(withFile).toDart;
        return true;
      }
    }
    await nav.share(web.ShareData(text: text, url: url)).toDart;
    return true;
  } on Object {
    return false;
  }
}

/// Opens a platform's compose page in a new tab.
void openCompose(Uri url) => web.window.open(url.toString(), '_blank', 'noopener');
