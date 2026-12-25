import 'package:bodytmi_core/bodytmi_core.dart';
import 'assistant_draft_service.dart';
import 'assistant_service.dart';
import 'day_timer_service.dart';
import 'deload_service.dart';
import 'catalog_removal_service.dart';
import 'csv_import_service.dart';
import 'diary_service.dart';
import 'diet_service.dart';
import 'food_archive_service.dart';
import 'planning_service.dart';
import 'practice_service.dart';
import 'sleep_service.dart';
import 'plan_service.dart';
import 'review_service.dart';
import 'training_max_service.dart';
import 'water_service.dart';
import 'workout_archive_service.dart';

/// Record kinds of the energy and diet domain and how each is decoded.
/// A decoder checks the snapshot and returns the identity it carries, which
/// must equal the row's (id, number).
typedef _Decoder = (String, int) Function(Map<String, Object?> snapshot);

final Map<String, _Decoder> _decoders = {
  dayTypeKind: (s) {
    final r = DayTypeRevision.fromJson(s);
    return (r.dayType.id, r.number);
  },
  dietCycleKind: (s) {
    final r = DietCycleRevision.fromJson(s);
    return (r.cycle.id, r.number);
  },
  dietRunKind: (s) => (DietRun.fromJson(s).id, 1),
  bodyPlanKind: (s) => (BodyPlan.fromJson(s).id, 1),
  stepGoalKind: (s) => ('daily', StepGoalRevision.fromJson(s).number),
  planProposalKind: (s) => (PlanProposal.fromJson(s).id, 1),
  diaryDayKind: (s) {
    final m = DiaryDayMark.fromJson(s);
    return ('d${m.date.replaceAll('-', '')}', 1);
  },
  diarySettingsKind: (s) => ('diary', DiarySettingsRevision.fromJson(s).number),
  goalKind: (s) => (Goal.fromJson(s).id, 1),
  routineKind: (s) => (Routine.fromJson(s).id, 1),
  routineCheckKind: (s) {
    checkKeys(s, {'routineId', 'date', 'at', 'status'});
    final date = checkDate(s['date'], 'date');
    parseInstant(s['at'], 'at');
    if (!const {'checked', 'unchecked', 'skipped'}.contains(s['status']))
      invalid('A routine check is checked, unchecked or skipped.');
    return (routineCheckId(identifier(s, 'routineId'), date), 1);
  },
  trialKind: (s) => (Trial.fromJson(s).id, 1),
  savedReviewKind: (s) => (SavedReview.fromJson(s).id, 1),
  practiceKind: (s) {
    final r = PracticeRevision.fromJson(s);
    return (r.practice.id, r.number);
  },
  practiceSessionKind: (s) => (PracticeSession.fromJson(s).id, 1),
  practiceArchiveKind: decodePracticeArchive,
  dayTimerKind: (s) {
    final r = DayTimerRevision.fromJson(s);
    return (r.timer.id, r.number);
  },
  dayTimerRunKind: (s) => (DayTimerRun.fromJson(s).id, 1),
  dayTimerArchiveKind: decodeCatalogArchive,
  sleepDayKind: (s) {
    final m = SleepDayMark.fromJson(s);
    return (sleepMarkId(m.date), 1);
  },
  sleepAudioKind: (s) => ('audio', SleepAudioRevision.fromJson(s).number),
  sleepAudioPlayKind: (s) => (SleepAudioPlay.fromJson(s).id, 1),
  sleepScheduleKind: (s) =>
      ('schedule', SleepScheduleRevision.fromJson(s).number),
  csvMappingKind: decodeCsvMapping,
  waterCupsKind: decodeWaterCups,
  waterSettingsKind: decodeWaterSettings,
  waterExtraKind: decodeWaterExtra,
  assistantSettingsKind: decodeAssistantSettings,
  assistantConversationKind: decodeAssistantConversation,
  assistantDraftKind: decodeAssistantDraft,
  deloadKind: decodeDeload,
  workoutArchiveKind: decodeWorkoutArchive,
  foodArchiveKind: decodeFoodArchive,
  for (final kind in removableCatalogKinds)
    catalogArchiveKind(kind): decodeCatalogArchive,
  programArchiveKind: decodeProgramArchive,
  trainingMaxKind: decodeTrainingMaxEntry,
  'maintenance-method': (s) {
    final r = MaintenanceMethodRevision.fromJson(s);
    return ('maintenance', r.number);
  },
};

/// Known kinds, for error messages and tests.
Iterable<String> get dietRecordKinds => _decoders.keys;

/// Every row decodes under its kind with a consistent identity; numbered
/// kinds count from one without gaps per id.
void validateDietRecords(List<DietRecord> records) {
  final numbers = <String, List<int>>{};
  final seen = <String>{};
  for (final r in records) {
    if (!seen.add(r.key)) invalid('Duplicate diet record ${r.kind}/${r.id}.');
    final decode =
        _decoders[r.kind] ?? invalid('Unknown diet record kind ${r.kind}.');
    final (id, number) = decode(r.snapshot);
    if (id != r.id || number != r.number)
      invalid('Diet record ${r.kind}/${r.id} identity is inconsistent.');
    numbers.putIfAbsent('${r.kind}/${r.id}', () => []).add(r.number);
  }
  for (final e in numbers.entries) {
    validateNumbered(e.value, e.key);
  }
  List<Map<String, Object?>> of(String kind) => [
    for (final r in records)
      if (r.kind == kind) r.snapshot,
  ];
  validateDietReferences(
    [for (final s in of(dayTypeKind)) DayTypeRevision.fromJson(s)],
    [for (final s in of(dietCycleKind)) DietCycleRevision.fromJson(s)],
    [for (final s in of(dietRunKind)) DietRun.fromJson(s)],
  );
  validateBodyPlans(
    [for (final s in of(bodyPlanKind)) BodyPlan.fromJson(s)],
    [for (final s in of(dietRunKind)) DietRun.fromJson(s)],
  );
  validatePlanningRecords(records);
  validateDayTimers(
    [for (final s in of(dayTimerKind)) DayTimerRevision.fromJson(s)],
    [for (final s in of(dayTimerRunKind)) DayTimerRun.fromJson(s)],
  );
  validatePlanProposals(
    [for (final s in of(planProposalKind)) PlanProposal.fromJson(s)],
    [for (final s in of(bodyPlanKind)) BodyPlan.fromJson(s)],
    [for (final s in of(dietRunKind)) DietRun.fromJson(s)],
  );
}
