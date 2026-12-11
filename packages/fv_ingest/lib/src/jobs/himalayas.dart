import 'package:fv_core/fv_core.dart';
import 'package:http/http.dart' as http;

import 'ats/job_board.dart' show getJson;
import 'company_search.dart';
import 'posting.dart';

/// Himalayas' public Remote Jobs API, searched for Flutter roles. Every role
/// is remote. https://himalayas.app/api
///
/// Its terms allow showing the jobs on a job board you run, on three
/// conditions this source and the Jobs page keep: every Apply link is the
/// `applicationLink` unchanged (so these rows open the role on Himalayas,
/// not on the company's site), Himalayas is credited next to the row, and a
/// job goes once it expires. The jobs must not be passed on to other job
/// boards or published as `JobPosting` structured data.
class Himalayas implements CompanySearch {
  Himalayas(this._client, {required this.now, this.maxPages = 30});

  final http.Client _client;
  final DateTime now;

  /// Search pages hold 20 jobs. A stop for a search that never runs dry.
  final int maxPages;

  @override
  JobSource get source => JobSource.himalayas;

  @override
  String companyId(String name) => searchCompanyId('hm', name);

  @override
  Future<List<Posting>> fetch() async {
    // Results can shift between pages, so the same job may come twice.
    final byId = <String, Posting>{};
    for (var page = 1; page <= maxPages; page++) {
      final body = await getJson(
        _client,
        Uri.https('himalayas.app', '/jobs/api/search', {'q': 'flutter', 'sort': 'recent', 'page': '$page'}),
      );
      if (body is! Json || body['jobs'] is! List) throw const JobFeedException('himalayas: no `jobs` list');
      final jobs = (body['jobs']! as List<Object?>).whereType<Json>().toList();
      // A short page isn't the end; only an empty one is.
      if (jobs.isEmpty) break;
      for (final j in jobs) {
        if (himalayasPosting(j, now: now) case final p?) byId[p.id] = p;
      }
    }
    return byId.values.toList();
  }
}

/// One job from the API as a [Posting], or null when it lacks a field the
/// row needs or has expired.
Posting? himalayasPosting(Json j, {required DateTime now}) {
  final title = nonBlank(j['title']);
  final url = nonBlank(j['applicationLink']);
  final company = nonBlank(j['companyName']);
  final guid = nonBlank(j['guid']);
  if (title == null || url == null || company == null || guid == null) return null;
  if (j['expiryDate'] case final num expiry when expiry * 1000 < now.millisecondsSinceEpoch) return null;
  final countries = [
    for (final c in (j['locationRestrictions'] as List<Object?>?) ?? const []) ?nonBlank(c is String ? c : null),
  ];
  return Posting(
    // `https://himalayas.app/companies/<company>/jobs/<slug>` → `<company>/<slug>`.
    id: switch (Uri.tryParse(guid)?.pathSegments) {
      [..., final company, 'jobs', final slug] => '$company/$slug',
      _ => guid,
    },
    title: title,
    url: url,
    company: company,
    text: switch (j['description']) {
      final String html => htmlToText(html),
      _ => null,
    },
    location: switch (countries) {
      [] => 'Worldwide',
      [final one] => one,
      [final a, final b] => '$a, $b',
      [final first, ...final rest] => '$first +${rest.length} more',
    },
    remote: true,
    salary: _pay(j),
  );
}

const _periods = {
  'hourly': PayPeriod.hour,
  'weekly': PayPeriod.week,
  'monthly': PayPeriod.month,
  'annual': PayPeriod.year,
};

Salary? _pay(Json j) {
  int? whole(Object? n) => n is num && n > 0 ? n.round() : null;
  final min = whole(j['minSalary']);
  final max = whole(j['maxSalary']);
  if (min == null && max == null) return null;
  return Salary(
    min: min,
    max: max,
    currency: nonBlank(j['currency'] is String ? j['currency'] : null)?.toUpperCase(),
    per: _periods[j['salaryPeriod']],
  );
}
