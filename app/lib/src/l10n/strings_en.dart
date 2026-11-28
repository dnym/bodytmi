// Members follow the order of S; @override on each would double the file.
// ignore_for_file: annotate_overrides

import 'strings.dart';

final class StringsEn extends S {
  const StringsEn();

  // Shared words.
  String get cancel => 'Cancel';
  String get save => 'Save';
  String get replace => 'Replace';
  String get delete => 'Delete';
  String get close => 'Close';
  String get show => 'Show';
  String get hide => 'Hide';

  // Dates.
  List<String> get weekdays => const [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];
  List<String> get months => const [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  List<String> get monthsShort => const [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  // Shell.
  String get tabToday => 'Today';
  String get tabTrain => 'Train';
  String get tabFood => 'Food';
  String get tabBody => 'Body';
  String get tabMore => 'More';
  String get quickAdd => 'Quick add';
  String get addFood => 'Add food';

  // Today.
  String get byArea => 'By area';
  String get byTime => 'By time';
  String get bodyMassTrend => 'Body mass trend';
  String kgPerWeek(String signedValue) => '$signedValue kg / wk';
  String get noWeighInsYet => 'No weigh-ins yet.';
  String weighed(String mass) => 'Weighed $mass';
  String get notWeighedToday => 'Not weighed today';
  String get foodBudget => 'Food budget';
  String get planDay => 'Plan day';
  String get nextWorkout => 'Next workout';
  String get noActiveProgram => 'No active program.';
  String inProgress(String program) => '$program · in progress';
  String resumeWorkout(String label) => 'Resume $label';
  String startWorkout(String label) => 'Start $label';
  String get routines => 'Routines';
  String get noRoutines => 'No routines.';
  String get lastNight => 'Last night';
  String get noSleepLastNight => 'No sleep logged for last night.';
  String sleepQuality(Object quality) => 'quality $quality/5';
  String slept(String duration) => 'Slept $duration';
  String woke(String time) => 'woke $time';
  String get bodyMassLower => 'body mass';
  String meal(String id) => switch (id) {
    'breakfast' => 'Breakfast',
    'lunch' => 'Lunch',
    'dinner' => 'Dinner',
    'snack' => 'Snack',
    _ => id.isEmpty ? id : '${id[0].toUpperCase()}${id.substring(1)}',
  };
  String get quickEntry => 'Quick entry';
  String steps(String count) => '$count steps';
  String get practice => 'Practice';
  String practiceStatus(String status) => switch (status) {
    'active' => 'in progress',
    'confirmed' => 'done',
    'abandoned' => 'abandoned',
    _ => status,
  };
  String get routineLower => 'routine';
  String get nothingToday => 'Nothing logged or planned yet today.';
  String get anyTimeToday => 'Any time today';
  String get now => 'now';
  String get kcalEaten => 'kcal eaten';
  String get kcalOver => 'kcal over';
  String get kcalLeft => 'kcal left';
  String ofTotal(String total) => 'of $total';
  String get protein => 'protein';
  String get carbs => 'carbs';
  String get fat => 'fat';
  String get nothingLoggedToday => 'Nothing logged today.';
  String get partialDay => 'Partial day: totals count what is logged so far.';
  String get routineDone => 'done';
  String get routineAnyTime => 'any time';
  String routineDue(String clock) => 'due $clock';

  // More.
  String get areas => 'Areas';
  String get areaSleep => 'Sleep';
  String get areaSleepHint => 'diary, schedule, daylight';
  String get areaJournal => 'Journal';
  String get areaJournalHint => 'mood, energy, symptoms';
  String get areaPractices => 'Practices';
  String get areaPracticesHint => 'breathing and timed practices';
  String get areaGoals => 'Goals & trials';
  String get areaGoalsHint => 'goals, routines, reviews';
  String get areaDietPlan => 'Diet plan';
  String get areaDietPlanHint => 'maintenance, programmes';
  String get setupAndData => 'Setup & data';
  String get aboutYou => 'About you';
  String get aboutYouHint => 'sex, birth date, height, location';
  String get gymsAndEquipment => 'Gyms & equipment';
  String get gymsAndEquipmentHint => 'gyms, equipment, plate calculator';
  String get healthConnectSteps => 'Steps from Health Connect';
  String get healthConnectStepsHint => 'daily step totals, read only';
  String get importCsv => 'Import CSV';
  String get importCsvHint => 'weight, body fat and more from a spreadsheet';
  String get profile => 'Profile';
  String get replaceWithDemo => 'Replace with demo data';
  String get replaceWithDemoTitle => 'Replace with demo data?';
  String get replaceWithDemoBody =>
      'This deletes everything in this profile and fills it with invented '
      'demonstration data.';
  String get language => 'Language';
  String get languagePhone => 'Phone setting';

  // Lock.
  String get lock => 'Lock';
  String get noLock => 'No lock';
  String get noLockHint => 'Data stays on this phone, unencrypted.';
  String get deviceUnlock => 'Device unlock';
  String get deviceUnlockHint =>
      "Fingerprint or screen lock. Key kept in the phone's keystore.";
  String get passphrase => 'Passphrase';
  String get passphraseHint =>
      'Asked when the app opens. Cannot be recovered if forgotten.';
  String get changePassphrase => 'Change passphrase';
  String get lockAgainAfter => 'Lock again after leaving';
  String get immediately => 'Immediately';
  String get lockEncryptionNote =>
      'Locked profiles, their WAL and native backups are encrypted '
      '(ChaCha20-Poly1305). Without the key nothing can be recovered.';
  String get useDeviceUnlockTitle => 'Use device unlock?';
  String get useDeviceUnlockBody =>
      "A random key is kept in this phone's keystore and released by your "
      'fingerprint or screen lock. If the screen lock is removed or the '
      'phone is reset, the profile cannot be opened: keep a backup or an '
      'encrypted export.';
  String get useDeviceUnlock => 'Use device unlock';
  String get removeLockTitle => 'Remove the lock?';
  String get removeLockBody =>
      'The profile will be stored on this phone without encryption.';
  String get removeLock => 'Remove lock';
  String get lockRemoved => 'The profile is no longer locked';
  String get lockedWithDevice => 'Locked with device unlock';
  String get lockedWithPassphrase => 'Locked with a passphrase';
  String get passphraseTooShort => 'Use at least 8 characters.';
  String get passphrasesDiffer => 'The passphrases differ.';
  String get setPassphrase => 'Set a passphrase';
  String get repeatPassphrase => 'Repeat passphrase';
  String get passphraseWarning =>
      'It is asked for whenever the app opens. Forgetting it loses the '
      'data: nobody can recover it.';
  String get lockAction => 'Lock';
  String get appLocked => 'BodyTMI is locked';
  String get unlock => 'Unlock';
  String get enterPassphraseInstead =>
      'If this profile was locked with a passphrase, enter it:';
  String get unlockWithPassphrase => 'Unlock with passphrase';
  String get noDeviceKey =>
      'No device key is stored on this phone; use the passphrase.';

  // Shared training words (session.dart, history.dart, ...).
  String get or => 'or';
  String metric(String id) => switch (id) {
    'mass' => 'Weight',
    'reps' => 'Reps',
    'duration' => 'Duration',
    'distance' => 'Distance',
    _ => prettyId(id),
  };
  String reps(String count) => '$count reps';
  String sets(int count) => plural(count, '$count set', '$count sets');
  String setsOf(int done, int total) => '$done of $total sets';
  String role(String role) => switch (role) {
    'warmup' => 'warm-up',
    'backoff' => 'back-off',
    'drop' => 'drop set',
    _ => role,
  };
  String setStatus(String status) => switch (status) {
    'planned' => 'planned',
    'completed' => 'done',
    'skipped' => 'skipped',
    'interrupted' => 'interrupted',
    'unknown' => 'unknown',
    _ => status,
  };
  String get imported => 'imported';
  String get importedWorkout => 'Imported workout';
  String importedFrom(String namespace) => 'imported from $namespace';
  String importedSeries(String namespace) => 'Imported · $namespace';
  String setNumber(Object ordinal) => 'Set $ordinal';

  // Train tab (train.dart).
  String get startProgram => 'Start a program';
  String get startAnotherProgram => 'Start another program';
  String get resumeThisWorkout => 'Resume workout';
  String get startThisWorkout => 'Start workout';
  String get history => 'History';
  String get noFinishedWorkouts => 'No finished workouts yet.';
  String importedSets(int sets, String namespace) =>
      '${this.sets(sets)} · imported from $namespace';

  // Session (session.dart).
  String get finished => 'Finished';
  String get inProgressPlain => 'In progress';
  String inProgressElapsed(String elapsed) => 'In progress · $elapsed elapsed';
  String get timesUp => "Time's up";
  String get timesUpBody =>
      'The measured time is recorded. Log the rest of the set as planned, '
      'or enter what you did?';
  String get enterResult => 'Enter result';
  String get asPlanned => 'As planned';
  String reviewOf(String title) => '$title · review';
  String get noEquipmentRecorded => 'no equipment recorded';
  String setRolePrefix(String role) => switch (role) {
    'warmup' => 'W',
    'backoff' => 'B',
    'drop' => 'D',
    _ => '',
  };
  String setOf(String title, String label) => '$title · set $label';
  String platesNote(String plates) => 'Plates: $plates';
  String onInstance(String name) => 'On $name';
  String missingNote(String plates) => 'Missing $plates';
  String nearestAvailable(String settings) => 'Nearest available: $settings';
  String get rest => 'Rest';
  String get continueWhenReady => 'continue when ready';
  String get continueAction => 'Continue';
  String get restReady => 'Rest ready';
  String restLeft(String time) => 'Rest $time';
  String get pausedLower => 'paused';
  String get resumeRest => 'Resume rest';
  String get skipRest => 'Skip rest';
  String get reviewTheSet => 'review the set';
  String get review => 'Review';
  String get getReady => 'Get ready';
  String get effort => 'Effort';
  String get timing => 'timing';
  String get pause => 'Pause';
  String get resume => 'Resume';
  String get allSetsLogged => 'All sets logged';
  String setsToGo(int count) => '${sets(count)} to go';
  String get startTimer => 'Start timer';
  String get finishWorkoutTitle => 'Finish workout?';
  String get everySetLogged => 'Every set is logged.';
  String unloggedSkipped(int count) => plural(
    count,
    '1 planned set is not logged and will be recorded as skipped.',
    '$count planned sets are not logged and will be recorded as skipped.',
  );
  String get keepGoing => 'Keep going';
  String get finish => 'Finish';
  String get doneAsPlanned => 'Done as planned';
  String get enterWhatYouDid => 'Enter what you did.';
  String get correctResult =>
      'Correct the logged result. Nothing else changes.';
  String get noNumericMetrics => 'This set has no numeric metrics.';
  String enterMetricOrSkip(String metric) =>
      'Enter ${metric.toLowerCase()}, or skip the set.';
  String notANumber(String label) => '$label is not a number.';
  String get recordPlates => 'Record plates';
  String get plates => 'Plates';
  String get missingPlates => 'Missing plates';
  String get otherEquipment => 'Other equipment';
  String get skipSet => 'Skip set';
  String get logSet => 'Log set';

  // Progression review (progression_review.dart).
  String get progression => 'Progression';
  String outcome(String id) => switch (id) {
    'increaseObjective' => 'Add reps',
    'increaseLever' => 'Add weight',
    'advance' => 'Advance',
    'hold' => 'Hold',
    'deload' => 'Deload',
    'stage' => 'Next stage',
    'failed' => 'Missed',
    'review' => 'Needs review',
    'unknown' => 'Not enough data',
    'blocked' => 'At the limit',
    'choice' => 'Choose the next level',
    'retest' => 'Retest',
    _ => id,
  };
  String decisionStatus(String status) => switch (status) {
    'accepted' => 'accepted',
    'declined' => 'declined',
    _ => status,
  };
  String get targetsStay => 'Targets stay as they were.';
  String nextTargets(String sets) => 'Next: $sets';
  String get editedAfterProposal =>
      'This workout was edited after the proposal; propose again.';
  String get proposeAgain => 'Propose again';
  String get decline => 'Decline';
  String get accept => 'Accept';

  // Gym at start (gym_start.dart).
  String get whereTraining => 'Where are you training?';
  String get noGym => 'No gym';
  String get noGymNote =>
      'Without a gym no equipment is recorded; history and progression '
      'treat the session as before.';
  String get useGymByDefault => 'Use this gym by default for this program';
  String get chooseEquipmentNote =>
      'Choose the equipment marked above, or train without it.';
  String get preferredSuffix => ' (preferred)';
  String get noneAtGym => 'None at this gym.';
  String get trainWithout => 'Train without it';
  String get withoutEquipment => 'Without equipment';
  String get undo => 'Undo';
  String get pillChoose => 'choose';
  String get pillMissing => 'missing';

  // Plates and equipment per set (set_equipment.dart).
  String get barOnly => 'bar only';
  String get eachSide => ' each side';
  String loadPlates(String plates) => 'Load $plates';
  String notLoadableExactly(String totals) => 'Not loadable exactly: $totals';
  String notEnoughPlates(String totals) => 'Not enough plates; at most $totals';
  String get belowBar => 'Below the bar or handle mass';
  String platesOn(String name) => 'Plates on $name';
  String get platesEachSide => 'Plates on each side.';
  String get platesLoaded => 'Plates loaded.';
  String fewer(String mass) => 'Fewer $mass';
  String more(String mass) => 'More $mass';
  String total(String mass) => 'Total $mass';
  String loggedDiffers(String mass) =>
      'The logged weight is $mass; the stack is recorded as loaded.';
  String get clear => 'Clear';
  String missingPlatesOn(String name) => 'Missing plates · $name';
  String get missingPlatesNote =>
      'How many of each declared plate are not there today, in total. '
      'Loading hints and nearest weights use the rest.';
  String ofCount(Object count) => ' (of $count)';
  String fewerMissing(String mass) => 'Fewer missing $mass';
  String moreMissing(String mass) => 'More missing $mass';
  String get alsoRemainingSets => 'Also the remaining sets of this exercise';
  String get otherEquipmentNote =>
      'Record that this set is done on other equipment of the same kind. '
      'Targets keep their unit; the nearest settings on it count as '
      'following them.';
  String get noOtherEquipment =>
      'No other equipment of this kind is published.';
  String get notAtGym => 'Not at a gym';
  String get backToSessionEquipment => 'Back to the session equipment';

  // Starting programs (program_start.dart).
  String get yourPrograms => 'Your programs';
  String get noProgramsYet =>
      'No programs yet. Fill in a blueprint below, or publish one with '
      'the CLI.';
  String revision(Object number) => 'Revision $number';
  String get start => 'Start';
  String get blueprints => 'Blueprints';
  String get starterCatalogNote =>
      'The starter catalog adds well-established exercises and gym '
      'equipment, and blueprints such as GZCLP, with their sources. '
      'Nothing in your profile is changed or removed.';
  String get addStarterCatalog => 'Add the starter catalog';
  String programStarted(String name) => '$name started';
  String get startOverWhenEnds => 'Start over when it ends';
  String get usualGym => 'Usual gym';
  String get none => 'None';
  String enterField(String label) => 'Enter $label.';
  String wholeNumber(String label) => '$label is a whole number.';
  String chooseField(String label) => 'Choose $label.';
  String get required => 'Required';
  String setInCli(String label) => '$label: set this in the CLI.';
  String source(String source) => 'Source: $source';
  String get yourChoices => 'Your choices';
  String get choicesNote =>
      'Starting weights and steps are yours to choose; defaults come from '
      'the blueprint.';
  String get createProgram => 'Create the program';
  String get createProgramNote =>
      'Creates its workouts and progression rules in your profile, then '
      'asks how to start it.';

  // Progress and records (history.dart).
  String get progress => 'Progress';
  String get progressEmpty => 'Finished workouts show up here per exercise.';
  String get records => 'Records';
  String get noRecords => 'No records yet.';
  String get recordsNote =>
      'Best within this exercise as done, compared only with sets at the '
      'same reps.';
  String bestAt(String held) => 'Best at $held';
  String get best => 'Best';
  String get oneWorkoutSoFar => 'One workout so far; a chart needs two.';
}
