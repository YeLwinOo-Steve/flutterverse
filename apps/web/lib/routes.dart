import 'package:fv_core/fv_core.dart';
import 'package:jaspr/jaspr.dart';
import 'package:jaspr_router/jaspr_router.dart';

import 'app.dart';
import 'components/layout/seo.dart';
import 'data/author.dart';
import 'data/full_index.dart';
import 'data/site_data.dart';
import 'data/view.dart';
import 'pages/about/about_page.dart';
import 'pages/detail/detail_page.dart';
import 'pages/doctor/doctor_page.dart';
import 'pages/explore/category_page.dart';
import 'pages/explore/explore_view.dart';
import 'pages/hof/developer_card.dart';
import 'pages/hof/hof_page.dart';
import 'pages/hof/hof_share.dart';
import 'pages/hof/inductee_card.dart';
import 'pages/hof/og_card.dart';
import 'pages/hof/profile_page.dart';
import 'pages/home/home_page.dart';
import 'pages/jobs/jobs_page.dart';
import 'pages/projects/projects_view.dart';
import 'pages/pub/pub_view.dart';
import 'pages/rankings/rankings_view.dart';
import 'pages/roadmap/roadmap_view.dart';
import 'pages/wrapped/story_data.dart';
import 'pages/wrapped/wrapped_page.dart';

String _title(String page) => '$page · $siteName';

/// A pre-rendered route with its search metadata. A [noindex] page should
/// also match `--sitemap-exclude` in `deploy-web.yml`.
Route _page(
  String path, {
  required String title,
  required String description,
  required Component Function() builder,
  List<Map<String, Object?>> jsonLd = const [],
  RouteSettings? settings,
  bool noindex = false,
  String? image,
  String? imageAlt,
}) => Route(
  path: path,
  title: title,
  settings: noindex ? null : settings ?? const RouteSettings(changeFreq: ChangeFreq.daily),
  builder: (_, _) => Component.fragment([
    Seo(
      title: title,
      description: description,
      path: path,
      jsonLd: jsonLd,
      noindex: noindex,
      image: image,
      imageAlt: imageAlt,
    ),
    builder(),
  ]),
);

final _routesOf = Expando<List<RouteBase>>();

/// Every pre-rendered route. Static generation can't use path params, so
/// detail and category pages get one route each.
///
/// Built once per [data]: the app is rendered again for every page, and
/// building some 11,000 routes each time made the build take over an hour.
List<RouteBase> siteRoutes(SiteData data) => _routesOf[data] ??= _buildRoutes(data);

