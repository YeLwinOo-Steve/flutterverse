import 'package:fv_core/fv_core.dart';

import '../wrapped/share_logos.dart';
import '../wrapped/share_targets.dart';

/// Where a Hall of Fame profile can be posted with one click.
const hofShareTargets = [ShareTarget.x, ShareTarget.linkedin, ShareTarget.reddit, ShareTarget.threads];

/// What a card needs to be shared: its profile page, that page's preview
/// image, and the line posted with the link.
typedef HofShare = ({String path, String image, String caption});

/// A developer's profile: `/hall-of-fame/dev/<handle>`. The handle is
/// lowercased, since GitHub logins ignore case and URLs don't.
HofShare developerShare(HallOfFameDeveloper d, int year) {
  final slug = d.handle.toLowerCase();
  return (
    path: '/hall-of-fame/dev/$slug',
    image: '/og/hof/dev/$slug.png',
    caption: d.memorial
        ? 'Remembering ${d.name} in the Flutterverse Hall of Fame $year.'
        : '${d.name} is in the Flutterverse Hall of Fame $year: ${d.category}.',
  );
}

/// A project's profile: `/hall-of-fame/project/<id>`.
HofShare projectShare(HallOfFameProject e, String name, int year) => (
  path: '/hall-of-fame/project/${e.id}',
  image: '/og/hof/project/${e.id}.png',
  caption: '$name is in the Flutterverse Hall of Fame $year: ${e.category}.',
);

/// [target]'s mark without the tile it is drawn in, and the box it fills.
///
/// LinkedIn's and Reddit's marks are a filled square and circle with the
/// glyph cut out, so on a button of their own color they read as a white
/// tile, smaller than the bare X and Threads glyphs beside them. Dropping
/// the tile and cropping to the glyph makes all four the same size.
({String path, String viewBox}) shareGlyph(ShareTarget target) {
  final path = logoOf(target).path;
  return switch (target) {
    // The tile is the last subpath.
    ShareTarget.linkedin => (path: path.substring(0, path.indexOf(_linkedinTile)), viewBox: '2.1 2.1 19.5 19.5'),
    // The tile is the first; the glyph's relative start is made absolute.
    ShareTarget.reddit => (
      path: 'M16.388 3.199${path.substring(path.indexOf(_redditGlyph) + _redditGlyph.length)}',
      viewBox: '2.2 1.8 19.6 19.6',
    ),
    _ => (path: path, viewBox: '0 0 24 24'),
  };
}

const _linkedinTile = 'M22.225 0';
const _redditGlyph = 'Zm4.388 3.199';
