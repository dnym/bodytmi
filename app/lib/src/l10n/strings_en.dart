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
  String get addFood => 'Log food';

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
      'No programs yet. Make your own with New program, or fill in a '
      'blueprint below.';
  String revision(Object number) => 'Revision $number';
  String get start => 'Start';
  String get blueprints => 'Blueprints';
  String get starterCatalogNote =>
      'The starter catalog adds basic gym equipment and blueprints such as '
      'GZCLP, with their sources; exercises come from the exercise library. '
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

  // Food tab (food.dart).
  String items(int count) => plural(count, '$count item', '$count items');
  String copyMeal(String meal) => 'Copy $meal';
  String pasteIntoMeal(String meal) => 'Paste into $meal';
  String get pasteInto => 'Paste into';
  String get paste => 'Paste';
  String pasted(int count, String meal) => 'Pasted ${items(count)} into $meal.';
  String get previousDay => 'Previous day';
  String get nextDay => 'Next day';
  String get myFoods => 'My foods & recipes';
  String get totals => 'Totals';
  String diaryStatus(String status) => switch (status) {
    'complete' => 'complete',
    'partial' => 'partial',
    'empty' => 'empty',
    _ => status,
  };
  String copied(String what) => 'Copied: $what';
  String get pasteHint => 'Paste it into a meal of this day.';
  String get forgetCopied => 'Forget the copied meal';
  String get nothingLogged => 'Nothing logged.';
  String copyOrPaste(String meal) => 'Copy or paste $meal';

  // Quick entry and food logging (quick_entry.dart, diary_edit.dart).
  String get weighIn => 'Weigh in';
  String get quickKcal => 'Quick kcal';
  String get day => 'Day';
  String get weight => 'Weight';
  String get time => 'Time';
  String get enterWeight => 'Enter your weight.';
  String get weighInSaved => 'Weigh-in saved';
  String get healthMassNote =>
      'Body mass for health; training mass is kept separately.';
  String get add => 'Add';
  String get enterEnergy => 'Enter the energy.';
  String get addedToDiary => 'Logged in the diary';
  String get energy => 'Energy';
  String get macroHint => 'Leave a macro empty if you do not know it.';
  String nutrient(String id) => switch (id) {
    'energy' => 'Energy',
    'fat' => 'Fat',
    'saturated-fat' => 'of which saturated',
    'carbohydrate' => 'Carbohydrate',
    'sugars' => 'of which sugars',
    'fibre' => 'Fibre',
    'protein' => 'Protein',
    'salt' => 'Salt',
    'water' => 'Water',
    _ => prettyId(id),
  };
  String get carbsShort => 'Carbs';
  String addFoodOn(String day) => 'Log food · $day';
  String get readLabel => 'Read a nutrition label';
  String get lookUpBarcode => 'Look up a barcode';
  String get searchFoods => 'Search your foods and the food database';
  String get typeTwoLetters => 'Type at least two letters to search.';
  String get noMatches => 'No matches. Try fewer or shorter words.';
  String get yourFood => 'Your food';
  String get yourRecipeLower => 'your recipe';
  String get yourFoodLower => 'your food';
  bool get showEnglishFoodNames => true;
  String get datasetCredit =>
      'Food database: Livsmedelsverket (Swedish Food Agency), CC BY 4.0.';
  String batchPortion(Object count) => 'Portion (1/$count)';
  String get wholeRecipe => 'Whole recipe';
  String get enterAmount => 'Enter an amount.';
  String foodAdded(String name) => '$name logged';
  String get amount => 'Amount';
  String get portions => 'Portions';
  String get entryUpdated => 'Entry updated';
  String get deleteEntryTitle => 'Delete this entry?';
  String removedFromDiary(String name) => '$name is removed from the diary.';
  String get entryDeleted => 'Entry deleted';
  String get entryChangedElsewhere =>
      'This entry changed elsewhere; close and open it again.';
  String get deleteEntry => 'Delete entry';

  // My foods and recipes (my_foods.dart).
  String get importSharedRecipe => 'Import a shared recipe';
  String get recipes => 'Recipes';
  String get foods => 'Foods';
  String get noRecipesYet =>
      'No recipes yet. A recipe combines your foods, optionally as a batch '
      'split into portions.';
  String get noFoodsYet =>
      'No foods yet. Add one from a label, or log a dataset food to keep a '
      'copy here.';
  String revisionLower(Object number) => 'revision $number';
  String foodSource(String kind) => switch (kind) {
    'label' => 'from a label',
    'dataset' => 'from the food database',
    'lookup' => 'looked up',
    _ => kind,
  };
  String get food => 'Food';
  String get foodHint => 'nutrients from a label, per 100 g or ml';
  String get foodFromPhoto => 'Food from a label photo';
  String get foodFromPhotoHint => 'read on the phone; you check each value';
  String get recipe => 'Recipe';
  String get recipeHint => 'made from your foods';
  String get fileTooLarge => 'The file is too large.';
  String get notASharedRecipe => 'This is not a shared recipe.';
  String get openRecipesHere =>
      'BodyTMI opens shared recipes and programs here; restore backups in More.';
  String get importSharedRecipeTitle => 'Import shared recipe';
  String importNew(String names) => 'New: $names';
  String importUnchanged(String names) => 'Already in your foods: $names';
  String importChanged(String names) =>
      'Updated from an earlier import: $names';
  String importConflict(String names) =>
      'Cannot import: $names clash with your foods.';
  String get import => 'Import';
  String get importedIntoMyFoods => 'Imported into My foods & recipes.';
  String get nameFood => 'Give the food a name.';
  String get enterAtLeastEnergy => 'Enter at least the energy.';
  String get portionNeedsAmount => 'Each portion needs a name and an amount.';
  String get reviewFood => 'Review food';
  String get newFood => 'New food';
  String get name => 'Name';
  String get per100g => 'per 100 g';
  String get per100ml => 'per 100 ml';
  String get valuesPer100g => 'Values per 100 g';
  String get valuesPer100ml => 'Values per 100 ml';
  String fromOpenFoodFacts(String url, String notes) =>
      'From Open Food Facts$url. Check it against the package before '
      'saving. $notes';
  String get asPrinted =>
      'As printed on the label. Leave a value blank if the label does not '
      'give it; it is then unknown, not zero.';
  String get removePortion => 'Remove portion';
  String get addPortion => 'Add portion';
  String get newRevisionNote =>
      'Saving makes a new revision; logged entries keep the one they '
      'used.';
  String savedName(String name) => '$name saved';
  String get nameRecipe => 'Give the recipe a name.';
  String get addOneIngredient => 'Add at least one ingredient.';
  String howMuchGoesIn(String name) => 'Enter how much $name goes in.';
  String get batchNeeds =>
      'The batch needs its cooked weight, and portions as a whole '
      'number.';
  String get portionNeedsWeight => 'Each portion needs a name and a weight.';
  String get savedRecipeFile =>
      'Saved. The receiver imports it in My foods & recipes.';
  String get newRecipe => 'New recipe';
  String get shareRecipe => 'Share recipe';
  String get saveRecipeFile => 'Save recipe as a file';
  String get ingredients => 'Ingredients';
  String get count => 'Count';
  String get removeIngredient => 'Remove ingredient';
  String get addIngredient => 'Add ingredient';
  String get batchOptional => 'Batch (optional)';
  String get batchNote =>
      'Weigh the cooked dish to log it by weight, or split it into equal '
      'portions.';
  String get cookedWeight => 'Cooked weight';
  String get namedPortionsOptional => 'Named portions (optional)';
  String get namedPortionsNote =>
      'For example 1 slice = 39 g. Log the recipe, or use it in another '
      'recipe, as a number of these. "Whole recipe" is always available.';
  String get nutrition => 'Nutrition';
  String wholeNutrition(String text) => 'Whole: $text';
  String portionNutrition(String text) => 'Portion: $text';
  String get nutritionNote =>
      'From the saved revision; partial values leave out ingredients that '
      'do not declare them.';
  String get partialSuffix => ' (partial)';
  String get unknown => 'unknown';
  String get typeTwoLettersDatabase =>
      'Type at least two letters to search the food database.';
  String get openFoodFactsUnreachable =>
      'Open Food Facts could not be reached.';
  String get barcodeDigits => 'A barcode is 6 to 14 digits.';
  String get barcode => 'Barcode';
  String get scanWithCamera => 'Scan with the camera';
  String get barcodePrivacy =>
      'Sends only this number to Open Food Facts (openfoodfacts.org). '
      'Nothing is saved until you review the result. Scanning reads the '
      'code on the phone (Google ML Kit, on-device); typing it needs no '
      'camera.';
  String get lookUp => 'Look up';
  String get scanBarcode => 'Scan a barcode';
  String get cameraDenied =>
      'Camera access was not allowed. Type the barcode instead, or allow '
      'the camera in settings.';
  String get cameraFailed =>
      'The camera could not start. Type the barcode instead.';
  String get pointCamera => 'Point the camera at the barcode.';

  // Label photos (label_photo.dart).
  String get takePhoto => 'Take a photo';
  String get takePhotoHint => 'of the nutrition table, straight on';
  String get choosePicture => 'Choose a picture';
  String get choosePictureHint => 'a photo or screenshot you already have';
  String get noTableFound =>
      'No nutrition table found. Try a sharper photo, straight on, with '
      'only the table in view.';
  String labelCheck(String id) => switch (id) {
    'energy-units' => 'kJ and kcal agree',
    'energy-macros' => 'Energy matches fat, carbohydrate and protein',
    'saturated-fat-within-fat' => 'Saturated fat within fat',
    'sugars-within-carbohydrate' => 'Sugars within carbohydrate',
    'total-mass' => 'Amounts add up to at most 100 g',
    _ => id,
  };
  String get readFromPhoto => 'Read from a photo';
  String get labelMismatch =>
      'Some numbers do not fit together: a digit was probably misread. '
      'Compare every value with the label.';
  String get labelConsistent =>
      'Compare every value with the label before saving; the numbers fit '
      'together.';
  String get labelNoBasis =>
      'The photo did not show "per 100 g" or "per 100 ml"; choose which '
      'below.';
  String labelMissing(String nutrients) =>
      'Not found: $nutrients. Fill in what the label gives; leave the rest '
      'blank.';

  // Food additions.
  String get portion => 'Portion';

  // Nutrient names inside a sentence.
  String nutrientInText(String id) => switch (id) {
    'saturated-fat' => 'saturated fat',
    'sugars' => 'sugars',
    _ => nutrient(id).toLowerCase(),
  };

  // Body (body.dart, body_detail.dart).
  String bodyFatSource(String id) => switch (id) {
    'navy' => 'Navy',
    'navy-tape' => 'Navy (tape measure)',
    'mean' => 'mean',
    'bia' => 'BIA scale',
    'caliper' => 'Caliper reading',
    'dexa' => 'DEXA scan',
    'source' => 'source',
    _ => id,
  };
  String get mass => 'Mass';
  String get trendHealth => 'trend · health';
  String get weighInForTrend => 'Weigh in on a few days to see a trend.';
  String weighInDays(int count) =>
      plural(count, '1 weigh-in day', '$count weigh-in days');
  String get composition => 'Composition';
  String get bodyFat => 'Body fat';
  String get fatFreeMass => 'Fat-free mass';
  String get waistToHeight => 'Waist-to-height';
  String get stepsLast7 => 'Steps · last 7 days';
  String get noStepsYet => 'No step counts yet.';
  String get unavailable => 'unavailable';
  String stepsTotal(String total) => 'Total $total · today may still grow';
  String get heartRate => 'Heart rate';
  String get dailyLowest4Weeks => 'daily lowest · 4 weeks';
  String heartSummary(String day, String low, String mean, String high) =>
      '$day: lowest $low · mean $mean · highest $high';
  String get bodyFatFrom => 'Body fat from';
  String get weeks4 => '4 wk';
  String get weeks12 => '12 wk';
  String get year1 => '1 yr';
  String get stepsTitle => 'Steps';
  String get perDay => 'Per day';
  String get dailyAveragePerWeek => 'Daily average per week';
  String get noStepsInPeriod => 'No step counts in this period.';
  String get stepsADay => 'steps a day';
  String stepsAverageNote(int known, int days) =>
      'Average of the $known of $days days with a count; days without one '
      'are left out, not counted as zero.';
  String mostOn(String count, String day) => 'Most: $count on $day';
  String get recentDays => 'Recent days';
  String get dailyLowest => 'Daily lowest';
  String get noHeartRateInPeriod => 'No heart rate in this period.';
  String get bpmOnAverage => 'bpm on average';
  String heartAverageNote(int days, String lowest) =>
      "Mean of each day's lowest over $days days; lowest $lowest.";
  String get heartChartNote =>
      'strong line: daily lowest, faint line: daily mean';
  String get lowest => 'lowest';
  String get meanLower => 'mean';
  String get highest => 'highest';
  String get noDaysYet => 'No days yet.';

  // Sleep (sleep.dart).
  String get logSleep => 'Log sleep';
  String get last14Nights => 'Last 14 nights';
  String planTimes(String sleep, String wake) => 'plan $sleep–$wake';
  String get averages4Weeks => 'Averages · 4 weeks';
  String nightsOf(Object logged, Object total) => '$logged of $total nights';
  String get noNights4Weeks => 'No nights logged in the last four weeks.';
  String get asleepToAwake => 'asleep to awake, logged nights only';
  String get fellAsleep => 'Fell asleep';
  String get wokeUp => 'Woke up';
  String get midpoint => 'Midpoint';
  String get quality => 'Quality';
  String get regularity => 'Regularity';
  String get markDaysBelow => 'Mark consecutive days complete below.';
  String get nights => 'Nights';
  String get noSleep2Weeks => 'No sleep logged in the last two weeks.';
  String get napPrefix => 'Nap · ';
  String get daylightToday => 'Daylight today';
  String get setLocation => 'Set location';
  String get change => 'Change';
  String get setLocationHint =>
      'Set your location to see sunrise, sunset and twilight.';
  String get sunriseSunset => 'Sunrise → sunset';
  String get civilTwilight => 'Civil twilight';
  String get sunAbove => 'Sun above the horizon';
  String get enterLocation => 'Enter latitude, longitude and time zone.';
  String get location => 'Location';
  String get locationNote =>
      'Used only on this phone for daylight and sleep regularity. Decimal '
      'degrees; time zone as an IANA name such as Europe/Stockholm.';
  String get schedule => 'Schedule';
  String get set => 'Set';
  String get noSchedule => 'No planned sleep and wake times yet.';
  String get sleepToWake => 'Sleep → wake';
  String get plannedSleepTime => 'Planned sleep time';
  String get plannedWakeTime => 'Planned wake time';
  String scheduleFromToday(String sleep, String wake) =>
      'Schedule $sleep–$wake from today';
  String get deleteSleepTitle => 'Delete this sleep?';
  String get sleepDeleted => 'Sleep deleted';
  String get nap => 'Nap';
  String get night => 'Night';
  String get sleepUpdated => 'Sleep updated';
  String get sleepSaved => 'Sleep saved';
  String get completeDays => 'Complete days';
  String get completeDaysNote =>
      'Mark a day when every sleep and nap touching it is logged; time '
      'outside them then counts as awake. Unmarked days stay unknown.';
  String markDaysBothNights(int count) => plural(
    count,
    'Mark the day with both nights logged',
    'Mark the $count days with both nights logged',
  );

  // Journal (journal.dart).
  String journalMeasure(String id) => switch (id) {
    'mood' => 'Mood',
    'energy-level' => 'Energy',
    'symptom' => 'Symptom',
    'pain' => 'Pain',
    'illness' => 'Illness',
    _ => id,
  };
  (String, String) journalAnchors(String id) => switch (id) {
    'mood' => ('very bad', 'very good'),
    'energy-level' => ('exhausted', 'full of energy'),
    'symptom' => ('none', 'worst imaginable'),
    'pain' => ('no pain', 'worst imaginable'),
    _ => ('low', 'high'),
  };
  String painChoice(String id) => switch (id) {
    'left' => 'left',
    'right' => 'right',
    'both' => 'both',
    'none' => 'none',
    'minor' => 'minor',
    'limits-activity' => 'limits activity',
    'prevents-activity' => 'prevents activity',
    _ => id.replaceAll('-', ' '),
  };
  String get last14Days => 'Last 14 days';
  String get dailyMean010 => 'daily mean, 0–10';
  String get logTwoDays => 'Log on two days to see a line.';
  String get entries => 'Entries';
  String get nothingInJournal => 'Nothing in the journal in two weeks.';
  String illnessUntil(String name, String day) => 'Illness · $name until $day';
  String get savedToJournal => 'Saved to the journal';
  String get rightNow => 'Right now';
  String get notSet => 'not set';
  String get chooseRating => 'Choose a rating.';
  String get nameSite => 'Name the site, e.g. lower back.';
  String get nameIt => 'Give it a name, e.g. headache.';
  String get endAfterStart => 'The end is after the start.';
  String get where => 'Where';
  String get what => 'What';
  String get painHint => 'lower back, left knee…';
  String get illnessHint => 'cold, flu…';
  String get symptomHint => 'headache, nausea…';
  String get howBad => 'How bad';
  String get rating => 'Rating';
  String get side => 'Side';
  String get howMuchLimits => 'How much it limits you';
  String get started => 'Started';
  String get ended => 'Ended';
  String get stillIll => 'Still ill? Use today and extend it later.';

  // Practices (practice.dart).
  String practicePhase(String id) => switch (id) {
    'inhale' => 'Inhale',
    'hold-in' => 'Hold',
    'exhale' => 'Exhale',
    'hold-out' => 'Hold',
    _ => prettyId(id),
  };
  String practiceKind(String id) => switch (id) {
    'breathing' => 'breathing',
    'meditation' => 'meditation',
    'deep-rest' => 'deep rest',
    'practice' => 'practice',
    _ => id.replaceAll('-', ' '),
  };
  String boxBreathingName(Object seconds) =>
      'Box breathing ($seconds s per side)';
  String get inProgressTitle => 'In progress';
  String get boxBreathing => 'Box breathing';
  String get boxBreathingNote =>
      'Equal inhale, hold, exhale and hold, five minutes a day (Balban et '
      'al., Cell Reports Medicine 2023).';
  String get addBoxBreathing => 'Add box breathing';
  String get recentSessions => 'Recent sessions';
  String get noPracticeSessions => 'No practice sessions in two weeks.';
  String get openEnded => 'open-ended';
  String get logWithoutTimer => 'Log without timer';
  String get changeTiming => 'Change timing';
  String get beforeYouStart => 'Before you start';
  String get minutesEndingNow => 'Minutes, ending now';
  String get log => 'Log';
  String get low => 'low';
  String get high => 'high';
  String get abandonTitle => 'Abandon this practice?';
  String get nothingRecorded => 'Nothing is recorded for it.';
  String get abandon => 'Abandon';
  String get interrupted => 'Interrupted';
  String get interruptedNote =>
      'The app stopped while this practice was running. Recover it to keep '
      'the time recorded so far.';
  String get recover => 'Recover';
  String get done => 'Done';
  String soFar(String time) => '$time so far';
  String left(String time) => '$time left';
  String get notesOptional => 'Notes (optional)';
  String saveTime(String time) => 'Save $time';
  String get endNow => 'End now';
  String secondsPerSide(int seconds) =>
      '$seconds s per side · one breath ${seconds * 4} s';
  String get boxSetupNote =>
      'The study used 5 minutes a day; 4 s per side is common. Inhale, '
      'hold, exhale and hold are always equal.';

  // Goals, routines, trials and reviews (goals.dart).
  String metricPreset(String id) => switch (id) {
    'steps' => 'Steps per day',
    'body-mass' => 'Body mass (trend)',
    'sleep-period' => 'Sleep, asleep to awake',
    'sleep-quality' => 'Sleep quality',
    'energy-eaten' => 'Energy eaten',
    'protein-eaten' => 'Protein eaten',
    'practice-minutes' => 'Practice minutes',
    'training-sessions' => 'Training sessions',
    'mood' => 'Mood',
    'energy-level' => 'Energy level',
    _ => id,
  };
  String metricUnit(String unit) => unit;
  String aggregate(String id) => switch (id) {
    'daysMet' => 'Days the target is met',
    'mean' => 'Average over the period',
    'latest' => 'Latest value',
    'sum' => 'Total over the period',
    'min' => 'Lowest day',
    'max' => 'Highest day',
    _ => id,
  };
  String goalStatus(String id) => switch (id) {
    'met' => 'met',
    'not-met' => 'not met',
    'unknown' => 'unknown',
    'active' => 'active',
    'achieved' => 'achieved',
    'abandoned' => 'abandoned',
    'in-progress' => 'in progress',
    _ => id.replaceAll('-', ' '),
  };
  String trialDecision(String id) => switch (id) {
    'keep' => 'keep',
    'adjust' => 'adjust',
    'stop' => 'stop',
    'unclear' => 'unclear',
    _ => id,
  };
  String get addGoal => 'Add goal';
  String get addRoutine => 'Add routine';
  String get addTrial => 'Add trial';
  String get addReview => 'Add review';
  String get goals => 'Goals';
  String get trials => 'Trials';
  String get reviews => 'Reviews';
  String get noReviewsYet =>
      'No reviews yet. A review is a named set of daily measures you look '
      'at together, e.g. every Sunday.';
  String get fromDietPlan => 'From your diet plan';
  String get planTarget => 'Plan target';
  String get noGoalsYet =>
      'No goals yet. A goal follows one daily measure over a period; days '
      'without data are unknown, not failures.';
  String fromDate(String day) => 'from $day';
  String daysMetOf(Object met, Object known, Object days) =>
      '$met of $known known days met ($days days)';
  String noDataKnown(Object known) => 'No data yet ($known known days)';
  String nowOver(String value, Object known) =>
      'Now $value over $known known days';
  String get noRoutinesYet => 'No routines yet.';
  String get routinesNote =>
      'Routines are done when their evidence is logged (a walk, a practice, '
      'a weigh-in) or, for checks, when you tick them. A day not logged is '
      'not a missed day; there are no streaks.';
  String routinePractice(String id) => 'practice $id';
  String routineActivity(String category) => 'activity: $category';
  String routineLog(String measure) => 'log $measure';
  String get tickWhenDone => 'tick when done';
  String get noTrialsYet =>
      'No trials yet. A trial compares a baseline period with a period of '
      'doing something differently.';
  String get trial => 'Trial';
  String concluded(String decision) => 'Concluded · $decision';
  String trialPeriods(String action, String baseline, String trial) =>
      '$action · baseline $baseline, trial $trial';
  String noDataDays(Object known, Object days) => 'no data ($known/$days days)';
  String meanDays(String mean, Object known, Object days) =>
      '$mean ($known/$days days)';
  String baselineToTrial(String baseline, String trial) =>
      'baseline $baseline → trial $trial';
  String difference(String value) => ' · difference $value';
  String get concludeEllipsis => 'Conclude…';
  String get chooseDecision => 'Choose what you decided.';
  String get concludeTrial => 'Conclude the trial';
  String get conclude => 'Conclude';
  String get goalNeedsNameTarget => 'Give the goal a name and a target value.';
  String get goalAdded => 'Goal added';
  String get goalUpdated => 'Goal updated';
  String get goal => 'Goal';
  String get newGoal => 'New goal';
  String get goalNameHint => 'e.g. 8 000 steps';
  String get measure => 'Measure';
  String get judgedBy => 'Judged by';
  String get atLeast => 'at least';
  String get atMost => 'at most';
  String get target => 'Target';
  String get from => 'From';
  String get nameRoutine => 'Give the routine a name.';
  String get namePracticeId => 'Name the practice id, e.g. box-breathing.';
  String get nameActivityCategory =>
      'Name the activity category, e.g. outdoor-light.';
  String get minutesWholeNumber => 'Minutes after waking is a whole number.';
  String get routineAdded => 'Routine added';
  String get newRoutine => 'New routine';
  String get routineNameHint => 'e.g. Morning daylight walk';
  String get tick => 'Tick';
  String get activity => 'Activity';
  String get practiceId => 'Practice id';
  String get activityCategory => 'Activity category';
  String get dueAt => 'Due at';
  String get writeQuestion => 'Write the question and what you will change.';
  String get chooseMeasureToCompare =>
      'Choose at least one measure to compare.';
  String get baselineBeforeTrial =>
      'The baseline comes before the trial period.';
  String get trialAdded => 'Trial added';
  String get newTrial => 'New trial';
  String get question => 'Question';
  String get questionHint => 'Does an earlier last coffee help my sleep?';
  String get whatYouChange => 'What you change during the trial';
  String get whatYouChangeHint => 'Last coffee before 13:00';
  String get baselineFrom => 'Baseline from';
  String get trialFrom => 'Trial from';
  String get trialUntil => 'Trial until';
  String get compare => 'Compare';
  String get trialNote =>
      'A trial describes what happened in each period. Seasons, routines and '
      'expectations also differ, so it is not proof of an effect.';
  String get editReview => 'Edit review';
  String daysCount(int count) => '$count days';
  String noDataOnDays(Object days) => 'No data on any of $days days';
  String meanValue(String value) => 'Mean $value';
  String daysKnown(Object known, Object days) => '$known of $days days known';
  String get nameReview => 'Give the review a name.';
  String get chooseMeasure => 'Choose at least one measure.';
  String get reviewAdded => 'Review added';
  String get reviewUpdated => 'Review updated';
  String get newReview => 'New review';
  String get reviewNoun => 'Review';
  String get reviewNameHint => 'e.g. Weekly check-in';
  String get measures => 'Measures';
  String alsoKept(String names) => 'Also kept: $names';
  String get notificationsDenied =>
      "Notifications are not allowed for BodyTMI; allow them in the "
      "phone's settings to get reminders.";
  String remindersScheduled(int count) => plural(
    count,
    '1 reminder in the next 7 days.',
    '$count reminders in the next 7 days.',
  );
  String get remindRoutines => 'Remind me when routines are due';
  String get remindNote =>
      'On this phone only. A routine already done is not reminded.';

  // Diet plan (diet_plan.dart).
  String programmeField(String key, String english) => english;
  String programmeChoice(String value) => switch (value) {
    'inactive' => 'inactive',
    'aerobic' => 'aerobic',
    'weights' => 'weights',
    'none' => 'none',
    'sedentary' => 'sedentary',
    'light' => 'light',
    'moderate' => 'moderate',
    'very' => 'very active',
    'extreme' => 'extreme',
    _ => value,
  };
  (String, String) bwpWork(String id, (String, String) english) => english;
  (String, String) bwpLeisure(String id, (String, String) english) => english;
  String get noGoalsLower => 'no goals';
  String get yourOwnCycle => 'Your own cycle';
  String get startAPlan => 'Start a plan';
  String get maintenanceEnergy => 'Maintenance energy';
  String get chooseMethod => 'Choose method';
  String get kcalADay => 'kcal a day';
  String get chooseMethodHint =>
      'Choose how to estimate the energy you burn in a day; programmes and '
      'reviews use it.';
  String get notAvailable => 'Not available.';
  String get plan => 'Plan';
  String category(Object number) => 'category $number';
  String since(String day) => 'since $day';
  String planTargetLine(String measure, String relation, String value) =>
      'Target: $measure $relation $value';
  String get massLower => 'mass';
  String get bodyFatLower => 'body fat';
  String get setTarget => 'Set target';
  String get endPlanTitle => 'End the plan?';
  String get endPlan => 'End plan';
  String get dietRun => 'Diet run';
  String ownCycle(String id) => 'Own cycle: $id';
  String endBeforeProgramme(String since) =>
      '$since. End it before starting a programme plan.';
  String get endRunTitle => 'End the diet run?';
  String get endRun => 'End run';
  String get endsAfterToday =>
      'It ends after today. Today and earlier days keep their targets.';
  String get end => 'End';
  String trendFinding(
    String from,
    String to,
    String period,
    String lost,
    String planned,
  ) =>
      'Trend $from → $to kg ($period): lost $lost kg, the plan expected '
      '$planned kg.';
  String targetFinding(String status) => 'Target $status.';
  String proposedChanges(int count) => count == 0
      ? 'No new changes proposed.'
      : plural(
          count,
          '1 new change proposed below.',
          '$count new changes proposed below.',
        );
  String proposed(String kind) => 'Proposed: $kind';
  String get acceptFromToday => 'Accept from today';
  String get next7Days => 'Next 7 days';
  String get noDayType => 'No day type';
  String activityTimes(Object pal) => ' × activity $pal';
  String adjusted(Object value) => ', adjusted $value';
  String enteredKcal(Object value) => 'Entered: $value kcal';
  String get enterMaintenance => 'Enter your maintenance energy.';
  String get enterActivityFactor => 'Enter an activity factor from 1 to 3.';
  String get methodSaved => 'Maintenance method saved';
  String get enter => 'Enter';
  String get activityFactor13 => 'Activity factor (1–3)';
  String get estimateFromWork => 'Estimate from work and leisure';
  String get mifflinNote =>
      'Resting energy from mass, height, age and sex, times the activity '
      'factor (about 1.4 desk work, 1.6 active).';
  String get katchNote =>
      'Resting energy from fat-free mass (needs a body-fat source), times '
      'the activity factor.';
  String get appliesFromToday =>
      'Applies from today; earlier days keep the method they had.';
  String get enterValue => 'Enter a value.';
  String get planTargetReviewNote =>
      'A review proposes ending the plan once the trend reaches it; nothing '
      'ends on its own.';
  String fieldWholeNumber(String label) => '$label is a whole number.';
  String get planStarted => 'Plan started';
  String dietRunOpen(String id) =>
      'Diet run $id is still open; only one runs at a time. End it on the '
      'Diet plan screen first.';
  String dietCategoryNow(Object category) =>
      'Your diet category now: $category (by body fat).';
  String get startDate => 'Start date';
  String get preview => 'Preview';
  String get notReady => 'Not ready';
  String get inputsMissing => 'Some inputs are missing.';
  String get dayTypes => 'Day types';
  String get estimate => 'Estimate';
  String simulationLine(Object days, String mass, String fat, String lean) =>
      'Over $days days: $mass kg (fat $fat, lean $lean).';
  String get noSimulation => 'No simulation.';
  String fatPerWeek(String label, String lb) => '$label $lb lb fat a week.';
  String get also => 'Also';
  String get usePlanSteps => 'Use the plan step goals';
  String pauseRun(String id) => 'Pause training run $id';
  String get training => 'Training';
  String get startPlan => 'Start plan';
  String get activityFactor => 'Activity factor';
  String get bwpNote =>
      'As in the NIDDK Body Weight Planner: typical values run from 1.4 '
      '(sedentary) to 2.5 (very active).';
  String get atWorkOrSchool => 'At work or school';
  String get inLeisure => 'In leisure time';
  String get use => 'Use';

  // Gyms and equipment (gyms.dart).
  String get oneSide => 'one side';
  String rangeSettings(String from, String to, String step) =>
      '$from–$to in steps of $step';
  String tickSettings(int count, String unit) => '$count settings ($unit)';
  String get noLoadSettings => 'no load settings';
  String get noGymsYet =>
      'No gyms or equipment yet. Add the places you train and the bars, '
      'dumbbells and machines there; the plate calculator and sessions '
      'then use what is actually available.';
  String get editGym => 'Edit gym';
  String get noEquipmentHere => 'No equipment here yet.';
  String get preferred => 'preferred';
  String get setupNote => 'Setup note';
  String get gym => 'Gym';
  String get equipment => 'Equipment';
  String get equipmentHint => 'a bar, a pair of dumbbells, a machine…';
  String get nameGym => 'Give the gym a name.';
  String get gymAdded => 'Gym added';
  String get gymUpdated => 'Gym updated';
  String get newGym => 'New gym';
  String get gymNameHint => 'e.g. Home, City gym';
  String get nameKind => 'Name the kind of equipment.';
  String get enterTare => 'Enter the bar or handle mass (0 if none).';
  String get plateNeedsMassCount => 'Each plate needs a mass and a count.';
  String get addOnePlate => 'Add at least one plate.';
  String get enterSelector =>
      'Enter the lightest setting, step and number of settings.';
  String get equipmentAdded => 'Equipment added';
  String get equipmentUpdated => 'Equipment updated';
  String get newEquipment => 'New equipment';
  String get kind => 'Kind';
  String get newKind => 'New kind…';
  String get kindOfEquipment => 'Kind of equipment';
  String get kindHint => 'e.g. Olympic barbell, Adjustable dumbbell';
  String get interchangeable => 'Interchangeable';
  String get interchangeableNote =>
      'Any one of these counts as the same for history and progression, '
      'e.g. standard plates or kettlebells.';
  String get nameOptional => 'Name (optional)';
  String get nameOptionalHint => 'e.g. Garage bar';
  String get settings => 'Settings';
  String get neither => 'Neither';
  String get bar => 'Bar';
  String get handle => 'Handle';
  String get loadedTwoSides => 'Loaded on two sides';
  String get matchingPairs => 'Plates go on in matching pairs.';
  String get platesTotalCount => 'Plates (total count, both sides together)';
  String get plate => 'Plate';
  String get removePlate => 'Remove plate';
  String get addPlate => 'Add plate';
  String keepsTicks(int count) =>
      'This has $count individually marked settings; they are kept as '
      'they are.';
  String get lightestSetting => 'Lightest setting';
  String get numberOfSettings => 'Number of settings';
  String get numberOfSettingsHelp =>
      'How many pin positions or weights there are';
  String get step => 'Step';
  String get selectorNote =>
      'Evenly spaced settings. Example: a stack of 16 plates of 6 kg is '
      'lightest setting 6 kg, step 6 kg, 16 settings (6–96 kg). A dumbbell '
      'set from 2 to 40 kg in steps of 2 kg is 2 kg, 2 kg, 20 settings.';
  String get enterTargetLoad => 'Enter a target load.';
  String get edit => 'Edit';
  String get preferredHere => 'preferred here';
  String get preferThisHere => 'Prefer this one here';
  String get plateCalculator => 'Plate calculator';
  String get totalLoad => 'Total load';
  String tareNoun(String kind) => switch (kind) {
    'bar' => 'bar',
    'handle' => 'handle',
    _ => 'bar and fixed parts',
  };
  String includingTare(String mass, String noun) => 'Including the $mass $noun';
  String get noTareCounted => 'No bar or handle mass is counted';
  String loadArithmetic(
    String total,
    String? tare,
    String noun,
    String plates,
    String? perSide,
  ) =>
      '$total = ${tare == null ? '' : '$tare $noun + '}$plates plates'
      '${perSide == null ? '' : ' ($perSide per side)'}';
  String get calculate => 'Calculate';
  String exactly(String mass) => 'Exactly $mass:';
  String notPossibleNearest(String mass) => '$mass is not possible; nearest:';
  String notEnoughFor(String mass) =>
      'Not enough plates for $mass; nearest lower:';
  String belowTare(String mass, String tare) =>
      '$mass is below the $tare bar or handle:';
  String get lowerSuffix => ' (lower)';
  String get higherSuffix => ' (higher)';
  String loadLine(String plates) => 'Load: $plates';
  String eachSideLine(String plates) => 'Each side: $plates';
  String sideLine(Object side, String plates) => 'Side $side: $plates';
  String get noPlates => 'no plates';
  String get chooseExercise => 'Choose the exercise.';
  String get writeNote => 'Write the note, or remove it.';
  String get setupNoteRemoved => 'Setup note removed';
  String get setupNoteSaved => 'Setup note saved';
  String setupNoteAt(String gym) => 'Setup note at $gym';
  String get noExercisesYet =>
      'No exercises yet: publish a workout or catalog entry.';
  String get exercise => 'Exercise';
  String get note => 'Note';
  String get noteHint => 'e.g. Rack pins at 9, bench on the third mark';
  String get noteShownNote =>
      'Shown with that exercise when a workout starts at this gym.';
  String get removeNote => 'Remove note';

  // Gyms additions.
  String atGym(String name) => 'At $name';

  // Gyms additions 2.
  String get interchangeableSuffix => ' (interchangeable)';

  // CSV import (csv_import.dart).
  String column(int number) => 'Column $number';
  String get oneDateColumn => 'Choose exactly one date column.';
  String get atMostOneTime => 'Choose at most one time column.';
  String get oneColumnToImport => 'Choose at least one column to import.';
  String get enterTimeZone =>
      'Enter the time zone of the times (e.g. Europe/Stockholm).';
  String get nameImport => 'Give the import a name.';
  String missingColumns(String columns) =>
      'This file has no column $columns from the saved mapping.';
  String deleteNamed(String name) => 'Delete $name?';
  String get mappingDeleteNote =>
      'Only the saved mapping is deleted. Values already imported with it stay.';
  String deletedMapping(String name) => 'Deleted mapping $name.';
  String get file => 'File';
  String get csvFileNote =>
      'A spreadsheet download (CSV) with one row per day: a date column and '
      'columns of values such as weight or body fat. Importing a newer '
      'download again only adds and updates.';
  String get savedMapping => 'Saved mapping';
  String get deleteSavedMapping => 'Delete saved mapping';
  String get chooseCsvFileButton => 'Choose CSV file';
  String rows(int count) => plural(count, '1 row', '$count rows');
  String get format => 'Format';
  String get separator => 'Separator';
  String get tab => 'tab';
  String get decimalMark => 'Decimal mark';
  String get headerRow => 'First row is a header';
  String get dateFormat => 'Date format';
  String get importName => 'Name of this import';
  String get columns => 'Columns';
  String get timeForEveryRow => 'Time of day for every row (HH:MM)';
  String get bodyMassNeedsTime => 'Body mass is recorded at a time of day.';
  String get timeZone => 'Time zone';
  String csvCounts(Object ok, Object blank, int errors) =>
      '$ok rows to import · $blank empty · $errors with errors';
  String planCounts(Object fresh, Object same, int changed, int conflicts) =>
      '$fresh new · $same unchanged · $changed changed · $conflicts conflicts';
  String rowError(Object row, Object reason) => 'Row $row: $reason';
  String moreRows(int count) => '… and $count more rows';
  String get skipErrorRows => 'Skip rows with errors';
  String updateChanged(int count) => 'Update $count values changed in the file';
  String get saveMapping => 'Save mapping';
  String get updateMapping => 'Update mapping';
  String get importAs => 'Import as';
  String get ignore => 'Ignore';
  String get date => 'Date';
  String get timeOfDay => 'Time of day';
  String get unit => 'Unit';

  // CSV additions.
  String csvImported(Object fresh, Object changed, Object same) =>
      'Imported $fresh new and $changed updated values; $same were already there.';
  String savedMappingNamed(String name) => 'Saved mapping $name.';

  // About you (profile_facts.dart) and the globe (globe.dart).
  String get birthDate => 'Birth date';
  String get heightStepNumbers => 'Height and step length are numbers in cm.';
  String get locationNeedsAll =>
      'A location needs latitude, longitude and time zone.';
  String get saved => 'Saved.';
  String get aboutYouNote =>
      'Used only on this phone, as inputs to formulas such as resting '
      'energy, the Navy body-fat estimate and daylight. Leave out what you '
      'prefer not to give; what needs it then says so.';
  String get sex => 'Sex';
  String get female => 'Female';
  String get male => 'Male';
  String get notGiven => 'Not given';
  String get chooseBirthDate => 'Choose birth date';
  String ageYears(Object age) => ' · $age years';
  String get body => 'Body';
  String get height => 'Height';
  String heightRecorded(String day) =>
      'Recorded $day; a change is recorded today and keeps the earlier '
      'one.';
  String get stepLengthOptional => 'Step length (optional)';
  String get locationHint =>
      'For sunrise, sunset and daylight. Decimal degrees; north and east are positive.';
  String get latitude => 'Latitude';
  String get longitude => 'Longitude';
  String get pickOnGlobe => 'Pick on globe';
  String get timeZoneHint => 'e.g. Europe/Stockholm';
  String get pickLocation => 'Pick location';
  String get tapWhereYouLive => 'Tap where you live';
  String get globeHelp =>
      'Drag to turn, pinch to zoom in. Outlines: Natural Earth.';
  String get north => 'N';
  String get south => 'S';
  String get east => 'E';
  String get west => 'W';

  // Backup (backup.dart), Health Connect, reminders and the lock prompt.
  String get backupAndExport => 'Backup and export';
  String get backupNote =>
      'A full export of everything in this profile, saved where you choose. '
      'Encrypt it with its own passphrase, or save plain JSON that any app '
      'can read.';
  String get exportEllipsis => 'Export…';
  String get restoreFromExport => 'Restore from export…';
  String fileError(String message) =>
      'The file could not be read or written: $message';
  String exportSaved(bool encrypted, int kb) =>
      '${encrypted ? 'Encrypted' : 'Plain'} export saved ($kb KB)';
  String get fileTooLargeExport =>
      'The file is larger than any BodyTMI export.';
  String get notAnExport => 'This is not a BodyTMI export file.';
  String get restored =>
      'Restored. The previous profile was kept as a recovery backup.';
  String get replaceProfileTitle => 'Replace this profile?';
  String get replaceProfileBody =>
      "Everything in this profile is replaced by the export. A recovery "
      "backup of the current profile is kept in the app's storage. The "
      "profile keeps its own lock.";
  String get exportEmpty => 'The export is empty.';
  String exportHolds(String counts) => 'The export holds $counts.';
  String get export => 'Export';
  String get encryptWithPassphrase => 'Encrypt with a passphrase';
  String get exportPassphraseNote =>
      'This passphrase belongs to the file only; it can differ from the '
      'profile lock. Without it the file cannot be opened.';
  String get plainExportNote =>
      'A plain export is readable by anyone who gets the file, including '
      'cloud services it is saved to.';
  String get encryptedExport => 'Encrypted export';
  String get exportPassphrase => "The export's passphrase";
  String get open => 'Open';
  String get healthConnectDenied =>
      'Health Connect did not allow reading steps. You can allow it in '
      'Health Connect settings.';
  String get healthConnectNoSteps =>
      'Health Connect has no steps for the last 30 days.';
  String get upToDate => 'Up to date.';
  String importedStepDays(int count) => plural(
    count,
    'Imported 1 day of steps.',
    'Imported $count days of steps.',
  );
  String get healthConnectNote =>
      'BodyTMI reads only step counts from Health Connect, one total per day '
      'as Health Connect combines them (a phone and a band are not counted '
      'twice). Nothing is written to Health Connect or sent anywhere. While '
      'connected, the last days are read again when the app opens.';
  String get healthConnectUnavailable =>
      'Health Connect is not available on this phone. Steps can still be '
      'entered by hand or imported from a file.';
  String get connectHealthConnect => 'Connect Health Connect';
  String get importLast30 => 'Import the last 30 days';
  String get noStepsRecorded => 'No steps recorded yet.';
  String get reminderChannel => 'Routine reminders';
  String get reminderChannelDescription => 'Your routines when they are due.';
  String get routine => 'Routine';
  String reminderDue(String clock) => 'Due $clock';
  String get unlockBodyTmi => 'Unlock BodyTMI';
  String get healthDataLocked => 'Your health data is locked';

  // Device unlock failure.
  String deviceUnlockFailed(String detail) =>
      'Device unlock failed or was cancelled. A screen lock (PIN, pattern '
      'or password) must be set on the phone. ($detail)';

  // Last leftovers.
  String loggedPractice(Object minutes, String name) =>
      'Logged $minutes min of $name';
  String get bpm => 'bpm';

  // Setup help (help.dart).
  String get help => 'Help';
  String get howToSetUp => 'How to set this up';
  String get optional => 'optional';
  String get youAreHere => 'you are here';
  String get goThere => 'Go there';
  String get helpTrainingTitle => 'Setting up training';
  String get helpTrainingIntro =>
      'The steps in order. Only a program is required; bodyweight training needs no gym or equipment.';
  String get helpGymsTitle => 'Add a gym and its equipment';
  String get helpGymsBody =>
      'In Gyms & equipment, add a gym, then the equipment there: a bar with its plates, a pin stack and its settings, dumbbells. Pick the kind of equipment a program names (e.g. Olympic barbell) so workouts can use it. This gives you the plate calculator and records what you lifted on. You can also add equipment that is not at any gym, e.g. at home.';
  String get helpProgramTitle => 'Get a program';
  String get helpProgramBody =>
      'In Start a program, either add the starter catalog and fill in a blueprint such as GZCLP with your starting weights, or make your own: create workouts under Your workouts, then a New program that puts them in order as days. Programs published with the command-line tool appear here too.';
  String get helpRunTitle => 'Start the program';
  String get helpRunBody =>
      'Press Start next to a program. Choose whether it starts over when it ends and, if you have gyms, where you usually train. Several programs can run at once, e.g. strength and cardio.';
  String get helpWorkoutTitle => 'Do the next workout';
  String get helpWorkoutBody =>
      'On Train, press Start workout. If the workout uses equipment and you have gyms, choose the gym and which bar or machine each exercise uses, or No gym. Then log each set.';
  String get helpProgressionTitle => 'Review progression';
  String get helpProgressionBody =>
      'After finishing, the program proposes the next targets. Accept or decline each proposal; nothing changes until you do.';
  String get helpDietTitle => 'Setting up a diet plan';
  String get helpDietIntro =>
      'The energy formulas need some facts about you; the plan is built from them.';
  String get helpAboutTitle => 'Fill in About you';
  String get helpAboutBody =>
      'Sex, birth date and height. Which ones a formula needs depends on the formula.';
  String get helpWeighInTitle => 'Log a weigh-in';
  String get helpWeighInBody =>
      'Every formula uses your body mass. Weigh in regularly so the trend follows you.';
  String get helpMaintenanceTitle => 'Choose a maintenance formula';
  String get helpMaintenanceBody =>
      'On the Diet plan screen, under Maintenance energy, choose one formula, or enter your own value.';
  String get helpStartPlanTitle => 'Start a plan';
  String get helpStartPlanBody =>
      'Press Start a plan, compare the programmes side by side and activate one. Its daily targets then show in Food.';
  String get helpDietReviewTitle => 'Follow the reviews';
  String get helpDietReviewBody =>
      'Reviews of your weigh-ins and diary may propose changes, such as 100 kcal less a day. Accept or decline them on the Diet plan screen.';
  String get helpCsvTitle => 'Importing a CSV file';
  String get helpCsvIntro =>
      'Measurements from another app or a spreadsheet, one row per day or time.';
  String get helpCsvFileTitle => 'Choose the file';
  String get helpCsvFileBody =>
      'Pick the CSV file, or a saved mapping first if you have imported this kind of file before.';
  String get helpCsvFormatTitle => 'Check the format';
  String get helpCsvFormatBody =>
      'Check the delimiter, decimal mark, header row and which column holds the date (and time, needed for body mass).';
  String get helpCsvColumnsTitle => 'Map the columns';
  String get helpCsvColumnsBody =>
      'Choose the measure and unit for each column to import; leave the others out.';
  String get helpCsvImportTitle => 'Preview and import';
  String get helpCsvImportBody =>
      'The preview shows new, unchanged and changed rows and any errors. Importing the same file again changes nothing.';
  String get helpCsvSaveTitle => 'Save the mapping';
  String get helpCsvSaveBody =>
      'Save it to reuse next time the same app exports a file.';
  String get helpGoalsTitle => 'Goals, routines, trials and reviews';
  String get helpGoalsIntro =>
      'Four separate tools; none needs the others. All of them read what you already log.';
  String get helpGoalsBody =>
      'Follow one daily measure over a period, e.g. at least 8000 steps a day for a month. Days without data are unknown, not failures.';
  String get helpRoutinesBody =>
      'Things to do on certain days, done when their evidence is logged (a walk, a practice, a weigh-in) or when you tick them. They can remind you.';
  String get helpTrialsBody =>
      'Compare a baseline period with a period of doing something differently, e.g. sleep before and after an earlier bedtime.';
  String get helpReviewsBody =>
      'A named set of daily measures you look at together, e.g. every Sunday.';

  // Workout editor (workout_editor.dart).
  String secondsShort(int n) => '$n s';
  String minutesShort(int n) => '$n min';
  String minutesSeconds(int m, int s) => '$m min $s s';
  String get yourWorkouts => 'Your workouts';
  String get noWorkoutsYet =>
      'No workouts yet. Make one here, then put it in a program.';
  String get newWorkout => 'New workout';
  String get editWorkout => 'Edit workout';
  String get cannotEditWorkout => 'Not editable in the app';
  String get cannotEditWorkoutBody =>
      'This workout uses structures the app editor does not handle (such as time windows, AMRAP blocks, variants, single-side sets or drop-set bouts). Saving it from the app could lose them, so edit it with the command-line tool instead.';
  String get ok => 'OK';
  String get workoutNeedsName => 'Give the workout a name.';
  String get workoutNeedsExercise => 'Add at least one exercise.';
  String workoutSaved(Object revision) => 'Workout saved (revision $revision)';
  String get workoutNameHint => 'e.g. Upper A';
  String editPublishesRevision(int n) =>
      'Saving publishes revision $n. Programs keep the revision they use until you update them.';
  String get workoutEmpty => 'No exercises yet.';
  String get addExercise => 'Add exercise';
  String get addSuperset => 'Add superset';
  String get saveWorkout => 'Save workout';
  String get superset => 'Superset';
  String get moreOptions => 'More options';
  String get moveUp => 'Move up';
  String get moveDown => 'Move down';
  String get remove => 'Remove';
  String roundsWithRest(int rounds, String rest) =>
      '${plural(rounds, "$rounds round", "$rounds rounds")} · rest $rest between';
  String get addToSuperset => 'Add exercise to superset';
  String thenRest(String rest) => 'then rest $rest';
  String get addSets => 'Add sets';
  String get editSets => 'Edit sets';
  String restBeforeNext(String rest) => 'Rest $rest before the next exercise';
  String get noRestBeforeNext => 'No rest before the next exercise';
  String get restBeforeNextTitle => 'Rest before the next exercise';
  String progressesWith(String preset) => 'progresses with $preset';
  String restLower(String rest) => 'rest $rest';
  String get tapToChoose => 'Tap to choose';
  String get enterReps => 'Enter the number of reps.';
  String get enterWeightTarget => 'Enter the weight.';
  String get enterDurationSeconds => 'Enter the duration in seconds.';
  String get editExercise => 'Edit exercise';
  String get implementation => 'Variant';
  String get noEquipment => 'No equipment';
  String get repsAndWeight => 'Reps & weight';
  String get repsOnly => 'Reps';
  String get timed => 'Time';
  String get workTargetsNote =>
      'Targets for the work sets. Warm-ups and back-offs can have their own.';
  String get durationSeconds => 'Duration (seconds)';
  String get startFromLastWeight => 'Start from last time\'s weight';
  String get startFromLastWeightNote =>
      'Suggests the weight you used the last time instead of the target above.';
  String get noFittingPresets =>
      'No progression presets fit these targets. Programs from the starter catalog bring their own.';
  String get noProgression => 'None (you set the targets)';
  String get searchExercises => 'Search or name a new exercise';
  String get noCatalogExercises =>
      'No exercises in the catalog. Add the starter catalog on Start a program, or type a name for your own.';
  String newExerciseNamed(String name) => 'New exercise: $name';
  String get enterSetCount => 'Enter between 1 and 100 sets.';
  String get enterRestSeconds => 'Enter the rest in whole seconds.';
  String get setRole => 'Kind of sets';
  String get numberOfSets => 'Number of sets';
  String get restBetweenSetsSeconds => 'Rest between sets (seconds)';
  String get restAfterTheseSeconds => 'Rest after these sets (seconds)';
  String get restAfterTheseHelp =>
      'Before the next group of sets of this exercise';
  String get overrideTargetsNote =>
      'Leave a field empty to use the exercise\'s target.';
  String exerciseTargetIs(String value) => 'Exercise target: $value';
  String get removeTheseSets => 'Remove these sets';
  String get enterRounds => 'Enter 1–100 rounds and the rest in whole seconds.';
  String get supersetNote =>
      'The exercises are done one after another without rest; the rest comes after each round.';
  String get rounds => 'Rounds';
  String get restBetweenRoundsSeconds => 'Rest between rounds (seconds)';
  String get removeLastExercise => 'Remove the last exercise';
  String get seconds => 'Seconds';
  String get zeroMeansNoRest => '0 or empty means no rest';

  // Program editor (program_editor.dart).
  String get cannotEditProgram => 'Not editable in the app';
  String get cannotEditProgramBody =>
      'This program has nested groups, repeated blocks or group-level overrides, which the app editor does not handle. Saving it from the app could lose them, so edit it with the command-line tool instead.';
  String get updateRunsTitle => 'Update running programs?';
  String updateRunsBody(int runs, int revision) =>
      '${plural(runs, "One run", "$runs runs")} of this program use an older revision. Update to revision $revision from the next workout? Finished workouts keep the revision they were done with.';
  String get notNow => 'Not now';
  String get updateRuns => 'Update';
  String someRunsNotUpdated(String reasons) => 'Not updated: $reasons';
  String programSaved(int revision) => 'Program saved (revision $revision)';
  String get newProgram => 'New program';
  String get editProgram => 'Edit program';
  String get programNameHint => 'e.g. Upper/Lower';
  String get programDaysNote =>
      'The days are done in this order, one workout each. Whether the program starts over at the end is chosen when you start it.';
  String programEditNote(int revision) =>
      'Saving publishes revision $revision. Running programs keep their revision until you update them.';
  String get makeWorkoutFirst => 'Make a workout first under Your workouts.';
  String useLatestWorkouts(int days) =>
      'Use the latest workout revisions (${plural(days, "1 day", "$days days")})';
  String get days => 'Days';
  String newerRevision(int revision) => 'revision $revision available';
  String get addDay => 'Add day';
  String get editDay => 'Edit day';
  String get saveProgram => 'Save program';
  String get chooseWorkout => 'Choose the workout.';
  String get workout => 'Workout';
  String get dayLabelOptional => 'Day name (optional)';
  String get dayLabelHint => 'Shown on Train; the workout name otherwise';
  String useLatestRevision(int revision) =>
      'Use the latest revision ($revision)';
  String pinnedRevision(int revision) =>
      'Otherwise the day keeps revision $revision';
  String get programNeedsName => 'Give the program a name.';
  String get programNeedsDay => 'Add at least one day.';
  String get editPrograms => 'Tap a program to edit it.';

  // About (about.dart).
  String get about => 'About';
  String versionLine(String version) => 'BodyTMI $version';
  String get aboutNote =>
      'Free and open source (BSD-2-Clause-Patent). Your data stays on this phone unless you export or share it.';
  String get aboutLegalese =>
      'Copyright 2026 BodyTMI contributors. BSD-2-Clause-Patent.';
  String get licences => 'Licences';

  // Health Connect step sources (health_connect.dart).
  String get countStepsFrom => 'Count steps from';
  String get countStepsFromNote =>
      'Health Connect adds up every app and device that counts steps, so a phone and a band can together show more steps than you walked. If one of them is your real count, choose it. Days are imported again when you change this.';
  String get allStepSources => 'All sources (Health Connect\'s total)';
  String stepsLastWeek(String steps) => '$steps steps in the last 7 days';

  // Label photo unit misreads (label_photo.dart).
  String unitMisread(String nutrient) => 'The unit on $nutrient may be misread';

  // Program runs (train.dart).
  String get pausedPrograms => 'Paused programs';
  String get pauseProgram => 'Pause program';
  String get resumeProgram => 'Resume program';
  String get endProgram => 'End program';
  String endProgramTitle(String name) => 'End $name?';
  String get endProgramBody =>
      'The program gets no more workouts and cannot be resumed. Finished workouts, history and progression are kept. To do it again later, start it anew.';
  String programPaused(String name) => '$name paused';
  String programResumed(String name) => '$name resumed';
  String programEnded(String name) => '$name ended';

  // Body log (body_entry.dart).
  String get logBody => 'Log body';
  String get bodyFatScale => 'Body fat (scale)';
  String get bodyFatScaleHelp => 'Saved as a bio-impedance reading';
  String get measurementsOptional => 'Measurements';
  String get measurementsNote => 'Optional tape measurements';
  String get addSite => 'Add a site';
  String get bodyEntryNotNumber => 'Each filled-in value must be a number.';
  String get bodyEntryNothing => 'Fill in at least one value.';
  String bodyEntrySaved(String what) => 'Saved: $what';
  String bodyEntryPartly(String saved, String error) =>
      'Saved $saved, then stopped: $error';
  String circumferenceSite(String site) => switch (site) {
    'waist' => 'Waist',
    'navel' => 'Navel',
    'hip' => 'Hip',
    'neck' => 'Neck',
    'chest' => 'Chest',
    'shoulders' => 'Shoulders',
    'upper-arm' => 'Upper arm',
    'forearm' => 'Forearm',
    'thigh' => 'Thigh',
    'calf' => 'Calf',
    'wrist' => 'Wrist',
    'ankle' => 'Ankle',
    _ => prettyId(site),
  };

  // Body-fat trend (body.dart).
  String bodyFatTrendNote(String day) => 'Trend; latest reading $day';
  String readingDays(int days) =>
      plural(days, '$days day with readings', '$days days with readings');
  String get bodyFatNeedMore =>
      'Two days with readings in this period draw a chart.';

  // Workout editor, simple view additions.
  String get maxReps => 'max reps';
  String repRange(String low, String high) => '$low–$high reps';
  String get eachSideLower => 'each side';
  String get eachSideTitle => 'Each side';
  String get eachSideNote =>
      'Every set is done on the left and then the right side.';
  String get untilReady => 'until ready';
  String minutesRange(int from, int to) => '$from–$to min';
  String get restUntilReady => 'Until ready';
  String get restUntilReadyNote => 'No clock; go on when you are ready.';
  String get restUpTo => 'Up to (s)';
  String get restUpToHelp => 'Optional, for a range like 2–3 min';
  String get enterRestRange =>
      'Enter the rest in whole seconds; an upper end must be above it.';
  String get enterRepRange => 'Enter a rep range, e.g. 8 to 12.';
  String get repsTarget => 'Target';
  String get repsRange => 'Range';
  String get repsMax => 'As many';
  String get repsFrom => 'From';
  String get repsTo => 'To';
  String get repsTargetNote => 'A set number of reps.';
  String get repsRangeNote =>
      'Any number in the range counts; the target above is the suggestion.';
  String get repsMaxNote =>
      'As many reps as possible; you enter how many you did.';
  String get sameAsBetweenSets => 'Same as between sets';
  String sameAsBetweenSetsNote(String rest) =>
      'Follows the rest between sets ($rest), also when you change it.';
  String get sameRestSuffix => ' (same as between sets)';
  String get setupNoteField => 'Setup note (optional)';
  String get setupNoteHelp =>
      'E.g. bench at 30°, seat at 4. Changing it later starts separate history for the exercise.';
  String get prepSeconds => 'Get ready (s)';
  String get prepSecondsHelp => 'Countdown before each timed set; 0 for none';

  // Workout editor, advanced view (workout_outline.dart).
  String get simpleView => 'Simple';
  String get advancedView => 'Advanced';
  String get needsAdvancedView =>
      'This workout uses parts only the advanced view shows.';
  String get exercisesTitle => 'Exercises';
  String get planTitle => 'Plan';
  String get outlineNote =>
      'Parts are done from top to bottom; indented parts belong to the one above. Tap a part to change it, ⋮ for more.';
  String get addPart => 'Add a part';
  String get addAfter => 'Add a part after';
  String get addInside => 'Add a part inside';
  String get wrapRepeat => 'Repeat this';
  String get wrapGroup => 'Put in a group';
  String get wrapWindow => 'Put in a time window';
  String get unwrap => 'Take out of this';
  String get newExerciseEllipsis => 'New exercise…';
  String get secondExercise => 'Second exercise';
  String get partSet => 'Set';
  String get partSetNote => 'One set of an exercise';
  String get partSets => 'Sets';
  String get partSetsNote => '3 sets with 2 min between';
  String get partRest => 'Rest';
  String get partRestNote => 'A rest of its own, timed or until ready';
  String get partSupersetNote => 'Two exercises back to back, 3 rounds';
  String get partDropSet => 'Drop set';
  String get partDropSetNote =>
      'A set, then two lighter drops (about 80 % and 60 %) without rest; counted as one set';
  String get partCluster => 'Cluster';
  String get partClusterNote =>
      '4 mini-sets with 20 s between; counted as one set';
  String get partRestPause => 'Rest-pause';
  String get partRestPauseNote =>
      'A set, then two as-many-as-possible mini-sets after 15 s; counted as one set';
  String get partEmom => 'EMOM';
  String get partEmomNote =>
      'Every minute on the minute for 10 minutes; the rest of each minute is rest';
  String get partAmrap => 'AMRAP';
  String get partAmrapNote =>
      'As many rounds as possible in 10 minutes; the score is the rounds';
  String get partGroup => 'Group';
  String get partOneSet => 'Counted as one set';
  String get partRepeat => 'Repeat';
  String get partWindow => 'Time window';
  String get oneSetLower => 'one set';
  String timesCount(int n) => '$n ×';
  String withinTime(String time) => 'Within $time';
  String amrapFor(String time) => 'AMRAP $time';
  String lockedPart(String type) => '$type (edit with the command-line tool)';
  String sideName(String side) => side == 'left'
      ? 'left'
      : side == 'right'
      ? 'right'
      : side;
  String get bothSides => 'Both';
  String get timesLabel => 'Times';
  String get restBetweenSeconds => 'Rest between (s)';
  String get countsAsOneSet => 'Counts as one set';
  String get countsAsOneSetRepeatNote =>
      'For clusters: the repeats together are one set in history.';
  String get countsAsOneSetGroupNote =>
      'For drop sets and rest-pause: the parts together are one set in history.';
  String get groupNote => 'The parts inside are done in order.';
  String get windowNote =>
      'What is inside is done within this time; what is left of it is rest. Repeat a 60 s window for EMOM.';
  String get restNeedsTime => 'A rest needs a time or Until ready.';
  String get amrapNote =>
      'As many rounds as possible within the time. The round is a small workout of its own.';
  String get minutesLabel => 'Minutes';
  String get editRound => 'Edit the round';
  String get enterAmrapMinutes => 'Enter the time in minutes.';
  String get amrapRound => 'AMRAP round';

  // EMOM and AMRAP runners (timed_blocks.dart).
  String get timedWorkout => 'Timed workout';
  String get timedWorkoutDone =>
      'All windows are done. Finish the workout below.';
  String get startClock => 'Start the clock';
  String get windowTimeUp => 'Time is up for this window. Was the set done?';
  String windowRecover(String set) => 'Done: $set. Rest until the next window.';
  String get doneInTime => 'Done in time';
  String get logPartialSet => 'Log what I did';
  String get didNotDoIt => 'Did not do it';
  String get enterWhatIDid => 'Enter what I did';
  String get recoverClock =>
      'The clock was interrupted. Continue from the last saved time';
  String get amrapStartNote =>
      'As many rounds as possible before the time is up. Tap Done after each set.';
  String get startAmrap => 'Start AMRAP';
  String get skipAmrap => 'Skip this AMRAP';
  String get skipAmrapTitle => 'Skip the AMRAP?';
  String get skipAmrapBody => 'It is recorded as skipped, with no rounds.';
  String get skipThis => 'Skip';
  String amrapRoundNow(int round, String set) => 'Round $round · $set';
  String amrapTimeUp(int rounds) =>
      'Time! ${plural(rounds, "1 full round", "$rounds full rounds")}. Log the set you were on if you did some of it.';
  String get finishAmrap => 'Finish the AMRAP';
  String amrapDone(int rounds) =>
      'AMRAP done: ${plural(rounds, "1 full round", "$rounds full rounds")}.';
  String get nextWindow => 'Next window…';

  // Workout editor: more options and variants.
  String get moreOptionsTitle => 'More options';
  String get moreOptionsNote =>
      'Settings, tempo, bodyweight, how weight is entered';
  String get settingsTitle => 'Settings';
  String get settingsNote =>
      'Choices like grip or stance. Each set can use one; progression can move between them.';
  String get defaultLower => 'default';
  String get addSetting => 'Add a setting';
  String get editSetting => 'Edit setting';
  String get removeSetting => 'Remove this setting';
  String get settingName => 'Name';
  String get settingNameHint => 'e.g. Grip';
  String get settingValues => 'Choices, separated by commas';
  String get settingValuesHint => 'e.g. Narrow, Shoulder width, Wide';
  String get settingDefault => 'Default';
  String get settingNeedsName => 'Give the setting a name not used by another.';
  String get settingNeedsValues => 'Give at least two choices.';
  String get tempoLabel => 'Tempo';
  String get tempoHelp =>
      'Seconds: lowering, pause, lifting, pause (e.g. 3-1-2-0). The clock cues each phase.';
  String get enterTempo =>
      'Enter the tempo as seconds per phase, e.g. 3-1-2-0.';
  String get nearEndLabel => 'Warn before the end (s)';
  String get nearEndHelp => 'A cue this many seconds before a timed set ends';
  String get confirmOnTarget => 'Done when the time is reached';
  String get confirmOnTargetNote =>
      'Reaching the full time records the set as planned, without a tap (intervals).';
  String get bodyweightLoad => 'Bodyweight load';
  String get bodyweightLoadNote =>
      'Estimate the load from your body mass, e.g. push-ups or pull-ups.';
  String get bodyShare => 'Share of body mass';
  String get bodyShareHelp =>
      'From 0 to 1: about 0.65 for push-ups, 1 for pull-ups and dips';
  String get enterBodyShare => 'Enter a share above 0 and at most 1.';
  String get weightIsAdded => 'The weight field is added weight';
  String get weightEntered => 'Weight is entered as';
  String get notSaid => 'Not said';
  String massBasis(String basis) => switch (basis) {
    'per-implement' => 'Per dumbbell or kettlebell',
    'per-side' => 'Per side of the bar',
    'assembly-total' => 'Total, bar included',
    'added-load' => 'Plates only, bar not included',
    'nominal-setting' => 'The machine\'s setting',
    _ => basis,
  };
  String get implementsLabel => 'How many (e.g. 2 dumbbells)';
  String get enterImplements => 'Enter 1–64.';
  String get startFromLastTime => 'Start from last time';
  String variesBy(String lever) => 'Varies by $lever';
  String whenSetting(String lever, String value) => '$lever: $value';
  String get varyBySetting => 'Vary by a setting…';
  String get keepOneBranch => 'Keep one choice…';
  String get chooseSetting => 'Vary by which setting?';
  String get chooseBranch => 'Keep which choice?';
  String get noSettingsYet =>
      'No exercise has settings yet. Add one under the exercise\'s More options.';
  String get settingsForSet => 'Settings for this set';
  String defaultSetting(String value) => 'Default ($value)';
  String tempoPhaseName(String id) => switch (id) {
    'lower' => 'Lower',
    'bottom' => 'Pause',
    'lift' => 'Lift',
    'top' => 'Pause',
    _ => prettyId(id),
  };
  String get endSet => 'End set';
  String get setEnded => 'Set ended';

  // New progression preset (workout_options.dart).
  String get newProgression => 'New progression';
  String get newProgressionEllipsis => 'New progression…';
  String get weightStep => 'Weight step';
  String get enterWeightStep => 'Enter how much the weight goes up.';
  String get deloadAfterLabel => 'Deload after';
  String get deloadAfterHelp => 'failed sessions in a row';
  String get deloadPercentLabel => 'Deload by';
  String get enterDeload =>
      'Enter the failed sessions before a deload and its percentage (0–100).';
  String get progressionName => 'Name (optional)';

  // Rest by outcome.
  String hardRest(String rest) => 'hard $rest';
  String failedRest(String rest) => 'failed $rest';
  String get restByOutcome => 'Longer after a hard or failed set';
  String get restByOutcomeNote =>
      'The rest clock suggests these instead; you still go on when ready.';
  String get afterHardSet => 'After a hard set (s)';
  String get afterFailedSet => 'After a failed set (s)';
  String get logWithoutRating => 'Log without rating';
  String restElapsed(String time) => 'Rest $time';
  String restReadyElapsed(String time) => 'Rest $time · ready';
  String suggestRest(String time) => 'Suggested $time';
  String suggestAfterHard(String time) => 'Hard set: suggested $time';
  String suggestAfterFailed(String time) => 'Failed set: suggested $time';

  // Effort targets.
  String effortChoice(String rpe, String rir) => 'RPE $rpe · $rir RIR';
  String get targetEffort => 'Target effort';
  String get targetEffortHelp =>
      'Optional. Logging a set then asks how hard it was; a point or more harder than planned gets the longer rest.';
  String get noEffortTarget => 'No effort target';
  String get howHardWasIt => 'How hard was it?';
  String effortTargetWas(String target) => 'Target: $target';
  String get effortRating => 'Effort (optional)';
  String atEffort(String effort) => '@ $effort';

  // Warm-up ramps.
  String get warmupType => 'Warm-up type';
  String warmupMode(String mode) => switch (mode) {
    'percent' => '% of first work set',
    'increment' => 'Start weight + fixed step',
    'count' => 'Start weight + number of sets',
    _ => 'Fixed sets',
  };
  String warmupModeNote(String mode) => switch (mode) {
    'percent' => 'Each set is a share of the day\'s first work set, so the warm-ups follow when the weight goes up. The default, 6 reps at 40 % then 6 at 80 %, is the progressive warm-up from Ribeiro et al. 2020.',
    'increment' => 'From the start weight in equal steps, every weight below the work set: the heavier the work set, the more warm-up sets.',
    _ => 'From the start weight in even steps towards the work set, always this many sets.',
  };
  String get repsLabel => 'Reps';
  String get percentOfWork => 'Of work set';
  String get addWarmupSet => 'Add warm-up set';
  String get startWeight => 'Start weight';
  String get rampStep => 'Step';
  String get repsDropPerSet => 'Fewer reps per set';
  String get repsDropHelp => 'Optional; never below 1';
  String get roundDownTo => 'Round down to';
  String get roundDownToHelp => 'Used when no bar with plates is chosen';
  String get enterRoundTo => 'Enter a positive weight to round to.';
  String get enterRepsDrop =>
      'Fewer reps per set is a whole number, 1 or more.';
  String get enterWarmupPercents =>
      'Each warm-up set needs reps and a percentage between 0 and 100.';
  String get enterWarmupFields =>
      'Enter the start weight, reps and the step or number of sets (at most 20).';
  String repsDropShort(int n) => '−$n per set';
  String rampIncrement(String start, String step, String reps) =>
      'from $start in $step steps × $reps';
  String rampCount(int sets, String start, String reps) =>
      '$sets sets from $start × $reps';
  String get warmupsGenerated => 'Warm-ups';
  String get duplicate => 'Duplicate';

  // Archiving workouts.
  String get archiveWorkout => 'Archive';
  String get deleteWorkout => 'Delete';
  String get restoreWorkout => 'Restore';
  String archivedWorkouts(int n) => 'Archived workouts ($n)';
  String get archivedWorkoutsNote =>
      'Hidden from your workouts and programs; their history, records and charts stay.';
  String cannotDeleteWorkout(String name) => '$name can\'t be deleted';
  String workoutPinnedBy(String by) => 'It is part of $by.';
  String get archiveInstead => 'You can archive it to hide it.';
  String deleteWorkoutTitle(String name) => 'Delete $name?';
  String get deleteUnusedBody =>
      'It has never been used, so nothing else is affected.';
  String workoutHasHistory(String name) => '$name has history';
  String workoutHasHistoryBody(int n) =>
      'It has been done $n ${n == 1 ? 'time' : 'times'}. Archive it to hide it and keep its history; archived workouts can be deleted with their history from the archived list.';
  String deleteWithHistoryBody(int n) =>
      'This also deletes its $n ${n == 1 ? 'session' : 'sessions'}: results, records, charts and progression from them are gone for good. This cannot be undone.';
  String get deleteForGood => 'Delete for good';
  String archivedPrograms(int n) => 'Archived programs ($n)';
  String get archivedProgramsNote =>
      'Hidden from your programs; their runs and history stay.';
  String get deleteUnusedProgramBody =>
      'It has never been run, so nothing else is affected.';
  String programWasRun(int n) =>
      'It has been run $n ${n == 1 ? 'time' : 'times'}, and its runs keep their history.';
  String get programFromBlueprint =>
      'It was filled in from a blueprint, which keeps track of it.';

  // Set grid.
  String get restColumn => 'Rest';
  String get addSet => 'Add set';
  String get addWarmups => 'Add warm-ups';
  String get gridColumns => 'Columns';
  String get restAfterThisSet => 'Rest after this set (seconds)';
  String cellMode(String mode) => switch (mode) {
    'above' => 'Same as above',
    'firstWork' => '% of first work set',
    'previous' => '% of the set above',
    'range' => 'Rep range',
    'max' => 'As many as possible',
    _ => 'Exact',
  };
  String get workFollowsProgression =>
      'Work sets follow progression; make this a back-off or drop set first.';
  String get percentOfFirstWork => 'Of first work set';
  String get percentOfAbove => 'Of the set above';
  String get relativeNote =>
      'Worked out each time you start the workout, so it follows when the work set goes up.';
  String get enterPercentOf =>
      'Enter a percentage above 0 (at most 200) and a positive weight to round to.';
  String get changeForAllSets => 'Change for all sets';
  String get atLeastReps => 'At least (reps)';
  String get atLeastRepsHelp =>
      'Optional: shown as 6+; fewer counts as a failed set';
  String get enterAtLeastReps =>
      'At least is a whole number of reps, 1 or more.';
  String get discardChangesTitle => 'Discard changes?';
  String get discardChangesBody =>
      'You have changes that are not saved. Leaving now loses them.';
  String get keepEditing => 'Keep editing';
  String get discard => 'Discard';

  // Exercise library.
  String get aiWritten => 'AI-written';
  String get aiWrittenReviewed => 'AI-written, reviewed';
  String get unreviewedText => 'Not reviewed';
  String get aboutThisExercise => 'About this exercise';
  String primaryMuscles(String m) => 'Mainly: $m';
  String secondaryMuscles(String m) => 'Also: $m';
  String usesEquipment(String e) => 'Equipment: $e';
  String exerciseSource(String name, String licence) =>
      'From $name ($licence), derived in part from wger.';
  String get exerciseLibrary => 'Exercise library';
  String get exerciseLibraryNote =>
      'OpenExerciseDB, in English. Pick one to add it to your exercises.';
  String get yourExercises => 'Your exercises';
  String get allMuscles => 'All';

  String get trainingMaxes => 'Training max';
  String trainingMaxStep(String observed, String from, String to) =>
      '$observed on the counted set: $from → $to';
  String trainingMaxApplied(String value) => 'Now $value';
  String get apply => 'Apply';

  // Archiving and deleting goals, routines, trials and reviews.
  String archivedItems(int n) => 'Archived ($n)';
  String get planningArchivedNote =>
      'Kept with their history, but no longer shown on Today or reminded.';
  String get markAchieved => 'Mark achieved';
  String get abandonGoal => 'Abandon';
  String get makeActiveAgain => 'Make active again';
  String get endRoutine => 'End (keep history)';
  String get startRoutineAgain => 'Start again';
  String get routineNotToday => 'Not due today';
  String routineEnded(String date) => 'Ended $date';
  String deleteItemTitle(String name) => 'Delete “$name”?';
  String get deleteGoalBody =>
      'The goal is removed for good. The data it measured stays. To keep it, mark it achieved or abandon it instead.';
  String get deleteRoutineBody =>
      'The routine and its check marks are removed for good. Activities, practices and measurements you logged stay. To keep its history, end it instead.';
  String get deleteTrialBody =>
      'The trial and its conclusion are removed for good. The data it compared stays. To keep it, conclude it instead.';
  String get deleteReviewBody =>
      'The saved review is removed. The data it shows stays.';
  String get deleteThisWorkout => 'Delete this workout';
  String get discardWorkout => 'Discard workout';
  String get deleteSessionBody =>
      'The workout and everything logged in it are removed for good. If it was the latest day of a program, that day comes up again; an earlier program day counts as skipped.';
  String get discardSessionBody =>
      'Nothing logged in this workout is kept. If it is a program day, that day stays next.';
  String get deleteImportedBody =>
      'The imported workout is removed for good. Importing the same file again brings it back.';

  // Archiving and deleting foods.
  String get archivedFoodsNote =>
      'Hidden from food search; diary entries and recipes that use them keep them.';
  String deleteFoodTitle(String name) => 'Delete $name?';
  String get deleteFoodUnusedBody =>
      'It is not logged in the diary or used in a recipe, so it is removed for good.';
  String foodLoggedBody(int n) =>
      'It is logged in $n diary ${n == 1 ? 'entry' : 'entries'}. Archive it to hide it and keep the diary, delete it but keep what was eaten (the ${n == 1 ? 'entry becomes a quick entry' : 'entries become quick entries'} named after it, so your past intake stays the same), or delete it for good together with ${n == 1 ? 'that entry' : 'those entries'}. A backup of the profile is saved first.';
  String get deleteWithEntries => 'Delete with entries';
  String foodInRecipes(String names) =>
      'It is used in $names, so it can only be archived. To delete it, take it out of those recipes first.';

  // Archiving and deleting catalog records.
  String get unusedRecordBody => 'Nothing uses it, so it is removed for good.';
  String recordInUseBody(String reason) =>
      'It is still in use, so it can only be archived: hidden from lists and pickers, while everything that uses it keeps it.\n\n$reason';
  String get archivedEquipmentNote =>
      'Hidden from lists and pickers; workouts that used them keep them.';

  // Archiving and deleting practices.
  String practiceLoggedBody(int n) =>
      'It has $n logged ${n == 1 ? 'session' : 'sessions'}. Archive it to hide it and keep them, or delete it for good together with ${n == 1 ? 'that session' : 'those sessions'}.';
  String get deleteWithSessions => 'Delete with sessions';
  String practiceUsedBy(String names) =>
      'It is named by $names, so it can only be archived.';
  String get practiceSessionRunning =>
      'A session of this practice is in progress; end or abandon it first.';
  String get deletePracticeSessionBody =>
      'This logged session is removed for good.';
  String get archivedPracticesNote =>
      'Hidden from this list; their logged sessions stay.';
  String get deleteRunBody =>
      'Ending the program keeps its finished workouts, records and progression. Deleting removes the program run and every workout done in it for good.';
  String endedPlans(int n) => 'Ended plans ($n)';
  String get deletePlanBody =>
      'The plan, its daily targets and its review proposals are removed for good. Your weigh-ins and diary stay.';
  String finishedPrograms(int n) => 'Finished programs ($n)';
  String get deleteEndedRunBody =>
      'The program run and every workout done in it are removed for good, with their records and progression.';

  // Meditation (meditation.dart).
  String get meditation => 'Meditation';
  String get meditationNote =>
      'A quiet timer with bells, or your own guided recordings.';
  String get addMeditation => 'Add meditation';
  String get meditationTimer => 'Timer';
  String get guidedAudio => 'Guided audio';
  String get addAudio => 'Add audio';
  String get audioLinkedNote =>
      'Linked, not copied: the file stays where it is and is not part of backups.';
  String get addDuration => 'Add a duration';
  String get addDurationTooltip => 'Add a duration button';
  String get startOnce => 'Start once';
  String removePresetTitle(String duration) => 'Remove the $duration button?';
  String get removePresetHint => 'Long-press a duration to remove it.';
  String get settleIn => 'Settle in';
  String get settleInNote =>
      'Quiet time before the timer starts, to get comfortable.';
  String get off => 'Off';
  String get startSound => 'At the start';
  String get intervalSound => 'Interval bell';
  String everyMinutes(int minutes) => 'Every $minutes min';
  String get endSound => 'At the end';
  String soundName(String id) => switch (id) {
    'bell' => 'Bell',
    'gong' => 'Gong',
    'bowl' => 'Singing bowl',
    _ => prettyId(id),
  };
  String get ownSoundFile => 'Own file…';
  String get bellsOnlyTimer =>
      'Bells ring in timer sessions; guided audio plays on its own.';
  String summaryStart(String sound) => '$sound at the start';
  String summaryEvery(String sound, int minutes) => '$sound every $minutes min';
  String summaryEnd(String sound) => '$sound at the end';
  String summarySettle(int seconds) => '$seconds s to settle in';
  String get noBells => 'No bells';
  String get relink => 'Relink';
  String audioMissing(String name) =>
      "Can't open $name. It may have been moved or deleted; relink it to the file.";
  String get audioDifferentFile =>
      'Linked. This is not the same file as before.';
  String get audioUnplayable =>
      "Couldn't play the audio; the timer keeps going.";
  String get audioLengthUnknown =>
      "Couldn't read the length; sessions with this file have no set end.";
  String removeTrackTitle(String name) => 'Remove $name?';
  String get removeTrackBody =>
      'Only the link is removed; the file and earlier sessions stay.';
  String get screenStaysOn =>
      'The screen stays on while the timer runs; leaving the app pauses it.';

  // Step goal (body_detail.dart, body.dart).
  String get stepGoal => 'Daily step goal';
  String get noStepGoal => 'No step goal set.';
  String get setStepGoal => 'Set a goal';
  String get changeStepGoal => 'Change goal';
  String get noGoal => 'No goal';
  String get stepGoalFromPlan => 'Set by your diet plan while it runs.';
  String get stepGoalNote =>
      'Applies from today; earlier days keep the goal they had.';
  String stepsToday(String done, String goal) => '$done of $goal today';
  String stepGoalMet(int met, int days) => 'Goal reached $met of $days days';
  String get goalLineNote =>
      'Dashed line: today’s goal; faded bars fell short of their day’s goal.';
  String get stepGoalReached => 'Goal reached';
  @override
  String get water => 'Water';
  @override
  String get noWaterYet => 'No water logged yet';
  @override
  String get waterUndoHint =>
      'Tap a cup to log it; long press to undo the last drink.';
  @override
  String waterLogged(String cup) => 'Logged $cup';
  @override
  String get waterUndone => 'Removed the last drink';
  @override
  String get noDrinkToUndo => 'Nothing to undo on this day';
  @override
  String get editCups => 'Edit cups';
  @override
  String get addCup => 'Add cup';
  @override
  String get cupsSaved => 'Cups saved';
  @override
  String get cupVolumeHint =>
      'Each cup needs a name and a volume above 0 and at most 5,000 ml.';
  @override
  String drinkCount(int count) => plural(count, '1 drink', '$count drinks');
  @override
  String waterWithFood(String total, String target) =>
      '$total of $target with water in food';
  @override
  String waterAtLeast(String total) => 'at least $total';
  @override
  String waterTargetNoFood(String target) =>
      'Target $target including water in food; log food to count it.';
  @override
  String waterTargetBySex(String female, String male) =>
      'Target $female for women, $male for men; set sex in About you.';
  @override
  String get waterSource =>
      'Adequate intake (NNR 2023), at moderate temperature and activity';
  @override
  String get sweatRate => 'Sweat rate';
  @override
  String perHour(String amount) => '$amount per hour';
  @override
  String sweatDetail(String loss, String mass, String percent, String fluid) =>
      'Lost $loss: body mass $mass ($percent) and $fluid drunk';
  @override
  String sweatBetween(String from, String to) =>
      'Between weigh-ins at $from and $to';
  @override
  String get sweatEstimateNote =>
      'An estimate: 1 kg counts as 1 l; urine and food are not counted.';
  @override
  String get sweatHint =>
      'Weigh yourself before and after the workout to estimate how much you sweat. Water logged in between counts as drunk.';
  @override
  String get sweatInconsistent =>
      'The numbers do not add up; a drink may be missing.';
  @override
  String get logTrainingWeighIn => 'Log training weigh-in';
  @override
  String get trainingWeighInSaved => 'Training weigh-in saved';
  @override
  String get measuresTitle => 'Your measures';
  @override
  String get measuresHint =>
      'Track anything the other areas do not cover, such as resting pulse, blood glucose or a daily rating.';
  @override
  String get measuresShortHint => 'pulse, glucose, anything';
  @override
  String get openEndedSession => 'Open-ended';
  @override
  String deleteProgramWithHistoryTitle(String name) =>
      'Delete $name and its history?';
  @override
  String deleteProgramWithHistoryBody(int runs, int sessions) =>
      'This deletes its $runs ${runs == 1 ? 'run' : 'runs'} and the $sessions ${sessions == 1 ? 'workout' : 'workouts'} logged in them, with their results and progression. The workouts themselves stay. A backup of the profile is saved first.';
  @override
  String get archiveBeforeDeleting =>
      'To delete it with its history, archive it first.';
  @override
  String get keepWhatWasEaten => 'Delete, keep what was eaten';
  @override
  String get setsPerMuscle => 'Sets per muscle';
  @override
  String get last7Days => 'Last 7 days';
  @override
  String get last4Weeks => 'Last 4 weeks';
  @override
  String perWeek(String n) => '$n / week';
  @override
  String notTrained(String list) => 'Not trained: $list';
  @override
  String noMusclesKnown(String list) =>
      'No muscles known for $list, so not counted.';
  @override
  String get muscleSetsNote =>
      'Completed working sets of finished workouts. A set counts fully for the groups of its exercise\'s main muscles and half for its other muscles. Warm-ups and imported history don\'t count.';
  @override
  String get noMuscleSets => 'No finished workouts in this period.';
  @override
  String get musclesTitle => 'Muscles';
  @override
  String get musclesHint =>
      'Tap a muscle group once for a main muscle, twice for one that also works, a third time to clear it.';
  @override
  String get mainMuscle => 'Main';
  @override
  String get alsoWorks => 'Also works';
  @override
  String get musclesNotSet => 'Not set: not counted in sets per muscle';
  @override
  String get chooseMainMuscle => 'Choose at least one main muscle group.';
  @override
  String get musclesSaved => 'Muscles saved';
  @override
  String get fluidLossOverLimit =>
      'You lost more than 2 % of your body mass. The American College of Sports Medicine advises drinking during exercise to prevent losses above 2 %, and replacing the deficit afterwards.';
  @override
  String get fluidLossWithinLimit =>
      'Within the American College of Sports Medicine aim of losing no more than 2 % of body mass during exercise.';
  @override
  String setMusclesFor(String name) => 'Set muscles: $name';
  @override
  String muscleGroup(String id) => switch (id) {
    'chest' => 'Chest',
    'back' => 'Back',
    'lower_back' => 'Lower back',
    'shoulders' => 'Shoulders',
    'biceps' => 'Biceps',
    'triceps' => 'Triceps',
    'forearms' => 'Forearms',
    'abs' => 'Core',
    'glutes' => 'Glutes',
    'quads' => 'Quadriceps',
    'hamstrings' => 'Hamstrings',
    'adductors' => 'Adductors',
    'calves' => 'Calves',
    'neck' => 'Neck',
    _ => prettyId(id),
  };
  @override
  String get whatWasIt => 'What was it? (optional)';
  @override
  String keepFoodName(String name) => 'Keep the name “$name”';
  @override
  String get entryNotesStay =>
      'If you keep what was eaten, notes on the entries stay as they are.';
  @override
  String cascadePart(String key, int n) => switch (key) {
    'observations' => n == 1 ? '1 recorded value' : '$n recorded values',
    'implementations' => n == 1 ? '1 variant' : '$n variants',
    'instances' => n == 1 ? '1 piece of equipment' : '$n pieces of equipment',
    'sessions' =>
      n == 1
          ? 'the gym on 1 logged workout (the workout stays)'
          : 'the gym on $n logged workouts (the workouts stay)',
    'runs' =>
      n == 1
          ? 'the default gym of 1 program run'
          : 'the default gym of $n program runs',
    _ => '$n $key',
  };
  @override
  String archiveFirstWithHistory(String parts) =>
      'Deleting it would also remove $parts. Archive it first; then you can delete it together with that.';
  @override
  String deleteCatalogWithHistoryBody(String parts) =>
      'This also removes $parts. It cannot be undone, but a backup of the profile is saved first.';
  @override
  String deleteWithHistoryTitle(String name) =>
      'Delete “$name” and its history?';
  @override
  String endRunsFirst(int n) =>
      '${n == 1 ? 'A run of it is' : '$n runs of it are'} still going. End ${n == 1 ? 'it' : 'them'} on the Train tab first.';
  @override
  String get newMeasure => 'New measure';
  @override
  String get noMeasures => 'No measures of your own yet.';
  @override
  String get measureUnit => 'Unit';
  @override
  String get noUnit => 'No unit (a plain number)';
  @override
  String get addValue => 'Add value';
  @override
  String get valueLabel => 'Value';
  @override
  String get yes => 'Yes';
  @override
  String get no => 'No';
  @override
  String get noValuesYet => 'Nothing recorded yet.';
  @override
  String get valueSaved => 'Saved';
  @override
  String get measureCreated => 'Measure created';
  @override
  String get measureNeedsName => 'Give the measure a name.';
  @override
  String get valueNotNumber => 'Enter a number.';
  @override
  String get valueMissing => 'Enter a value.';
  @override
  String measureKind(String kind) => switch (kind) {
    'quantity' => 'Number',
    'rating' => 'Rating 0–10',
    'boolean' => 'Yes or no',
    _ => 'Note',
  };

  // Clear data.
  String get clearData => 'Clear data';
  String get clearDataHint => 'delete whole areas for good';
  String get clearDataNote =>
      'Deletes everything in the areas you tick, for good. A backup of the '
      'whole profile is saved on this phone first. About you and your '
      'settings are never cleared.';
  String get clearOnlyBefore => 'Only what is dated before';
  String get clearEverything => 'Everything';
  String clearBefore(String date) => 'Before $date';
  String get clearLogged => 'Logged';
  String get clearSetUp => 'Set up';
  String get clearSetUpNote =>
      'Always cleared whole, whatever the date. What you set up can only '
      'go once what was logged with it is cleared too.';
  String clearArea(String area) => switch (area) {
    'body' => 'Body measurements',
    'steps' => 'Steps',
    'water' => 'Water',
    'journal' => 'Journal',
    'measures' => 'Values of your own measures',
    'food-diary' => 'Food diary',
    'sleep' => 'Sleep',
    'activities' => 'Activities',
    'practice-sessions' => 'Practice sessions and started day timers',
    'workouts' => 'Logged workouts',
    'imported-workouts' => 'Imported workouts',
    'foods' => 'My foods and recipes',
    'training-setup' => 'Workouts and programs',
    'gyms' => 'Gyms and equipment',
    'goals' => 'Goals, routines, trials and reviews',
    'practices' => 'Practices and day timers',
    'diet-plans' => 'Diet plans',
    'measure-definitions' => 'Your own measures',
    _ => area,
  };
  String clearAreaHint(String area) => switch (area) {
    'body' => 'Weight, body fat, circumferences and skinfolds. Height stays.',
    'journal' => 'Mood, energy, symptoms, pain and illness.',
    'measures' => 'Including imported ones such as heart rate.',
    'food-diary' => 'Logged food and complete-day marks.',
    'workouts' =>
      'With their program runs and progression; start the program again '
          'afterwards. A run that continues after the date is kept whole.',
    'foods' => 'Needs the food diary cleared, or what was eaten kept.',
    'training-setup' =>
      'Also exercises and progression rules. Needs every logged workout '
          'cleared.',
    'gyms' => 'Needs logged workouts that used them cleared.',
    'goals' => 'With the routine check-offs.',
    'practices' => 'Needs practice sessions and routines cleared.',
    'diet-plans' => 'Plans, cycles and day types.',
    'measure-definitions' => 'Needs their values cleared.',
    _ => '',
  };
  String clearItems(int n) =>
      n == 0 ? 'Nothing to delete' : plural(n, '1 item', '$n items');
  String get clearKeepEaten => 'Keep logged food as quick entries';
  String get clearReview => 'Review and delete…';
  String get clearReviewTitle => 'Delete for good?';
  String clearReviewBody(int n) =>
      '${plural(n, '1 item', '$n items')} will be deleted. A backup is saved '
      'on this phone first.';
  String clearCannot(String reason) => 'Cannot be cleared: $reason';
  String clearKept(String kind, int n) => switch (kind) {
    'run' => plural(
      n,
      '1 workout kept: its program run continues after the date.',
      '$n workouts kept: their program run continues after the date.',
    ),
    'equipment' => plural(
      n,
      '1 kind of equipment kept: your workouts name it.',
      '$n kinds of equipment kept: your workouts name them.',
    ),
    _ => plural(
      n,
      '1 logged entry kept as a quick entry.',
      '$n logged entries kept as quick entries.',
    ),
  };
  String clearDone(int n) => plural(n, 'Deleted 1 item.', 'Deleted $n items.');
  String get clearNothing => 'Nothing here can be cleared.';
  String get editMeals => 'Edit meals';
  String get mealsSaved => 'Meals saved';
  String get addMeal => 'Add meal';
  String get usualTime => 'Usual time';
  String get noUsualTime => 'No usual time';
  String get clearTime => 'Clear time';
  String get mealNameHint => 'Give every meal a name.';
  String get mealsHint =>
      'Choosing a meal sets the time to its usual time, or to the time of what is already logged for that meal.';

  @override
  String get thisAmount => 'This amount';
  @override
  String get dayWithThis => 'Day with this';
  @override
  String reachTarget(String nutrient, String amount) =>
      'Reach $nutrient target: $amount';
  @override
  String get waterFieldHelp =>
      'Optional. Left empty, it is estimated as what remains after fat, '
      'carbohydrate, fibre, protein and salt.';
  @override
  String get waterIncludesEstimates =>
      'Water in some foods is estimated from their nutrition labels.';
  @override
  String cookedInWater(int grams) =>
      'Boiled in water: add about $grams g water';
  @override
  String cookingWaterName(String food) => 'Cooking water ($food)';
  @override
  String get shareProgram => 'Share';
  @override
  String get saveProgramFile => 'Save as a file';
  @override
  String get savedProgramFile => 'Program file saved.';
  @override
  String get importSharedProgram => 'Import a shared program';
  @override
  String get importSharedProgramTitle => 'Import shared program';
  @override
  String get notASharedProgram => 'This is not a shared program.';
  @override
  String sharedProgramWorkouts(int count) => 'Workouts: $count';
  @override
  String sharedProgramLibrary(int count) =>
      'Exercises from the exercise library: $count';
  @override
  String sharedProgramNewExercises(String names) => 'New exercises: $names';
  @override
  String sharedProgramKept(String names) =>
      'You already have these; yours are kept: $names';
  @override
  String programImported(String name) => '$name was added to your programs.';
  @override
  String get measuredTimeRecorded => 'The measured time is recorded.';
  @override
  String get tempoPerValue => 'Each value has its own tempo';
  @override
  String get tempoFromSetting => 'Tempo comes from a setting above.';
  @override
  String tempoOf(String value) => 'Tempo for $value';
  @override
  String enterTempoFor(String value) =>
      'Enter the tempo for $value as seconds per phase, like 3-1-2-0.';
  @override
  String get progressionRules => 'Progression rules';
  @override
  String get progressionRulesHint =>
      'How weights and reps go up between workouts';
  @override
  String get noProgressionRules =>
      'No progression rules yet. Make one here, or when choosing an exercise in a workout.';
  @override
  String get rulesNote =>
      'A saved rule cannot be changed, because workouts and earlier decisions refer to it. To change how an exercise progresses, make a new rule and choose it in the workout.';
  @override
  String get newRule => 'New rule';
  @override
  String get ruleThreshold => 'Threshold rule';
  @override
  String get ruleOrdinal => 'Level ladder';
  @override
  String usedInWorkouts(String names) => 'Used in: $names';
  @override
  String get notUsedInWorkouts => 'Not used in any workout.';
  @override
  String get exerciseGroups => 'Exercise groups';
  @override
  String get exerciseGroupsHint =>
      'Your own groups of exercises, for filtering progress';
  @override
  String get noExerciseGroups => 'No groups yet.';
  @override
  String get newGroup => 'New group';
  @override
  String get editGroup => 'Edit group';
  @override
  String get groupNeedsName => 'Give the group a name.';
  @override
  String get groupEmpty => 'No exercises';
  @override
  String get exerciseGroupNote =>
      'A group only gathers exercises for viewing, and an exercise can be in several. Each exercise keeps its own history and progression.';
  @override
  String get noExercisesForGroup =>
      'No exercises yet. Add them in a workout first.';
  @override
  String get groupNoHistory =>
      'Nothing logged for the exercises in this group.';
  @override
  String get allGroups => 'All';
  @override
  String get hotDay => 'Hot day';
  @override
  String get sauna => 'Sauna';
  @override
  String waterTargetRaised(String amount) => 'Target raised by $amount';
  @override
  String get waterTargetBack => 'Target back to normal';
  @override
  String get waterExtraNote =>
      'How much more to drink is your own choice: needs in heat differ too much between people for one figure. Weighing yourself before and after shows your own loss.';
  @override
  String get waterExtraLabel => 'Add to the day\'s target (ml)';
  @override
  String get waterExtraRange => 'Enter 1–5000 ml.';
  @override
  String get galpinSwitch => 'Show the Galpin rule of thumb';
  @override
  String get galpinNote =>
      'For days with a logged workout: body weight in kg × 2 ml every 15–20 minutes of exercise, 50–100 % more on a hot day. From the Huberman Lab newsletter (2023); a rule of thumb, not a tested guideline, and not added to the target.';
  @override
  String galpinLine(String low, String high, String minutes) =>
      'Galpin rule of thumb: $low–$high more for $minutes min of exercise (not in the target)';
  @override
  String get galpinNeedsMass =>
      'Galpin rule of thumb: log a weigh-in to see it.';
  @override
  String get bodyFront => 'Front';
  @override
  String get bodyBack => 'Back';
  @override
  String get setsUnder5 => 'under 5 sets a week';
  @override
  String get sets5to9 => '5–9';
  @override
  String get sets10plus => '10 or more';
  @override
  String get weeklySetsNote =>
      'The weekly-set groups compared by Schoenfeld, Ogborn and Krieger (2017), who found more muscle growth with more weekly sets. They describe how much you did; they are not a target.';
  @override
  String get assistantTitle => 'Assistant';
  @override
  String get assistantHint => 'Ask an AI service about your records';
  @override
  String get assistantIntro =>
      'BodyTMI has no AI of its own. You can connect a service you choose (one on your own computer, or an online one) and ask it questions about your records. It reads them through a fixed set of lookups and cannot change anything.';
  @override
  String get assistantSetUp => 'Set up';
  @override
  String get assistantNoConversations => 'No conversations yet.';
  @override
  String get newConversation => 'New conversation';
  @override
  String get assistantSettingsTitle => 'Assistant settings';
  @override
  String get assistantEndpoint => 'Service address';
  @override
  String get assistantEndpointHelp =>
      'The base address of an OpenAI-compatible service, for example http://192.168.1.20:8080/v1';
  @override
  String get assistantModel => 'Model';
  @override
  String get assistantModelHelp => 'The model name as the service knows it';
  @override
  String get assistantKey => 'API key (optional)';
  @override
  String get assistantKeyHelp =>
      "Kept in this phone's keystore, never in the profile or in backups.";
  @override
  String get assistantKeySaved =>
      'A key is saved for this address. Leave empty to keep it.';
  @override
  String get assistantRemoveKey => 'Remove the saved key';
  @override
  String get assistantHttpWarning =>
      'This address is not encrypted (http). That is fine for a service on your own network; over the internet others could read what is sent.';
  @override
  String get assistantWhatIsSent => 'What is sent';
  @override
  String get assistantWhatIsSentBody =>
      'Your questions, and the records the service looks up to answer them (for example your weight, food, sleep or training for the dates it asks about), go to this address. BodyTMI cannot control what the service keeps. Each conversation shows exactly what was sent.';
  @override
  String get assistantSendTitle => 'Send to this service?';
  @override
  String assistantSendBody(String endpoint) =>
      'Your question and the records needed to answer it will be sent to $endpoint. BodyTMI cannot control what that service keeps.';
  @override
  String get send => 'Send';
  @override
  String get assistantAsk => 'Ask about your records';
  @override
  String assistantWaiting(String model) => 'Waiting for $model…';
  @override
  String assistantFrom(String model, String host) =>
      'From $model at $host, not from BodyTMI';
  @override
  String assistantLookups(int n) =>
      "${plural(n, '$n lookup', '$n lookups')} sent to the service";
  @override
  String get assistantLookupError => 'Returned an error to the service';
  @override
  String assistantCharacters(String n) => '$n characters';
  @override
  String get assistantSentContent => 'Sent to the service';
  @override
  String get assistantFailed => 'The service did not answer';
  @override
  String get assistantLimitReached =>
      'The service used all its lookups for this question and answered from what it had.';
  @override
  String get deleteConversation => 'Delete conversation';
  @override
  String get deleteConversationBody =>
      'It is deleted from this phone. What was already sent to the service stays there.';
  @override
  String get deleteAllConversations => 'Delete all conversations';
  @override
  String get sharePackTitle => 'Share a summary';
  @override
  String get sharePackHint =>
      'Make a summary of your records to paste into any AI service or app. Nothing is sent until you copy or share it.';
  @override
  String get packTopicLabel => 'Topic';
  @override
  String packTopic(String id) => switch (id) {
    'overview' => 'Overview',
    'body' => 'Body',
    'food' => 'Food and drink',
    'sleep' => 'Sleep',
    'training' => 'Training',
    'plans' => 'Plans and goals',
    _ => id,
  };
  @override
  String get packPeriod => 'Period';
  @override
  String packLastDays(int n) => 'Last $n days';
  @override
  String get packIncludeQuestion => 'Start with a suggested question';
  @override
  String get packCreate => 'Create summary';
  @override
  String get packNotice =>
      "Copying or sharing takes this text out of BodyTMI. What the receiving app or service does with it is outside BodyTMI's control. Read it through first.";
  @override
  String packCharacters(String n) => '$n characters';
  @override
  String packNotIncluded(int n) =>
      "${plural(n, '$n part', '$n parts')} could not be included; the summary says which.";
  @override
  String get packTooLarge =>
      'The summary is too large. Choose a shorter period.';
  @override
  String get copy => 'Copy';
  @override
  String get copiedText => 'Copied';
  @override
  String get shareAction => 'Share';
  @override
  String get packAnswerLanguage => '';
  @override
  String get assistantContextMode => 'The model cannot look things up';
  @override
  String get assistantContextModeHint =>
      'For models without tool calling: a summary of your records is sent with your question instead, and the service cannot ask for more.';
  @override
  String assistantSendBodyContext(String endpoint) =>
      'Your question and the summaries of your records you send with it go to $endpoint. BodyTMI cannot control what that service keeps.';
  @override
  String get contextNone => 'No summary with this question';
  @override
  String contextLine(String topics, int days) =>
      'With this question: $topics, last $days days';
  @override
  String get contextChooseTitle => 'Summary to send';
  @override
  String assistantSummariesSent(int n) =>
      "${plural(n, '$n summary', '$n summaries')} sent to the service";
  @override
  String assistantSummaryOf(String topic, String from, String until) =>
      'Summary: $topic, $from to $until';
  @override
  String get assistantDrafts => 'Let the service suggest goals and trials';
  @override
  String get assistantDraftsHint =>
      'Off unless you turn it on. A suggestion changes nothing until you accept it here; the service can also ask BodyTMI to review your diet plan, and any proposals from that wait in Diet plan. It can never change records, plans or targets itself.';
  @override
  String get suggestionsTitle => 'Suggestions';
  @override
  String get suggestionGoal => 'Suggested goal';
  @override
  String get suggestionTrial => 'Suggested trial';
  @override
  String suggestionFrom(String model, String host) =>
      'Suggested by $model at $host, not by BodyTMI';
  @override
  String get suggestionAccept => 'Accept';
  @override
  String get suggestionDecline => 'Decline';
  @override
  String get suggestionAccepted => 'Added. You find it under Goals & trials.';
  @override
  String suggestionBaseline(String from, String until) =>
      'Baseline $from to $until';
  @override
  String suggestionTrialPeriod(String from, String until) =>
      'Trial $from to $until';
  @override
  String suggestionFromDate(String from) => 'from $from';
  @override
  String suggestionToDate(String until) => 'to $until';
  @override
  String targetAtLeast(String v) => 'at least $v';
  @override
  String targetAtMost(String v) => 'at most $v';
  @override
  String targetWithin(String a, String b) => '$a to $b';
  @override
  String get stepBy => 'Weight goes up by';
  @override
  String get stepFixed => 'A fixed step';
  @override
  String get stepEquipment => "The equipment's next setting";
  @override
  String get stepEquipmentHelp =>
      'Uses the next weight the equipment chosen for the workout can load. The step above is used when no equipment is chosen.';
  @override
  String get equipmentMaximum => "Stop at the equipment's heaviest weight";
  @override
  String get equipmentMaximumHelp =>
      'The weight never goes above what the equipment used can load.';
  @override
  String equipmentSteps(String name, String step, String highest) =>
      '$name: smallest step $step, up to $highest';
  @override
  String stepNotLoadable(String step, String name, String smallest) =>
      '$step cannot be loaded on $name, whose smallest step is $smallest.';
  @override
  String get deloadField => 'Deload';
  @override
  String get noDeload => 'None (failed workouts are only counted)';
  @override
  String get newDeload => 'New deload';
  @override
  String get newDeloadEllipsis => 'New deload…';
  @override
  String get deloadNote =>
      'After this many failed workouts in a row on an exercise, its weight goes down and reps start over. You accept or decline it after the workout.';
  @override
  String deloadName(String after, String percent) =>
      'After $after failed workouts, $percent % lighter';
  @override
  String get deloadsTitle => 'Deloads';
  @override
  String get noDeloads => 'No deloads yet.';
  @override
  String get deloadsNote =>
      'A saved deload never changes, because workouts refer to it; a different one is a new deload.';
  @override
  String rangeName(String low, String high) =>
      '$low–$high reps, then more weight';
  @override
  String ruleRange(String low, String high) =>
      '$low–$high reps, then the weight goes up';
  @override
  String get rangeNote =>
      'Double progression: each workout, one more rep on every set. When every set reaches the top of the range, the weight goes up and reps start again at the bottom. How much the weight goes up, and any deload, is set on each exercise.';
  @override
  String progressionStepNote(String step) => '+$step';
  @override
  String get ladderDeloadHelp =>
      'On a level ladder a deload goes back to the level the rule names; the percentage is not used.';
  @override
  String deleteBlueprintProgramBody(int workouts, int rules) =>
      'This deletes the program together with what its blueprint created for it: $workouts workouts and $rules progression rules. Nothing was logged with them. The blueprint itself stays.';
  @override
  String allExercises(int n) => 'All exercises ($n)';
  @override
  String allWorkouts(int n) => 'All workouts ($n)';
  @override
  String get timedWithWeight => 'With a weight';
  @override
  String get timedWithWeightNote =>
      'For holds and carries with a weight, such as a suitcase carry.';
  @override
  String get timeAndWeight => 'Time & weight';
  @override
  String timeRangeName(String low, String high) =>
      '$low–$high s, then more weight';
  @override
  String ruleTimeRange(String low, String high, String step) =>
      '$low to $high, $step more each workout, then the weight goes up';
  @override
  String get timeRangeNote =>
      'Double progression on time: each workout, every set is held a little longer. When every set reaches the top of the range, the weight goes up and the time starts again at the bottom. How much the weight goes up, and any deload, is set on each exercise.';
  @override
  String get enterTimeRange => 'Enter a range in seconds, e.g. 30 to 60.';
  @override
  String get enterTimeStep =>
      'Enter how many seconds to add each workout, no more than the range is wide.';
  @override
  String get secondsFrom => 'From (seconds)';
  @override
  String get secondsTo => 'To (seconds)';
  @override
  String get secondsMore => 'Add each workout (seconds)';
  @override
  String targetAt(String time) => 'target $time';
  @override
  String targetReached(String time) => 'target $time reached';
  @override
  String topReached(String time) => 'top of the range, $time, reached';
  @override
  String get fixedTarget => 'Keep the target at the bottom';
  @override
  String get fixedTargetHelp =>
      'Any time from the bottom of the range counts; the target does not rise between workouts.';
  @override
  String fixedTimeName(String low, String high) =>
      'At least $low s; more weight at $high s';
  @override
  String ruleFixedTime(String low, String high) =>
      'At least $low each set; when every set reaches $high the weight goes up';
  @override
  String get fixedTimeNote =>
      'The target stays at the bottom of the range: holding every set at least that long is a good workout. When every set reaches the top of the range, the weight goes up. How much the weight goes up, and any deload, is set on each exercise.';
  @override
  String get addTime => 'Add time';
  @override
  String get setsHeading => 'Sets';
  @override
  String get setsField => 'Sets';
  @override
  String get upToOptional => 'Up to (optional)';
  @override
  String get repRangeHelp => 'For a range such as 6–9';
  @override
  String get timeRangeHelp => 'For a range such as 30–60';
  @override
  String get byRange => 'Add weight at the top of the range';
  @override
  String get byRepRangeHelp =>
      'One more rep on every set each workout. When every set reaches the top of the range, the weight goes up and reps start again at the bottom.';
  @override
  String get byTimeRangeHelp =>
      'When every set reaches the top of the range, the weight goes up and the time starts again at the bottom.';
  @override
  String get secondsMoreHelp =>
      '0 keeps the target at the bottom: any time from there up counts.';
  @override
  String get exerciseDetails => 'Details';
  @override
  String get exerciseDetailsNote =>
      'Equipment, setup note, tempo and other options';
  @override
  String get enterSets => 'Enter how many sets, 1 to 50.';
  @override
  String aimFor(String effort) => 'Aim for $effort';
  @override
  String percentOfFirst(String percent) => '$percent % of #1';
  @override
  String get effortColumn => 'Effort';
  @override
  String get restSecondsField => 'Rest (s)';
  @override
  String exerciseCount(int count) =>
      plural(count, '1 exercise', '$count exercises');
  @override
  String workoutDays(int count) =>
      plural(count, '1 workout', '$count workouts');
  @override
  String copyOf(String name) => '$name copy';
  @override
  String get workoutSavedPlain => 'Workout saved';
  @override
  String get workoutChangedSince => 'The workout has changed since';
  @override
  String get dayWithNewWorkout => 'New workout';
  @override
  String get backoffSets => 'Back-off sets';
  @override
  String get backoffSetsField => 'Back-off sets';
  @override
  String get backoffSetsHelp =>
      'Optional. Lighter sets after the ones above, at a share of their weight.';
  @override
  String get backoffPercent => 'Of the first set';
  @override
  String get enterBackoffSets => 'Enter how many back-off sets, 1 to 20.';
  @override
  String get enterBackoffPercent =>
      'Enter the back-off weight as a percentage above 0 (at most 200).';
  @override
  String get howMany => 'How many';
  @override
  String get backoffRestHelp => 'Empty: same as above';
  @override
  String plusBackoff(int count) => '+ $count back-off';
  @override
  String get noLibraryMatches =>
      'Nothing in the library by that name. Try fewer or shorter words, or '
      'add it as a new exercise.';
  @override
  String get nothingToDecide =>
      'Nothing to decide: the targets stay as they are.';

  // Reminders per item (measure_reminder.dart).
  @override
  String logItem(String item) => 'Log $item';
  @override
  String remindMe(String item) => 'Remind me: $item';
  @override
  String get remindMeToMeasure => 'Remind me to measure this:';
  @override
  String get stopReminding => 'Stop reminding me';
  @override
  String get skipThisTime => 'Skip this time';
  @override
  String get routineSkipped => 'skipped';
  @override
  String dueSince(String date) => 'due since $date';
  @override
  String get dueNow => 'due today';
  @override
  String nextOn(String date) => 'next $date';
  @override
  String get dueMeasurements => 'Time to measure';
  @override
  String get changeSchedule => 'Change days and time';
  @override
  String get measurement => 'Measurement';
  @override
  String get whatToMeasure => 'What to measure';
  @override
  String get chooseWhatToMeasure => 'Choose what to measure.';
  @override
  String get onDays => 'On chosen days';
  @override
  String get everyNWeeks => 'Every few weeks';
  @override
  String get everyNMonths => 'Every few months';
  @override
  String get weeksBetween => 'Weeks between';
  @override
  String get monthsBetween => 'Months between';
  @override
  String get intervalHelp =>
      'Counted from the last time you logged or skipped it.';
  @override
  String get intervalDayHelp => 'Optional: the weekday nearest to that date.';
  @override
  String get enterInterval => 'Enter a whole number from 1 to 52.';
  @override
  String get chooseADay => 'Choose at least one day.';
  @override
  String get staysDueNote => 'Stays due until you log it or skip it.';
  @override
  String get lapsesNote =>
      'A missed day is let go; the next one comes as usual.';
  @override
  String get everyDay => 'Every day';
  @override
  String everyWeekday(int day) => '${weekdays[day - 1]}s';
  @override
  String weekdayShort(int day) => weekdays[day - 1].substring(0, 3);
  @override
  String everyInterval(int count, String unit) => unit == 'week'
      ? plural(count, 'Every week', 'Every $count weeks')
      : plural(count, 'Every month', 'Every $count months');

  @override
  String get stop => 'Stop';
  @override
  String get audioChannel => 'Audio playback';
  @override
  String get trackKeepsPlaying =>
      'You can turn the screen off; the audio and the timer go on.';
  @override
  String get fallAsleep => 'Fall asleep';
  @override
  String get fallAsleepNote =>
      'Music, rain, a story, yoga nidra: your own audio. It plays on with the screen off, and nothing rings when it ends.';
  @override
  String get sleepTimer => 'Stop after';
  @override
  String get wholeTrack => 'Whole file';
  @override
  String get wholeTrackNote => 'Plays once, to the end.';
  @override
  String get sleepTimerNote =>
      'Repeats if the file is shorter, and fades out at the end.';
  @override
  String get removeSleepTrackBody =>
      'Only the link is removed; the file and the nights it was played stay.';
  @override
  String get audioCannotPlay => "Couldn't play the audio.";
  @override
  String audioStopsIn(String time) => 'Stops in $time';
  @override
  String audioPlayedAt(String title, String when) => 'Played $when: $title';

  @override
  String audioThatNight(String title) => 'Audio at bedtime: $title';

  @override
  String get deepRest => 'Deep rest';
  @override
  String get deepRestNote =>
      'NSDR, yoga nidra: rest lying down while awake, with a recording or for a set time. Something to try; it does not replace sleep and is not counted as sleep.';
  @override
  String get addDeepRest => 'Add deep rest';
  @override
  String get deepRestInPractices => 'Resting while awake? Deep rest';
  @override
  String get sessionSettings => 'Bells, ratings and saving';
  @override
  String get askCalmSleepy => 'Ask how calm and sleepy you are';
  @override
  String get never => 'Never';
  @override
  String get ratingAfter => 'After';
  @override
  String get ratingBeforeAfter => 'Before and after';
  @override
  String get ratingCalm => 'Calm';
  @override
  String get ratingSleepy => 'Sleepy';
  @override
  String get saveWhenDone => 'Save by itself';
  @override
  String get saveWhenDoneNote =>
      'When the time is up or the recording ends. Ending early still asks.';
  @override
  String get savedByItself => 'Saved. Ratings are optional.';

  @override
  String get dayTimers => 'Day timers';
  @override
  String get dayTimer => 'Day timer';
  @override
  String get dayTimersHint => 'sit and stand, breaks, lunch';
  @override
  String get dayTimersNote =>
      'Timers through the day, one after another, with a chime at each change. They keep time while the app is closed.';
  @override
  String get addDayTimer => 'Add a day timer';
  @override
  String get workDay => 'Work day';
  @override
  String get startFromWorkDay => 'Start from a work day example';
  @override
  String get startEmpty => 'Start empty';
  @override
  String get timerSit => 'Sit';
  @override
  String get timerStand => 'Stand';
  @override
  String get timerLunch => 'Lunch';
  @override
  String get timerMorning => 'Morning';
  @override
  String get timerAfternoon => 'Afternoon';
  @override
  String get timerLabel => 'Timer';
  @override
  String get circuit => 'Circuit';
  @override
  String get wholeDay => 'Whole day';
  @override
  String get putInCircuit => 'Put in a circuit';
  @override
  String get noChime => 'no chime';
  @override
  String get chimeAtEnd => 'Chime at the end';
  @override
  String get endsByRounds => 'Rounds';
  @override
  String get endsByTime => 'Time';
  @override
  String get endsByRoundsNote =>
      'Repeats this many times. Skipping a timer ends it earlier.';
  @override
  String get endsByTimeNote =>
      'Repeats until this much time has passed, then stops at once, even in the middle of a timer.';
  @override
  String get roundsCount => 'Number of rounds';
  @override
  String get emptyCircuitNote =>
      'Add a timer to every circuit to see the times.';
  @override
  String get cutShort => 'cut short';
  @override
  String get pausedLabel => 'Paused';
  @override
  String get mutedLabel => 'Muted';
  @override
  String get mute => 'Mute';
  @override
  String get unmute => 'Unmute';
  @override
  String get skipTimer => 'Skip';
  @override
  String get postponeFive => '+5 min';
  @override
  String get skipCircuit => 'Skip this circuit';
  @override
  String get pausedTimesNote => 'Times if you resume now:';
  @override
  String get deleteStartedDay => 'Delete this day?';
  @override
  String get deleteStartedDayBody =>
      'Only this start is removed; the day timer stays. If it is running, it stops.';
  @override
  String get deleteWithRuns => 'Delete with its days';
  @override
  String get chimesNeedPermission =>
      'Started, but notifications are off for BodyTMI, so there are no chimes. Turn them on in the phone settings.';
  @override
  String get dayTimerSilentChannel => 'Day timer, silent';
  @override
  String dayTimerChannel(String sound) => 'Day timer: $sound';
  @override
  String untilTime(String time) => 'until $time';
  @override
  String thenNext(String name) => 'then $name';
  @override
  String dayTimerFinished(String name) => '$name is over';
  @override
  String skipRestOf(String name) => 'Skip rest of $name';
  @override
  String showAllCount(int count) => 'Show all $count';
  @override
  String dayEndsAt(String time) => 'Ends at $time';
  @override
  String startingAt(String time) => 'From $time';
  @override
  String startedDays(int count) => 'Started days ($count)';
  @override
  String dayTimerHasRuns(int count) =>
      'It was started $count times. Archive it to hide it and keep those days, or delete it with them.';
  @override
  String timesRounds(int count) => '× $count';
  @override
  String forLength(String length) => 'for $length';

  @override
  String get remindMeOfThis => 'Remind me';
  @override
  String get atAClockTime => 'At a time';
  @override
  String get beforeAnchor => 'Before';
  @override
  String get afterAnchor => 'After';
  @override
  String anchorName(String anchor) => switch (anchor) {
    'wake' => 'Waking',
    'bedtime' => 'Bedtime',
    'sunrise' => 'Sunrise',
    _ => 'Sunset',
  };
  @override
  String relativeTime(String anchor, int minutes) {
    final name = anchorName(anchor).toLowerCase();
    if (minutes == 0) return 'At $name';
    return '${_span(minutes.abs())} ${minutes < 0 ? 'before' : 'after'} $name';
  }

  static String _span(int minutes) =>
      minutes % 60 == 0 ? '${minutes ~/ 60} h' : '$minutes min';
  @override
  String anchorSource(String clock, String anchor, String time, String basis) =>
      'Today $clock. ${anchorName(anchor)} is $time, ${switch (basis) {
        'actual' => 'as logged',
        'planned' => 'from your sleep schedule',
        'usual' => 'your usual time the last four weeks',
        _ => 'at your location; it moves with the seasons',
      }}.';
  @override
  String anchorMissing(String anchor) => switch (anchor) {
    'wake' || 'bedtime' => 'No time known yet, so there is no reminder. Set a sleep schedule under Sleep, or log five nights.',
    _ => 'No time today. Set your location under About you; far north the sun may not rise or set.',
  };

  @override
  String addTo(String meal) => 'Add to $meal';
  @override
  String usuallyAt(String meal) => 'Usual for ${meal.toLowerCase()}';
  @override
  String get otherRecentFoods => 'Other foods you log';
  @override
  String get allYourFoods => 'All your foods';
  @override
  String sameAs(String meal, String day) => '$meal like $day';
  @override
  String logUsual(String food, String amount) => 'Log $food, $amount';
  @override
  String unlog(String food) => 'Remove $food again';
  @override
  String get alreadyLogged => 'Logged';
  @override
  String mealSoFar(String meal, int count, String kcal) =>
      '$meal: ${items(count)} · $kcal kcal';
  @override
  String mealEmptySoFar(String meal) => '$meal: nothing logged yet';
  @override
  String removedEntry(String name) => '$name removed';
  @override
  String get newPortion => 'New portion';
  @override
  String get portionNameLabel => 'Portion';
  @override
  List<String> get commonPortions => const [
    'dl',
    'cup',
    'tbsp',
    'tsp',
    'piece',
    'slice',
  ];
  @override
  String get newPortionHint =>
      'What one of it weighs. It is saved with the food for next time.';
}