List<RouteBase> _buildRoutes(SiteData data) {
  final index = data.index;
  final byAuthor = authorIndex(index.projects);
  final now = data.now.toIso8601String();
  final edition = data.hallOfFame.edition;
  return [
    _page(
      '/',
      title: '$siteName: Flutter & Dart package rankings and trends',
      description:
          'Daily rankings of Flutter and Dart packages, apps and tools by GitHub stars, '
          'pub.dev likes, downloads and momentum. See what is trending in Flutter.',
      jsonLd: [
        {
          '@type': 'WebSite',
          'name': siteName,
          'alternateName': ['Flutter Verse', 'flutterverse'],
          'url': '$siteUrl/',
          'description': 'Daily rankings and trends for Flutter and Dart packages and projects.',
        },
      ],
      builder: () => HomePage(data),
    ),
    _page(
      '/rankings',
      title: _title('Flutter package rankings by stars and momentum'),
      description:
          'The top Flutter and Dart packages and projects, ranked by GitHub stars, star growth, '
          'momentum, pub.dev likes and downloads. Refreshed every day.',
      builder: () => RankingsView(index: previewOf(index, RankingsView.previewRows(index))),
    ),
    _page(
      '/projects',
      title: _title('All Flutter & Dart projects and packages'),
      description:
          'Browse every popular Flutter and Dart package, open source app and tool. Filter by category, '
          'SDK and platform, and sort by stars, pub points or momentum.',
      builder: () => ProjectsView(
        index: previewOf(index, ProjectsView.previewRows(index, data.now)),
        total: index.projects.length,
        now: now,
      ),
    ),
    _page(
      '/pub',
      title: _title('pub.dev packages: likes, points and downloads'),
      description:
          'Likes, pub points and downloads for every tracked Dart and Flutter package on pub.dev, '
          'including every Flutter Favorite.',
      builder: () => PubView(
        index: previewOf(index, PubView.previewRows(index, data.now)),
        total: index.projects.where((r) => r.isPublished).length,
        now: now,
      ),
    ),
    _page(
      '/doctor',
      title: _title('Pubspec Doctor: check your Flutter dependencies'),
      description:
          'Paste a pubspec.yaml, pubspec.lock or package list and see which Flutter and Dart dependencies are '
          'healthy, stable, slowing or discontinued, with alternatives. Runs in your browser.',
      builder: () => DoctorPage(now: data.now, tracked: index.projects.where((r) => r.isPublished).length),
    ),
    _page(
      '/jobs',
      title: _title('Flutter jobs: open Flutter and Dart developer roles'),
      description:
          'Open Flutter and Dart developer jobs, pulled every day from companies\' own hiring pages. '
          'Filter by remote and search by title, company or location, then apply on the company\'s site.',
      builder: () => JobsPage(jobs: data.jobs, now: data.jobs.generatedAt ?? data.now),
    ),
    _page(
      '/hall-of-fame',
      title: _title('Flutter Hall of Fame${edition == null ? '' : ' ${edition.year}'}'),
      description:
          'The Flutterverse Hall of Fame: standout Flutter and Dart developers and open source '
          'projects, curated every year by the community.',
      jsonLd: [
        breadcrumbs([('Flutterverse', '/'), ('Hall of Fame', '/hall-of-fame')]),
      ],
      builder: () => HofPage(data),
    ),
    if (edition != null) ...[
      for (final d in edition.developers) _hofDeveloper(data, d, edition.year),
      for (final e in edition.projects)
        if (data.row(e.id) case final row?) _hofProject(e, row, edition.year),
    ],
    _page(
      '/roadmap',
      title: _title('Flutter & Dart learning roadmap'),
      description:
          'A step-by-step roadmap for learning Dart and Flutter, from the language basics to '
          'state management, testing and shipping, with the packages to learn at each stop.',
      builder: () => data.roadmap.tracks.isEmpty
          ? const Component.text('The roadmap is not available yet.')
          : RoadmapView(roadmap: data.roadmap, knownProjects: [for (final r in index.projects) r.id]),
    ),
    _page(
      '/about',
      title: _title('About: how Flutter packages are measured'),
      description:
          'How Flutterverse collects GitHub and pub.dev data every day and scores Flutter and Dart '
          'packages for momentum and maintenance.',
      settings: const RouteSettings(changeFreq: ChangeFreq.monthly),
      builder: () => const AboutPage(),
    ),
    _page(
      '/categories',
      title: _title('Flutter packages by category'),
      description:
          'Find the best Flutter and Dart packages for state management, navigation, networking, '
          'databases, UI, animation, testing and more.',
      builder: () => ExploreView.summarize(index),
    ),
    if (data.wrapped case final wrapped?) ...[
      _page(
        '/wrapped',
        title: _title('Wrapped ${wrapped.year}: a Flutter project’s year in review'),
        description:
            'Flutterverse Wrapped ${wrapped.year}: the year of any Flutter or Dart package in stars, releases, '
            'commits and downloads, as a short story with a card to share. Compare two side by side.',
        jsonLd: [
          breadcrumbs([('Flutterverse', '/'), ('Wrapped ${wrapped.year}', '/wrapped')]),
        ],
        builder: () => WrappedPage(index: wrapped),
      ),
      for (final report in data.wrappedReports.values) _wrapped(report),
    ],
    for (final MapEntry(key: slug, value: label) in index.categories.entries) _category(data, slug, label),
    for (final MapEntry(key: id, value: detail) in data.details.entries) _detail(data, id, detail, byAuthor),
    _page(
      '/404.html',
      title: _title('Page not found'),
      description: 'That page doesn’t exist, or it moved.',
      noindex: true,
      builder: () => const NotFound(),
    ),
  ];
}

