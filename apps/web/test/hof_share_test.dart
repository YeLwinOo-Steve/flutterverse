import 'package:fv_core/fv_core.dart';
import 'package:fv_web/pages/hof/hof_share.dart';
import 'package:fv_web/pages/wrapped/share_targets.dart';
import 'package:test/test.dart';

void main() {
  const felix = HallOfFameDeveloper(
    handle: 'felangel',
    name: 'Felix Angelov',
    category: 'Most Influential',
    tagline: 't',
  );

  test('a developer profile lowercases the handle', () {
    const d = HallOfFameDeveloper(
      handle: 'Milad-Akarie',
      name: 'Milad Akarie',
      category: 'Code Generation',
      tagline: 't',
    );
    final share = developerShare(d, 2026);
    expect(share.path, '/hall-of-fame/dev/milad-akarie');
    expect(share.image, '/og/hof/dev/milad-akarie.png');
    expect(share.caption, 'Milad Akarie is in the Flutterverse Hall of Fame 2026: Code Generation.');
  });

  test('a memorial is worded as one', () {
    const d = HallOfFameDeveloper(
      handle: 'dnfield',
      name: 'Dan Field',
      category: 'In Memoriam',
      tagline: 't',
      memorial: true,
    );
    expect(developerShare(d, 2026).caption, 'Remembering Dan Field in the Flutterverse Hall of Fame 2026.');
  });

  test('a project profile keeps its id', () {
    const e = HallOfFameProject(id: 'flutter_bloc', category: 'Most Influential', reason: 'r');
    final share = projectShare(e, 'flutter_bloc', 2026);
    expect(share.path, '/hall-of-fame/project/flutter_bloc');
    expect(share.image, '/og/hof/project/flutter_bloc.png');
    expect(share.caption, 'flutter_bloc is in the Flutterverse Hall of Fame 2026: Most Influential.');
  });

  test('WhatsApp is not offered', () {
    expect(hofShareTargets, isNot(contains(ShareTarget.whatsapp)));
    expect(hofShareTargets, containsAll([ShareTarget.x, ShareTarget.linkedin, ShareTarget.reddit]));
  });

  test('compose links carry the profile link', () {
    final share = developerShare(felix, 2026);
    const link = 'https://flutterverse.org/hall-of-fame/dev/felangel/';
    for (final t in hofShareTargets) {
      expect(t.compose(text: share.caption, link: link).toString(), contains(Uri.encodeQueryComponent(link)));
    }
  });

  test('glyphs drop the tile LinkedIn and Reddit are drawn in', () {
    final linkedin = shareGlyph(ShareTarget.linkedin).path;
    expect(linkedin, startsWith('M20.447 20.452'));
    expect(linkedin, isNot(contains('M22.225 0')));
    expect(linkedin, endsWith('z'));

    final reddit = shareGlyph(ShareTarget.reddit).path;
    expect(reddit, startsWith('M16.388 3.199c1.104 0'));
    expect(reddit, isNot(contains('M12 0C5.373')));

    expect(shareGlyph(ShareTarget.x).viewBox, '0 0 24 24');
  });
}
