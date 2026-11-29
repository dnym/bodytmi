import 'package:material_ui/material_ui.dart';

import 'diet_plan.dart';
import 'gyms.dart';
import 'l10n/strings.dart';
import 'profile_facts.dart';
import 'program_start.dart';
import 'quick_entry.dart';
import 'widgets.dart';

/// One step of a setup sequence. [open] goes to the screen where the step
/// is done; it is left out on the screen the step belongs to.
final class HelpStep {
  const HelpStep({
    required this.id,
    required this.title,
    required this.body,
    this.optional = false,
    this.open,
  });
  final String id;
  final String title;
  final String body;
  final bool optional;
  final Future<void> Function(BuildContext context)? open;
}

/// The order in which an area is set up, shown by [HelpButton].
final class HelpGuide {
  const HelpGuide({
    required this.title,
    required this.intro,
    required this.steps,
  });
  final String title;
  final String intro;
  final List<HelpStep> steps;
}

/// Which guide a [HelpButton] shows.
enum HelpTopic { training, dietPlan, csvImport, goals }

HelpGuide helpGuide(S s, HelpTopic topic) => switch (topic) {
  HelpTopic.training => HelpGuide(
    title: s.helpTrainingTitle,
    intro: s.helpTrainingIntro,
    steps: [
      HelpStep(
        id: 'gyms',
        title: s.helpGymsTitle,
        body: s.helpGymsBody,
        optional: true,
        open: openGyms,
      ),
      HelpStep(
        id: 'program',
        title: s.helpProgramTitle,
        body: s.helpProgramBody,
        open: openProgramStart,
      ),
      HelpStep(
        id: 'run',
        title: s.helpRunTitle,
        body: s.helpRunBody,
        open: openProgramStart,
      ),
      HelpStep(
        id: 'workout',
        title: s.helpWorkoutTitle,
        body: s.helpWorkoutBody,
      ),
      HelpStep(
        id: 'progression',
        title: s.helpProgressionTitle,
        body: s.helpProgressionBody,
      ),
    ],
  ),
  HelpTopic.dietPlan => HelpGuide(
    title: s.helpDietTitle,
    intro: s.helpDietIntro,
    steps: [
      HelpStep(
        id: 'about',
        title: s.helpAboutTitle,
        body: s.helpAboutBody,
        open: openProfileFacts,
      ),
      HelpStep(
        id: 'weigh-in',
        title: s.helpWeighInTitle,
        body: s.helpWeighInBody,
        open: showWeighIn,
      ),
      HelpStep(
        id: 'maintenance',
        title: s.helpMaintenanceTitle,
        body: s.helpMaintenanceBody,
        open: openDietPlan,
      ),
      HelpStep(
        id: 'plan',
        title: s.helpStartPlanTitle,
        body: s.helpStartPlanBody,
        open: openDietPlan,
      ),
      HelpStep(
        id: 'review',
        title: s.helpDietReviewTitle,
        body: s.helpDietReviewBody,
      ),
    ],
  ),
  HelpTopic.csvImport => HelpGuide(
    title: s.helpCsvTitle,
    intro: s.helpCsvIntro,
    steps: [
      HelpStep(id: 'file', title: s.helpCsvFileTitle, body: s.helpCsvFileBody),
      HelpStep(
        id: 'format',
        title: s.helpCsvFormatTitle,
        body: s.helpCsvFormatBody,
      ),
      HelpStep(
        id: 'columns',
        title: s.helpCsvColumnsTitle,
        body: s.helpCsvColumnsBody,
      ),
      HelpStep(
        id: 'import',
        title: s.helpCsvImportTitle,
        body: s.helpCsvImportBody,
      ),
      HelpStep(
        id: 'save',
        title: s.helpCsvSaveTitle,
        body: s.helpCsvSaveBody,
        optional: true,
      ),
    ],
  ),
  HelpTopic.goals => HelpGuide(
    title: s.helpGoalsTitle,
    intro: s.helpGoalsIntro,
    steps: [
      HelpStep(id: 'goals', title: s.goals, body: s.helpGoalsBody),
      HelpStep(id: 'routines', title: s.routines, body: s.helpRoutinesBody),
      HelpStep(id: 'trials', title: s.trials, body: s.helpTrialsBody),
      HelpStep(id: 'reviews', title: s.reviews, body: s.helpReviewsBody),
    ],
  ),
};

/// A "?" for an app bar that opens the guide for [topic]. [here] names the
/// step done on the current screen; it is marked and has no link.
final class HelpButton extends StatelessWidget {
  const HelpButton(this.topic, {super.key, this.here});
  final HelpTopic topic;
  final String? here;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: S.of(context).help,
    icon: const Icon(Icons.help_outline),
    onPressed: () => showHelp(context, topic, here: here),
  );
}

/// A text link for empty states, opening the same guide as [HelpButton].
final class HelpLink extends StatelessWidget {
  const HelpLink(this.topic, {super.key, this.here});
  final HelpTopic topic;
  final String? here;

  @override
  Widget build(BuildContext context) => TextButton.icon(
    onPressed: () => showHelp(context, topic, here: here),
    icon: const Icon(Icons.help_outline),
    label: Text(S.of(context).howToSetUp),
  );
}

Future<void> showHelp(BuildContext context, HelpTopic topic, {String? here}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => HelpSheet(
        guide: helpGuide(S.of(context), topic),
        here: here,
        // Links open from the screen behind the sheet, not from the sheet.
        caller: context,
      ),
    );

final class HelpSheet extends StatelessWidget {
  const HelpSheet({
    super.key,
    required this.guide,
    required this.caller,
    this.here,
  });
  final HelpGuide guide;
  final BuildContext caller;
  final String? here;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final scheme = Theme.of(context).colorScheme;
    // Steps done on this same screen get no link either.
    final hereOpen = guide.steps.where((x) => x.id == here).firstOrNull?.open;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.8,
      maxChildSize: 0.95,
      builder: (context, controller) => ListView(
        controller: controller,
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        children: [
          Text(
            guide.title,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          Muted(guide.intro),
          const SizedBox(height: 12),
          for (final (i, step) in guide.steps.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 13,
                    backgroundColor: step.id == here
                        ? scheme.primary
                        : scheme.secondaryContainer,
                    foregroundColor: step.id == here
                        ? scheme.onPrimary
                        : scheme.onSecondaryContainer,
                    child: Text(
                      '${i + 1}',
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              step.title,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (step.optional) Pill(s.optional),
                            if (step.id == here) Pill(s.youAreHere),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(step.body),
                        if (step.open != null &&
                            step.id != here &&
                            step.open != hereOpen)
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton(
                              style: TextButton.styleFrom(
                                padding: EdgeInsets.zero,
                              ),
                              onPressed: () {
                                Navigator.pop(context);
                                if (caller.mounted) step.open!(caller);
                              },
                              child: Text(s.goThere),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
