import 'dart:convert';
import 'dart:io';

import 'package:args/args.dart';
import 'package:fv_core/fv_core.dart';
import 'package:fv_ingest/fv_ingest.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

/// Freezes a year of stars, commits, downloads and releases for Wrapped.
/// Run it by hand (or from `wrapped-backfill.yml`), not daily: see
/// [runBackfill].
Future<void> main(List<String> args) async {
  final parser = ArgParser()
    ..addOption('data', defaultsTo: 'apps/web/web/data', help: 'The generated JSON: index.json and p/.')
    ..addOption('history', defaultsTo: '.history', help: 'Where activity.json and wrapped-<year>/ live.')
    ..addOption('year', defaultsTo: '2026')
    ..addOption('star-limit', help: 'Max repos to fetch star history for this run.')
    ..addOption('concurrency', defaultsTo: '4', help: 'Max parallel requests.')
    ..addFlag('refresh', negatable: false, help: 'Fetch stars and releases again, even where stored.')
    ..addFlag('offline', negatable: false, help: 'Only freeze commits and downloads; no network.')
    ..addFlag('help', abbr: 'h', negatable: false);

  final ArgResults opts;
  try {
    opts = parser.parse(args);
  } on FormatException catch (e) {
    stderr.writeln('${e.message}\n\n${parser.usage}');
    exit(64);
  }
  if (opts.flag('help')) {
    stdout.writeln('Usage: dart run fv_ingest:wrapped_backfill [options]\n\n${parser.usage}');
    return;
  }

  final data = opts.option('data')!, history = opts.option('history')!;
  final year = int.parse(opts.option('year')!);
  final indexFile = File(p.join(data, 'index.json'));
  if (!indexFile.existsSync()) {
    stderr.writeln('No index.json in $data (run the ingest first, or pass --data)');
    exit(66);
  }
  final index = IndexFile.fromJson(jsonDecode(indexFile.readAsStringSync()) as Json);
  final offline = opts.flag('offline');
  final token = Platform.environment['GITHUB_TOKEN'];
  if (!offline && (token == null || token.isEmpty)) {
    stderr.writeln('GITHUB_TOKEN is not set: star history will be skipped.');
  }

  WeeklySeries? downloads(String id) {
    final file = File(p.join(data, 'p', '$id.json'));
    if (!file.existsSync()) return null;
    final pub = ProjectDetail.fromJson(jsonDecode(file.readAsStringSync()) as Json).pub;
    final counts = pub?.weeklyDownloads, end = pub?.weeklyDownloadsEnd;
    return counts == null || end == null ? null : WeeklySeries(end: Snapshot.dayOf(end), counts: counts);
  }

  final client = http.Client();
  try {
    final result = await runBackfill(
      index: index,
      downloads: downloads,
      activity: ActivityStore(p.join(history, 'activity.json')).read(),
      store: WrappedStore(p.join(history, 'wrapped-$year')),
      pub: offline ? null : PubDevClient(client),
      github: offline || token == null || token.isEmpty ? null : GithubClient(client, token: token),
      now: DateTime.now().toUtc(),
      year: year,
      refresh: opts.flag('refresh'),
      concurrency: int.parse(opts.option('concurrency')!),
      starLimit: opts.option('star-limit') == null ? null : int.parse(opts.option('star-limit')!),
      log: stdout.writeln,
    );
    stdout.writeln(
      'Froze ${result.projects} projects (${result.warnings.length} warnings)'
      '${result.starsLeft > 0 ? '; run again for the ${result.starsLeft} repos still without stars' : ''}',
    );
  } finally {
    client.close();
  }
}
