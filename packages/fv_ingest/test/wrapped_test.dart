import 'dart:convert';
import 'dart:io';

import 'package:fv_core/fv_core.dart';
import 'package:fv_ingest/fv_ingest.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('fv_wrapped'));
  tearDown(() => tmp.deleteSync(recursive: true));

  final now = DateTime.utc(2026, 12, 3, 4);
  const index = IndexFile(
    categories: {},
    projects: [
      ProjectRow(id: 'dio', name: 'dio', pub: 'dio', repo: 'cfug/dio', stars: 5350, maintenance: Maintenance.active),
      ProjectRow(
        id: 'camera',
        name: 'camera',
        pub: 'camera',
        repo: 'flutter/packages',
        repoStars: 5350,
        sharedRepo: true,
      ),
      ProjectRow(id: 'video', name: 'video', pub: 'video', repo: 'flutter/packages', repoStars: 5350, sharedRepo: true),
      ProjectRow(id: 'app', name: 'App', kind: ProjectKind.project, repo: 'me/app', stars: 40),
    ],
  );
  final activity = {
    'cfug/dio': CommitActivity(start: '2025-11-30', days: List.filled(53 * 7, 1), fetched: '2026-12-01'),
  };
  WeeklySeries? downloads(String id) =>
      id == 'dio' ? WeeklySeries(end: '2026-11-29', counts: [for (var i = 0; i < 52; i++) 1000 + i]) : null;

  String page(int n) => File('test/fixtures/star_history_page$n.json').readAsStringSync();

  /// GitHub that knows every repo but `me/app`, counting calls per repo.
  (GithubClient, Map<String, int>) github({int remaining = 4000}) {
    final calls = <String, int>{};
    final client = MockClient((req) async {
      final repo = req.url.pathSegments.sublist(1, 3).join('/');
      calls.update(repo, (n) => n + 1, ifAbsent: () => 1);
      if (repo == 'me/app') return http.Response('{"message":"Not Found"}', 404);
      final n = int.parse(req.url.queryParameters['page']!);
      final headers = {'link': '<https://x?page=${n + 1}>; rel="next"', 'x-ratelimit-remaining': '$remaining'};
      return http.Response(page(n), 200, headers: headers);
    });
    return (GithubClient(client, token: 't', retryDelay: Duration.zero), calls);
  }

  PubDevClient pub({Set<String> failing = const {}}) => PubDevClient(
    MockClient((req) async {
      final name = req.url.pathSegments.last;
      if (failing.contains(name)) return http.Response('boom', 500);
      return http.Response(
        jsonEncode({
          'versions': [
            {'version': '0.9.0', 'published': '2024-03-01T00:00:00Z'},
            {'version': '1.0.0', 'published': '2025-05-01T00:00:00Z'},
            {'version': '1.1.0', 'published': '2026-02-01T00:00:00Z'},
            {'version': '2.0.0-dev.1', 'published': '2026-03-01T00:00:00Z'},
            {'version': '2.0.0', 'published': '2026-04-01T00:00:00Z'},
          ],
        }),
        200,
      );
    }),
    retryDelay: Duration.zero,
  );

  Future<BackfillResult> backfill(
    WrappedStore store, {
    GithubClient? gh,
    PubDevClient? pubDev,
    bool refresh = false,
    int? starLimit,
    DateTime? at,
    Map<String, CommitActivity>? commits,
  }) => runBackfill(
    index: index,
    downloads: downloads,
    activity: commits ?? activity,
    store: store,
    pub: pubDev,
    github: gh,
    now: at ?? now,
    year: 2026,
    refresh: refresh,
    starLimit: starLimit,
    concurrency: 1,
  );

  test('freezes commits, downloads, releases and stars, one star history per repo', () async {
    final store = WrappedStore(p.join(tmp.path, 'wrapped-2026'));
    final (gh, calls) = github();
    final result = await backfill(store, gh: gh, pubDev: pub());

    expect(result.projects, 4);
    expect(result.starsFetched, 2);
    expect(result.starsLeft, 1, reason: 'me/app has no star history');
    expect(calls, {'cfug/dio': 2, 'flutter/packages': 2, 'me/app': 1});

    final dio = store.read('dio')!;
    expect(dio.frozen, '2026-12-03');
    expect(dio.starsNow, 5350);
    expect(dio.stars!.start, '2025-12-28');
    expect(dio.commits!.start, '2025-11-30');
    expect(dio.downloads!.counts, hasLength(52));
    expect([for (final r in dio.releases!) r.version], ['1.1.0', '2.0.0-dev.1', '2.0.0']);
    expect(dio.majors, ['2.0.0']);
    expect(dio.firstPublished, DateTime.utc(2024, 3));
    expect(dio.releasedBefore, DateTime.utc(2025, 5));

    final camera = store.read('camera')!, video = store.read('video')!;
    expect((camera.sharedRepo, camera.starsNow, camera.stars!.days.length), (true, 5350, video.stars!.days.length));
    final app = store.read('app')!;
    expect((app.stars, app.releases, app.commits, app.downloads), (null, null, null, null));
  });

  test('a second run only asks for what is still missing; --refresh asks again', () async {
    final store = WrappedStore(p.join(tmp.path, 'wrapped-2026'));
    await backfill(
      store,
      gh: github().$1,
      pubDev: pub(failing: {'video'}),
    );
    expect(store.read('video')!.releases, isNull, reason: 'pub.dev failed for it');

    final (gh, calls) = github();
    final again = await backfill(store, gh: gh, pubDev: pub());
    expect(calls, {'me/app': 1});
    expect(again.releasesFetched, 1);
    expect(store.read('video')!.releases, hasLength(3));

    final (gh2, calls2) = github();
    await backfill(store, gh: gh2, pubDev: pub(), refresh: true);
    expect(calls2.keys, containsAll(['cfug/dio', 'flutter/packages']));
  });

  test('stops fetching stars when the rate limit runs low or the limit is reached', () async {
    final low = WrappedStore(p.join(tmp.path, 'low'));
    final (gh, calls) = github(remaining: 150);
    final result = await backfill(low, gh: gh);
    expect(calls.keys, ['cfug/dio'], reason: 'the first reply said 150 calls were left');
    expect(result.warnings, contains(contains('rate limit low')));

    final limited = WrappedStore(p.join(tmp.path, 'limited'));
    final (gh2, calls2) = github();
    final two = await backfill(limited, gh: gh2, starLimit: 1);
    expect(calls2.keys, ['cfug/dio']);
    expect(two.starsLeft, 2);
  });

  test('a later run keeps the January days the commit window has dropped', () async {
    final store = WrappedStore(p.join(tmp.path, 'wrapped-2026'));
    await backfill(store);
    final moved = {
      'cfug/dio': CommitActivity(start: '2026-01-04', days: List.filled(52 * 7, 2), fetched: '2027-01-01'),
    };
    await backfill(store, commits: moved, at: DateTime.utc(2027, 1, 1, 4));
    final commits = store.read('dio')!.commits!;
    expect(commits.start, '2025-11-30');
    expect(commits.days.take(35), everyElement(1));
    expect(commits.days.skip(35), everyElement(2));
    expect(store.read('dio')!.frozen, '2027-01-01');
  });

  test('writeWrapped writes the index and shards, and reports the spread', () async {
    final store = WrappedStore(p.join(tmp.path, 'wrapped-2026'));
    await backfill(store, gh: github().$1, pubDev: pub());
    final out = p.join(tmp.path, 'data');
    final logs = <String>[];
    final result = writeWrapped(
      index: index,
      discontinued: const DiscontinuedFile(),
      store: store,
      writer: JsonWriter(out),
      now: now,
      year: 2026,
      pages: 1,
      log: logs.add,
    );

    expect(result.reports, 3, reason: 'app has no slide at all');
    expect(result.pages, 1);
    expect(result.slides['stars'], 3);
    expect(result.slides['standing'], 1, reason: 'the shared repo is not ranked');
    expect(result.titles, {'marathoner': 1, 'none': 2});
    expect(logs, contains(startsWith('Titles: ')));

    Json read(String rel) => jsonDecode(File(p.join(out, rel)).readAsStringSync()) as Json;
    final idx = WrappedIndex.fromJson(read('wrapped/index.json'));
    expect((idx.year, idx.through), (2026, '2026-12-03'));
    expect([for (final e in idx.entries) e.id], ['dio', 'camera', 'video']);
    final dio = idx.entries.first;
    expect((dio.page, dio.title), (true, WrappedTitle.marathoner));
    expect(idx.entries[1].page, isFalse);

    final report = WrappedShard.fromJson(read('wrapped/s/${wrappedShardOf('dio')}.json')).reports['dio']!;
    expect(report.stars!.gained, 338);
    expect(report.stars!.start, 5012);
    expect(report.releases!.count, 3);
    expect(report.commits!.total, 337);
    expect(report.downloads!.weekly, hasLength(47));
    expect(report.standing!.rank, 1);
    expect(report.verdict, Verdict.healthy);

    // A shard nothing maps to any more is removed.
    File(p.join(out, 'wrapped/s/zz.json')).writeAsStringSync('{}');
    writeWrapped(
      index: index,
      discontinued: const DiscontinuedFile(),
      store: store,
      writer: JsonWriter(out),
      now: now,
      year: 2026,
    );
    expect(File(p.join(out, 'wrapped/s/zz.json')).existsSync(), isFalse);
  });
}
