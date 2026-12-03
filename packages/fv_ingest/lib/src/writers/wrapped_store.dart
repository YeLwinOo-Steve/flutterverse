import 'dart:convert';
import 'dart:io';

import 'package:fv_core/fv_core.dart';
import 'package:path/path.dart' as p;

/// One `<id>.json` per project under `history/wrapped-<year>/`, holding its
/// frozen [WrappedRaw].
class WrappedStore {
  WrappedStore(this.dir);

  final String dir;

  File _file(String id) => File(p.join(dir, '$id.json'));

  WrappedRaw? read(String id) {
    final file = _file(id);
    if (!file.existsSync()) return null;
    return WrappedRaw.fromJson(jsonDecode(file.readAsStringSync()) as Json);
  }

  void write(WrappedRaw raw) {
    _file(raw.id)
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(jsonEncode(raw.toJson()));
  }
}