Route _category(SiteData data, String slug, String label) {
  final path = '/categories/$slug';
  final rows = [
    for (final r in data.index.projects)
      if (r.categories.contains(slug)) r,
  ]..sort((a, b) => (b.stars ?? 0).compareTo(a.stars ?? 0));
  final topic = switch (slug) {
    'open-source-app' => 'open source Flutter apps',
    'games' => 'Flutter game engines and packages',
    _ => 'Flutter ${_lowerLabel(label)} packages',
  };
  final top = rows.take(3).map((r) => r.name).join(', ');
  return _page(
    path,
    title: _title('Best $topic'),
    description:
        'Compare the best $topic by GitHub stars, pub.dev likes, downloads and momentum'
        '${top.isEmpty ? '.' : ': $top and more.'}',
    jsonLd: [
      breadcrumbs([('Flutterverse', '/'), ('Categories', '/categories'), (label, path)]),
      {
        '@type': 'ItemList',
        'name': 'Best $topic',
        'itemListElement': [
          for (final (i, r) in rows.take(20).indexed)
            {'@type': 'ListItem', 'position': i + 1, 'name': r.name, 'url': pageUrl('/p/${r.id}')},
        ],
      },
    ],
    builder: () => CategoryPage(data: data, slug: slug),
  );
}

Route _detail(SiteData data, String id, ProjectDetail detail, Map<String, List<ProjectRow>> byAuthor) {
  final r = detail.row;
  final path = '/p/$id';
  final sdk = r.sdk ?? 'Flutter';
  final what = r.kind == ProjectKind.package ? '$sdk package' : '$sdk project';
  final facts = [
    if (r.stars case final s?) '${compactNumber(s)} GitHub stars',
    if (r.likes case final l?) '${compactNumber(l)} pub.dev likes',
    if (r.downloads case final d?) '${compactNumber(d)} downloads',
  ];
  return _page(
    path,
    title: _title('${r.name}: $what stats and trends'),
    // Numbers first: the description is clipped to 160 characters.
    description: [
      '${r.name}, a $what${facts.isEmpty ? '' : ': ${facts.join(', ')}'}.',
      ?r.description,
      'Star history, momentum and maintenance, updated daily.',
    ].join(' '),
    settings: RouteSettings(changeFreq: ChangeFreq.daily, lastMod: data.now),
    jsonLd: [
      breadcrumbs([
        ('Flutterverse', '/'),
        if (r.categories.firstOrNull case final c?) (data.index.categories[c] ?? c, '/categories/$c'),
        (r.name, path),
      ]),
      {
        '@type': 'SoftwareSourceCode',
        'name': r.name,
        'description': ?r.description,
        'url': pageUrl(path),
        'programmingLanguage': 'Dart',
        'runtimePlatform': sdk,
        'codeRepository': ?(r.repo == null ? null : 'https://github.com/${r.repo}'),
        'version': ?r.version,
        'sameAs': [
          if (r.pub case final p?) 'https://pub.dev/packages/$p',
          if (r.repo case final repo?) 'https://github.com/$repo',
        ],
      },
    ],
    builder: () => DetailPage(
      detail: detail,
      related: [for (final rel in detail.related) ?data.row(rel)],
      byAuthor: moreByAuthor(r, byAuthor, exclude: detail.related.toSet()),
      categories: data.index.categories,
      now: data.now,
      verdict: data.verdict(r),
      wrapped: switch ((data.wrappedHref(id), data.wrapped)) {
        (final href?, final wrapped?) => (href, wrapped.year),
        _ => null,
      },
    ),
  );
}

