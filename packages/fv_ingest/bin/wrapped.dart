import 'dart:convert';
import 'dart:io';

import 'package:args/args.dart';
import 'package:fv_core/fv_core.dart';
import 'package:fv_ingest/fv_ingest.dart';
import 'package:path/path.dart' as p;

/// Writes `wrapped/index.json` and the report shards from the frozen year.
/// No network: see [writeWrapped].
void main(List<String> args) {
  final parser = ArgParser()
    ..addOption('data', defaultsTo: 'apps/web/web/data', help: 'The generated JSON; wrapped/ is written inside.')
    ..addOption('history', defaultsTo: '.history', help: 'Where wrapped-<year>/ lives.')
    ..addOption('year', defaultsTo: '2026')
    ..addOption('pages', defaultsTo: '1000', help: 'How many projects get a pre-rendered page.')
    ..addFlag('help', abbr: 'h', negatable: false);

  final ArgResults opts;
  try {
    opts = parser.parse(args);
  } on FormatException catch (e) {
    stderr.writeln('${e.message}\n\n${parser.usage}');
    exit(64);
  }
  if (opts.flag('help')) {
    stdout.writeln('Usage: dart run fv_ingest:wrapped [options]\n\n${parser.usage}');
    return;
  }

  final data = opts.option('data')!;
  final year = int.parse(opts.option('year')!);
  Json? read(String name) {
    final file = File(p.join(data, name));
    return file.existsSync() ? jsonDecode(file.readAsStringSync()) as Json : null;
  }

  final index = read('index.json'), meta = read('meta.json'), discontinued = read('discontinued.json');
  if (index == null) {
    stderr.writeln('No index.json in $data (run the ingest first, or pass --data)');
    exit(66);
  }
  final out = writeWrapped(
    index: IndexFile.fromJson(index),
    discontinued: discontinued == null ? const DiscontinuedFile() : DiscontinuedFile.fromJson(discontinued),
    store: WrappedStore(p.join(opts.option('history')!, 'wrapped-$year')),
    writer: JsonWriter(data),
    now: meta == null ? DateTime.now().toUtc() : Meta.fromJson(meta).generatedAt,
    year: year,
    pages: int.parse(opts.option('pages')!),
    log: stdout.writeln,
  );
  if (out.reports == 0) stdout.writeln('No frozen data for $year yet: run fv_ingest:wrapped_backfill first.');
}
