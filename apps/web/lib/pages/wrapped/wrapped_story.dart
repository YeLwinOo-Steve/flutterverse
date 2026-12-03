import 'package:fv_core/fv_core.dart';
import 'package:jaspr/jaspr.dart';

import 'story_stage.dart';

/// `/wrapped/<id>`'s island: one project's story, pre-rendered with its
/// report so the page has its numbers before any script runs.
@client
class WrappedStory extends StatelessComponent {
  const WrappedStory({required this.report, super.key});

  final WrappedReport report;

  @override
  Component build(BuildContext context) => StoryStage(report: report, paged: true, specCode: _specCode());

  /// The card look a shared link carries in `?c=`.
  static String? _specCode() => kIsWeb ? Uri.base.queryParameters['c'] : null;
}
