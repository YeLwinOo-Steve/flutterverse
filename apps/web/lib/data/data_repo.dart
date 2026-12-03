import 'dart:async';
import 'dart:convert';

import 'package:fv_core/fv_core.dart';
import 'package:http/http.dart' as http;

/// Client-side access to the static JSON, cached in memory so moving
/// between widgets never downloads a file twice.
abstract final class DataRepo {
  static final _cache = <String, Future<Map<String, Object?>>>{};

  static Future<Map<String, Object?>> _get(String path) => _cache.putIfAbsent(path, () async {
    final res = await http.get(Uri.base.resolve('/data/$path'));
    if (res.statusCode != 200) {
      unawaited(_cache.remove(path)); // Let the next call retry.
      throw http.ClientException('HTTP ${res.statusCode}', res.request?.url);
    }
    return jsonDecode(res.body) as Map<String, Object?>;
  });

  static Future<IndexFile> index() async => IndexFile.fromJson(await _get('index.json'));

  /// Empty when the file is missing, as before the first ingest that writes
  /// it: Doctor still works, it just can't flag untracked discontinued ones.
  static Future<DiscontinuedFile> discontinued() async {
    try {
      return DiscontinuedFile.fromJson(await _get('discontinued.json'));
    } on Object {
      return const DiscontinuedFile();
    }
  }

  static Future<WrappedIndex> wrappedIndex() async => WrappedIndex.fromJson(await _get('wrapped/index.json'));

  /// [id]'s Wrapped report, from its shard. Null when it has none.
  static Future<WrappedReport?> wrappedReport(String id) async =>
      WrappedShard.fromJson(await _get('wrapped/s/${wrappedShardOf(id)}.json')).reports[id];
}