/// `/hall-of-fame/dev/<handle>`: a developer's card on a page of its own,
/// so a shared link has their name and picture in its preview. The image is
/// drawn by the deploy from the page's `HofOgCard` (`tool/hof_og.mjs`).
Route _hofDeveloper(SiteData data, HallOfFameDeveloper d, int year) {
  final share = developerShare(d, year);
  final projects = [for (final id in d.projects) ?data.row(id)];
  return _page(
    share.path,
    title: _title('${d.name}: Flutter Hall of Fame $year'),
    description: '${d.name} (@${d.handle}) is in the Flutterverse Hall of Fame $year as ${d.category}. ${d.tagline}',
    image: share.image,
    imageAlt: '${d.name}, ${d.category}, in the Flutterverse Hall of Fame $year',
    settings: const RouteSettings(changeFreq: ChangeFreq.monthly),
    jsonLd: [
      breadcrumbs([('Flutterverse', '/'), ('Hall of Fame', '/hall-of-fame'), (d.name, share.path)]),
    ],
    builder: () => HofProfilePage(
      year: year,
      name: d.name,
      share: share,
      card: DeveloperCard(developer: d, projects: projects),
      og: HofOgCard(
        year: year,
        name: d.name,
        sub: '@${d.handle}',
        category: d.category,
        text: d.tagline,
        imageUrl: 'https://github.com/${d.handle}.png?size=400',
        round: true,
        memorial: d.memorial,
      ),
    ),
  );
}

/// `/hall-of-fame/project/<id>`: the same for an inducted project.
Route _hofProject(HallOfFameProject e, ProjectRow row, int year) {
  final share = projectShare(e, row.name, year);
  return _page(
    share.path,
    title: _title('${row.name}: Flutter Hall of Fame $year'),
    description: '${row.name} is in the Flutterverse Hall of Fame $year as ${e.category}. ${e.reason}',
    image: share.image,
    imageAlt: '${row.name}, ${e.category}, in the Flutterverse Hall of Fame $year',
    settings: const RouteSettings(changeFreq: ChangeFreq.monthly),
    jsonLd: [
      breadcrumbs([('Flutterverse', '/'), ('Hall of Fame', '/hall-of-fame'), (row.name, share.path)]),
    ],
    builder: () => HofProfilePage(
      year: year,
      name: row.name,
      share: share,
      card: InducteeCard(entry: e, row: row),
      og: HofOgCard(
        year: year,
        name: row.name,
        sub: row.owner,
        category: e.category,
        text: e.reason,
        imageUrl: row.avatarUrl,
        initials: row.initials,
        color: row.logoColor,
      ),
    ),
  );
}

/// `/wrapped/<id>`. Its share image is drawn by the deploy from the same
/// card the page offers (`tool/wrapped_og.mjs`), which also puts the site's
/// card there for any it couldn't draw.
Route _wrapped(WrappedReport r) {
  final path = '/wrapped/${r.id}';
  final facts = [
    for (final slide in slidesOf(r))
      if (roundOf(slide) != null) '${copyOf(slide, r).big} ${copyOf(slide, r).label}',
  ];
  return _page(
    path,
    title: _title('${r.name} Wrapped ${r.year}${r.title == null ? '' : ': ${r.title!.label}'}'),
    description:
        '${r.name}’s ${r.year} on Flutterverse${facts.isEmpty ? '.' : ': ${facts.join(', ')}.'} '
        'Play the story and share the card.',
    image: '/og/wrapped/${r.id}.png',
    imageAlt: '${r.name}’s ${r.year} Wrapped card',
    settings: const RouteSettings(changeFreq: ChangeFreq.weekly),
    jsonLd: [
      breadcrumbs([('Flutterverse', '/'), ('Wrapped ${r.year}', '/wrapped'), (r.name, path)]),
    ],
    builder: () => WrappedStoryPage(report: r),
  );
}

/// "State management" → "state management"; acronyms such as "UI" stay.
String _lowerLabel(String label) => label.split(' ').map((w) => w == w.toUpperCase() ? w : w.toLowerCase()).join(' ');
