import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:material_ui/material_ui.dart';

import 'strings_en.dart';
import 'strings_sv.dart';

export 'strings_en.dart';
export 'strings_sv.dart';

/// The app's user-interface text. Every member is abstract, so each
/// language must supply all of them (a missing Swedish string is a compile
/// error). Domain identifiers, user-entered names and command error
/// messages are never translated here.
///
/// Group members by screen, in the same order in every language file.
abstract class S {
  const S();

  /// The ambient strings; English when no catalog is installed (widget
  /// tests that pump a bare [MaterialApp]).
  static S of(BuildContext context) =>
      Localizations.of<S>(context, S) ?? const StringsEn();

  static const supportedLocales = [Locale('en'), Locale('sv')];

  static const LocalizationsDelegate<S> delegate = _Delegate();

  /// The Flutter delegates for every supported language: ours, then
  /// Material, Cupertino and Widgets (date pickers, text selection, ...).
  static const delegates = <LocalizationsDelegate<dynamic>>[
    delegate,
    ...GlobalMaterialLocalizations.delegates,
  ];

  // Shared words.
  String get cancel;
  String get save;
  String get replace;
  String get delete;
  String get close;
  String get show;
  String get hide;

  // Dates (format.dart).
  /// Monday first.
  List<String> get weekdays;
  List<String> get months;
  List<String> get monthsShort;

  // Shell (app.dart).
  String get tabToday;
  String get tabTrain;
  String get tabFood;
  String get tabBody;
  String get tabMore;
  String get quickAdd;
  String get addFood;

  // Today (today.dart).
  String get byArea;
  String get byTime;
  String get bodyMassTrend;
  String kgPerWeek(String signedValue);
  String get noWeighInsYet;
  String weighed(String mass);
  String get notWeighedToday;
  String get foodBudget;
  String get planDay;
  String get nextWorkout;
  String get noActiveProgram;
  String inProgress(String program);
  String resumeWorkout(String label);
  String startWorkout(String label);
  String get routines;
  String get noRoutines;
  String get lastNight;
  String get noSleepLastNight;
  String sleepQuality(Object quality);
  String slept(String duration);
  String woke(String time);
  String get bodyMassLower;
  String meal(String id);
  String get quickEntry;
  String steps(String count);
  String get practice;
  String practiceStatus(String status);
  String get routineLower;
  String get nothingToday;
  String get anyTimeToday;
  String get now;
  String get kcalEaten;
  String get kcalOver;
  String get kcalLeft;
  String ofTotal(String total);
  String get protein;
  String get carbs;
  String get fat;
  String get nothingLoggedToday;
  String get partialDay;
  String get routineDone;
  String get routineAnyTime;
  String routineDue(String clock);

  // More (more.dart).
  String get areas;
  String get areaSleep;
  String get areaSleepHint;
  String get areaJournal;
  String get areaJournalHint;
  String get areaPractices;
  String get areaPracticesHint;
  String get areaGoals;
  String get areaGoalsHint;
  String get areaDietPlan;
  String get areaDietPlanHint;
  String get setupAndData;
  String get aboutYou;
  String get aboutYouHint;
  String get gymsAndEquipment;
  String get gymsAndEquipmentHint;
  String get healthConnectSteps;
  String get healthConnectStepsHint;
  String get importCsv;
  String get importCsvHint;
  String get profile;
  String get replaceWithDemo;
  String get replaceWithDemoTitle;
  String get replaceWithDemoBody;
  String get language;
  String get languagePhone;

  // Lock (more.dart, unlock.dart).
  String get lock;
  String get noLock;
  String get noLockHint;
  String get deviceUnlock;
  String get deviceUnlockHint;
  String get passphrase;
  String get passphraseHint;
  String get changePassphrase;
  String get lockAgainAfter;
  String get immediately;
  String get lockEncryptionNote;
  String get useDeviceUnlockTitle;
  String get useDeviceUnlockBody;
  String get useDeviceUnlock;
  String get removeLockTitle;
  String get removeLockBody;
  String get removeLock;
  String get lockRemoved;
  String get lockedWithDevice;
  String get lockedWithPassphrase;
  String get passphraseTooShort;
  String get passphrasesDiffer;
  String get setPassphrase;
  String get repeatPassphrase;
  String get passphraseWarning;
  String get lockAction;
  String get appLocked;
  String get unlock;
  String get enterPassphraseInstead;
  String get unlockWithPassphrase;
  String get noDeviceKey;

  // Shared training words (session.dart, history.dart, ...).
  String get or;
  String metric(String id);
  String reps(String count);
  String sets(int count);
  String setsOf(int done, int total);
  String role(String role);
  String setStatus(String status);
  String get imported;
  String get importedWorkout;
  String importedFrom(String namespace);
  String importedSeries(String namespace);
  String setNumber(Object ordinal);

  // Train tab (train.dart).
  String get startProgram;
  String get startAnotherProgram;
  String get resumeThisWorkout;
  String get startThisWorkout;
  String get history;
  String get noFinishedWorkouts;
  String importedSets(int sets, String namespace);

  // Session (session.dart).
  String get finished;
  String get inProgressPlain;
  String inProgressElapsed(String elapsed);
  String get timesUp;
  String get timesUpBody;
  String get enterResult;
  String get asPlanned;
  String reviewOf(String title);
  String get noEquipmentRecorded;
  String setRolePrefix(String role);
  String setOf(String title, String label);
  String platesNote(String plates);
  String onInstance(String name);
  String missingNote(String plates);
  String nearestAvailable(String settings);
  String get rest;
  String get continueWhenReady;
  String get continueAction;
  String get restReady;
  String restLeft(String time);
  String get pausedLower;
  String get resumeRest;
  String get skipRest;
  String get reviewTheSet;
  String get review;
  String get getReady;
  String get effort;
  String get timing;
  String get pause;
  String get resume;
  String get allSetsLogged;
  String setsToGo(int count);
  String get startTimer;
  String get finishWorkoutTitle;
  String get everySetLogged;
  String unloggedSkipped(int count);
  String get keepGoing;
  String get finish;
  String get doneAsPlanned;
  String get enterWhatYouDid;
  String get correctResult;
  String get noNumericMetrics;
  String enterMetricOrSkip(String metric);
  String notANumber(String label);
  String get recordPlates;
  String get plates;
  String get missingPlates;
  String get otherEquipment;
  String get skipSet;
  String get logSet;

  // Progression review (progression_review.dart).
  String get progression;
  String outcome(String id);
  String decisionStatus(String status);
  String get targetsStay;
  String nextTargets(String sets);
  String get editedAfterProposal;
  String get proposeAgain;
  String get decline;
  String get accept;

  // Gym at start (gym_start.dart).
  String get whereTraining;
  String get noGym;
  String get noGymNote;
  String get useGymByDefault;
  String get chooseEquipmentNote;
  String get preferredSuffix;
  String get noneAtGym;
  String get trainWithout;
  String get withoutEquipment;
  String get undo;
  String get pillChoose;
  String get pillMissing;

  // Plates and equipment per set (set_equipment.dart).
  String get barOnly;
  String get eachSide;
  String loadPlates(String plates);
  String notLoadableExactly(String totals);
  String notEnoughPlates(String totals);
  String get belowBar;
  String platesOn(String name);
  String get platesEachSide;
  String get platesLoaded;
  String fewer(String mass);
  String more(String mass);
  String total(String mass);
  String loggedDiffers(String mass);
  String get clear;
  String missingPlatesOn(String name);
  String get missingPlatesNote;
  String ofCount(Object count);
  String fewerMissing(String mass);
  String moreMissing(String mass);
  String get alsoRemainingSets;
  String get otherEquipmentNote;
  String get noOtherEquipment;
  String get notAtGym;
  String get backToSessionEquipment;

  // Starting programs (program_start.dart).
  String get yourPrograms;
  String get noProgramsYet;
  String revision(Object number);
  String get start;
  String get blueprints;
  String get starterCatalogNote;
  String get addStarterCatalog;
  String programStarted(String name);
  String get startOverWhenEnds;
  String get usualGym;
  String get none;
  String enterField(String label);
  String wholeNumber(String label);
  String chooseField(String label);
  String get required;
  String setInCli(String label);
  String source(String source);
  String get yourChoices;
  String get choicesNote;
  String get createProgram;
  String get createProgramNote;

  // Progress and records (history.dart).
  String get progress;
  String get progressEmpty;
  String get records;
  String get noRecords;
  String get recordsNote;
  String bestAt(String held);
  String get best;
  String get oneWorkoutSoFar;

  // Food tab (food.dart).
  String items(int count);
  String copyMeal(String meal);
  String pasteIntoMeal(String meal);
  String get pasteInto;
  String get paste;
  String pasted(int count, String meal);
  String get previousDay;
  String get nextDay;
  String get myFoods;
  String get totals;
  String diaryStatus(String status);
  String copied(String what);
  String get pasteHint;
  String get forgetCopied;
  String get nothingLogged;
  String copyOrPaste(String meal);

  // Quick entry and food logging (quick_entry.dart, diary_edit.dart).
  String get weighIn;
  String get quickKcal;
  String get day;
  String get weight;
  String get time;
  String get enterWeight;
  String get weighInSaved;
  String get healthMassNote;
  String get add;
  String get enterEnergy;
  String get addedToDiary;
  String get energy;
  String get macroHint;
  String nutrient(String id);
  String get carbsShort;
  String addFoodOn(String day);
  String get readLabel;
  String get lookUpBarcode;
  String get searchFoods;
  String get typeTwoLetters;
  String get noMatches;
  String get yourFood;
  String get yourRecipeLower;
  String get yourFoodLower;
  bool get showEnglishFoodNames;
  String get datasetCredit;
  String batchPortion(Object count);
  String get wholeRecipe;
  String get enterAmount;
  String foodAdded(String name);
  String get amount;
  String get portions;
  String get entryUpdated;
  String get deleteEntryTitle;
  String removedFromDiary(String name);
  String get entryDeleted;
  String get entryChangedElsewhere;
  String get deleteEntry;

  // My foods and recipes (my_foods.dart).
  String get importSharedRecipe;
  String get recipes;
  String get foods;
  String get noRecipesYet;
  String get noFoodsYet;
  String revisionLower(Object number);
  String foodSource(String kind);
  String get food;
  String get foodHint;
  String get foodFromPhoto;
  String get foodFromPhotoHint;
  String get recipe;
  String get recipeHint;
  String get fileTooLarge;
  String get notASharedRecipe;
  String get openRecipesHere;
  String get importSharedRecipeTitle;
  String importNew(String names);
  String importUnchanged(String names);
  String importChanged(String names);
  String importConflict(String names);
  String get import;
  String get importedIntoMyFoods;
  String get nameFood;
  String get enterAtLeastEnergy;
  String get portionNeedsAmount;
  String get reviewFood;
  String get newFood;
  String get name;
  String get per100g;
  String get per100ml;
  String get valuesPer100g;
  String get valuesPer100ml;
  String fromOpenFoodFacts(String url, String notes);
  String get asPrinted;
  String get removePortion;
  String get addPortion;
  String get newRevisionNote;
  String savedName(String name);
  String get nameRecipe;
  String get addOneIngredient;
  String howMuchGoesIn(String name);
  String get batchNeeds;
  String get portionNeedsWeight;
  String get savedRecipeFile;
  String get newRecipe;
  String get shareRecipe;
  String get saveRecipeFile;
  String get ingredients;
  String get count;
  String get removeIngredient;
  String get addIngredient;
  String get batchOptional;
  String get batchNote;
  String get cookedWeight;
  String get namedPortionsOptional;
  String get namedPortionsNote;
  String get nutrition;
  String wholeNutrition(String text);
  String portionNutrition(String text);
  String get nutritionNote;
  String get partialSuffix;
  String get unknown;
  String get typeTwoLettersDatabase;
  String get openFoodFactsUnreachable;
  String get barcodeDigits;
  String get barcode;
  String get scanWithCamera;
  String get barcodePrivacy;
  String get lookUp;
  String get scanBarcode;
  String get cameraDenied;
  String get cameraFailed;
  String get pointCamera;

  // Label photos (label_photo.dart).
  String get takePhoto;
  String get takePhotoHint;
  String get choosePicture;
  String get choosePictureHint;
  String get noTableFound;
  String labelCheck(String id);
  String get readFromPhoto;
  String get labelMismatch;
  String get labelConsistent;
  String get labelNoBasis;
  String labelMissing(String nutrients);

  // Food additions.
  String get portion;

  // Nutrient names inside a sentence.
  String nutrientInText(String id);

  // Body (body.dart, body_detail.dart).
  String bodyFatSource(String id);
  String get mass;
  String get trendHealth;
  String get weighInForTrend;
  String weighInDays(int count);
  String get composition;
  String get bodyFat;
  String get fatFreeMass;
  String get waistToHeight;
  String get stepsLast7;
  String get noStepsYet;
  String get unavailable;
  String stepsTotal(String total);
  String get heartRate;
  String get dailyLowest4Weeks;
  String heartSummary(String day, String low, String mean, String high);
  String get bodyFatFrom;
  String get weeks4;
  String get weeks12;
  String get year1;
  String get stepsTitle;
  String get perDay;
  String get dailyAveragePerWeek;
  String get noStepsInPeriod;
  String get stepsADay;
  String stepsAverageNote(int known, int days);
  String mostOn(String count, String day);
  String get recentDays;
  String get dailyLowest;
  String get noHeartRateInPeriod;
  String get bpmOnAverage;
  String heartAverageNote(int days, String lowest);
  String get heartChartNote;
  String get lowest;
  String get meanLower;
  String get highest;
  String get noDaysYet;

  // Sleep (sleep.dart).
  String get logSleep;
  String get last14Nights;
  String planTimes(String sleep, String wake);
  String get averages4Weeks;
  String nightsOf(Object logged, Object total);
  String get noNights4Weeks;
  String get asleepToAwake;
  String get fellAsleep;
  String get wokeUp;
  String get midpoint;
  String get quality;
  String get regularity;
  String get markDaysBelow;
  String get nights;
  String get noSleep2Weeks;
  String get napPrefix;
  String get daylightToday;
  String get setLocation;
  String get change;
  String get setLocationHint;
  String get sunriseSunset;
  String get civilTwilight;
  String get sunAbove;
  String get enterLocation;
  String get location;
  String get locationNote;
  String get schedule;
  String get set;
  String get noSchedule;
  String get sleepToWake;
  String get plannedSleepTime;
  String get plannedWakeTime;
  String scheduleFromToday(String sleep, String wake);
  String get deleteSleepTitle;
  String get sleepDeleted;
  String get nap;
  String get night;
  String get sleepUpdated;
  String get sleepSaved;
  String get completeDays;
  String get completeDaysNote;
  String markDaysBothNights(int count);

  // Journal (journal.dart).
  String journalMeasure(String id);
  (String, String) journalAnchors(String id);
  String painChoice(String id);
  String get last14Days;
  String get dailyMean010;
  String get logTwoDays;
  String get entries;
  String get nothingInJournal;
  String illnessUntil(String name, String day);
  String get savedToJournal;
  String get rightNow;
  String get notSet;
  String get chooseRating;
  String get nameSite;
  String get nameIt;
  String get endAfterStart;
  String get where;
  String get what;
  String get painHint;
  String get illnessHint;
  String get symptomHint;
  String get howBad;
  String get rating;
  String get side;
  String get howMuchLimits;
  String get started;
  String get ended;
  String get stillIll;

  // Practices (practice.dart).
  String practicePhase(String id);
  String practiceKind(String id);
  String boxBreathingName(Object seconds);
  String get inProgressTitle;
  String get boxBreathing;
  String get boxBreathingNote;
  String get addBoxBreathing;
  String get recentSessions;
  String get noPracticeSessions;
  String get openEnded;
  String get logWithoutTimer;
  String get changeTiming;
  String get beforeYouStart;
  String get minutesEndingNow;
  String get log;
  String get low;
  String get high;
  String get abandonTitle;
  String get nothingRecorded;
  String get abandon;
  String get interrupted;
  String get interruptedNote;
  String get recover;
  String get done;
  String soFar(String time);
  String left(String time);
  String get notesOptional;
  String saveTime(String time);
  String get endNow;
  String secondsPerSide(int seconds);
  String get boxSetupNote;

  // Goals, routines, trials and reviews (goals.dart).
  String metricPreset(String id);
  String metricUnit(String unit);
  String aggregate(String id);
  String goalStatus(String id);
  String trialDecision(String id);
  String get addGoal;
  String get addRoutine;
  String get addTrial;
  String get addReview;
  String get goals;
  String get trials;
  String get reviews;
  String get noReviewsYet;
  String get fromDietPlan;
  String get planTarget;
  String get noGoalsYet;
  String fromDate(String day);
  String daysMetOf(Object met, Object known, Object days);
  String noDataKnown(Object known);
  String nowOver(String value, Object known);
  String get noRoutinesYet;
  String get routinesNote;
  String routinePractice(String id);
  String routineActivity(String category);
  String routineLog(String measure);
  String get tickWhenDone;
  String get noTrialsYet;
  String get trial;
  String concluded(String decision);
  String trialPeriods(String action, String baseline, String trial);
  String noDataDays(Object known, Object days);
  String meanDays(String mean, Object known, Object days);
  String baselineToTrial(String baseline, String trial);
  String difference(String value);
  String get concludeEllipsis;
  String get chooseDecision;
  String get concludeTrial;
  String get conclude;
  String get goalNeedsNameTarget;
  String get goalAdded;
  String get goalUpdated;
  String get goal;
  String get newGoal;
  String get goalNameHint;
  String get measure;
  String get judgedBy;
  String get atLeast;
  String get atMost;
  String get target;
  String get from;
  String get nameRoutine;
  String get namePracticeId;
  String get nameActivityCategory;
  String get minutesWholeNumber;
  String get routineAdded;
  String get newRoutine;
  String get routineNameHint;
  String get tick;
  String get activity;
  String get practiceId;
  String get activityCategory;
  String get relativeToWaking;
  String get minutesAfterWaking;
  String get dueAt;
  String get writeQuestion;
  String get chooseMeasureToCompare;
  String get baselineBeforeTrial;
  String get trialAdded;
  String get newTrial;
  String get question;
  String get questionHint;
  String get whatYouChange;
  String get whatYouChangeHint;
  String get baselineFrom;
  String get trialFrom;
  String get trialUntil;
  String get compare;
  String get trialNote;
  String get editReview;
  String daysCount(int count);
  String noDataOnDays(Object days);
  String meanValue(String value);
  String daysKnown(Object known, Object days);
  String get nameReview;
  String get chooseMeasure;
  String get reviewAdded;
  String get reviewUpdated;
  String get newReview;
  String get reviewNoun;
  String get reviewNameHint;
  String get measures;
  String alsoKept(String names);
  String get notificationsDenied;
  String remindersScheduled(int count);
  String get remindRoutines;
  String get remindNote;

  // Diet plan (diet_plan.dart).
  String programmeField(String key, String english);
  String programmeChoice(String value);
  (String, String) bwpWork(String id, (String, String) english);
  (String, String) bwpLeisure(String id, (String, String) english);
  String get noGoalsLower;
  String get yourOwnCycle;
  String get startAPlan;
  String get maintenanceEnergy;
  String get chooseMethod;
  String get kcalADay;
  String get chooseMethodHint;
  String get notAvailable;
  String get plan;
  String category(Object number);
  String since(String day);
  String planTargetLine(String measure, String relation, String value);
  String get massLower;
  String get bodyFatLower;
  String get setTarget;
  String get endPlanTitle;
  String get endPlan;
  String get dietRun;
  String ownCycle(String id);
  String endBeforeProgramme(String since);
  String get endRunTitle;
  String get endRun;
  String get endsAfterToday;
  String get end;
  String trendFinding(
    String from,
    String to,
    String period,
    String lost,
    String planned,
  );
  String targetFinding(String status);
  String proposedChanges(int count);
  String proposed(String kind);
  String get acceptFromToday;
  String get next7Days;
  String get noDayType;
  String activityTimes(Object pal);
  String adjusted(Object value);
  String enteredKcal(Object value);
  String get enterMaintenance;
  String get enterActivityFactor;
  String get methodSaved;
  String get enter;
  String get activityFactor13;
  String get estimateFromWork;
  String get mifflinNote;
  String get katchNote;
  String get appliesFromToday;
  String get enterValue;
  String get planTargetReviewNote;
  String fieldWholeNumber(String label);
  String get planStarted;
  String dietRunOpen(String id);
  String dietCategoryNow(Object category);
  String get startDate;
  String get preview;
  String get notReady;
  String get inputsMissing;
  String get dayTypes;
  String get estimate;
  String simulationLine(Object days, String mass, String fat, String lean);
  String get noSimulation;
  String fatPerWeek(String label, String lb);
  String get also;
  String get usePlanSteps;
  String pauseRun(String id);
  String get training;
  String get startPlan;
  String get activityFactor;
  String get bwpNote;
  String get atWorkOrSchool;
  String get inLeisure;
  String get use;

  // Gyms and equipment (gyms.dart).
  String get oneSide;
  String rangeSettings(String from, String to, String step);
  String tickSettings(int count, String unit);
  String get noLoadSettings;
  String get noGymsYet;
  String get editGym;
  String get noEquipmentHere;
  String get preferred;
  String get setupNote;
  String get gym;
  String get equipment;
  String get equipmentHint;
  String get nameGym;
  String get gymAdded;
  String get gymUpdated;
  String get newGym;
  String get gymNameHint;
  String get nameKind;
  String get enterTare;
  String get plateNeedsMassCount;
  String get addOnePlate;
  String get enterSelector;
  String get equipmentAdded;
  String get equipmentUpdated;
  String get newEquipment;
  String get kind;
  String get newKind;
  String get kindOfEquipment;
  String get kindHint;
  String get interchangeable;
  String get interchangeableNote;
  String get nameOptional;
  String get nameOptionalHint;
  String get settings;
  String get neither;
  String get bar;
  String get handle;
  String get loadedTwoSides;
  String get matchingPairs;
  String get platesTotalCount;
  String get plate;
  String get removePlate;
  String get addPlate;
  String keepsTicks(int count);
  String get lightestSetting;
  String get numberOfSettings;
  String get numberOfSettingsHelp;
  String get step;
  String get selectorNote;
  String get enterTargetLoad;
  String get edit;
  String get preferredHere;
  String get preferThisHere;
  String get plateCalculator;
  String get totalLoad;
  String tareNoun(String kind);
  String includingTare(String mass, String noun);
  String get noTareCounted;
  String loadArithmetic(
    String total,
    String? tare,
    String noun,
    String plates,
    String? perSide,
  );
  String get calculate;
  String exactly(String mass);
  String notPossibleNearest(String mass);
  String notEnoughFor(String mass);
  String belowTare(String mass, String tare);
  String get lowerSuffix;
  String get higherSuffix;
  String loadLine(String plates);
  String eachSideLine(String plates);
  String sideLine(Object side, String plates);
  String get noPlates;
  String get chooseExercise;
  String get writeNote;
  String get setupNoteRemoved;
  String get setupNoteSaved;
  String setupNoteAt(String gym);
  String get noExercisesYet;
  String get exercise;
  String get note;
  String get noteHint;
  String get noteShownNote;
  String get removeNote;

  // Gyms additions.
  String atGym(String name);

  // Gyms additions 2.
  String get interchangeableSuffix;

  // CSV import (csv_import.dart).
  String column(int number);
  String get oneDateColumn;
  String get atMostOneTime;
  String get oneColumnToImport;
  String get enterTimeZone;
  String get nameImport;
  String missingColumns(String columns);
  String deleteNamed(String name);
  String get mappingDeleteNote;
  String deletedMapping(String name);
  String get file;
  String get csvFileNote;
  String get savedMapping;
  String get deleteSavedMapping;
  String get chooseCsvFileButton;
  String rows(int count);
  String get format;
  String get separator;
  String get tab;
  String get decimalMark;
  String get headerRow;
  String get dateFormat;
  String get importName;
  String get columns;
  String get timeForEveryRow;
  String get bodyMassNeedsTime;
  String get timeZone;
  String csvCounts(Object ok, Object blank, int errors);
  String planCounts(Object fresh, Object same, int changed, int conflicts);
  String rowError(Object row, Object reason);
  String moreRows(int count);
  String get skipErrorRows;
  String updateChanged(int count);
  String get saveMapping;
  String get updateMapping;
  String get importAs;
  String get ignore;
  String get date;
  String get timeOfDay;
  String get unit;

  // CSV additions.
  String csvImported(Object fresh, Object changed, Object same);
  String savedMappingNamed(String name);

  // About you (profile_facts.dart) and the globe (globe.dart).
  String get birthDate;
  String get heightStepNumbers;
  String get locationNeedsAll;
  String get saved;
  String get aboutYouNote;
  String get sex;
  String get female;
  String get male;
  String get notGiven;
  String get chooseBirthDate;
  String ageYears(Object age);
  String get body;
  String get height;
  String heightRecorded(String day);
  String get stepLengthOptional;
  String get locationHint;
  String get latitude;
  String get longitude;
  String get pickOnGlobe;
  String get timeZoneHint;
  String get pickLocation;
  String get tapWhereYouLive;
  String get globeHelp;
  String get north;
  String get south;
  String get east;
  String get west;

  // Backup (backup.dart), Health Connect, reminders and the lock prompt.
  String get backupAndExport;
  String get backupNote;
  String get exportEllipsis;
  String get restoreFromExport;
  String fileError(String message);
  String exportSaved(bool encrypted, int kb);
  String get fileTooLargeExport;
  String get notAnExport;
  String get restored;
  String get replaceProfileTitle;
  String get replaceProfileBody;
  String get exportEmpty;
  String exportHolds(String counts);
  String get export;
  String get encryptWithPassphrase;
  String get exportPassphraseNote;
  String get plainExportNote;
  String get encryptedExport;
  String get exportPassphrase;
  String get open;
  String get healthConnectDenied;
  String get healthConnectNoSteps;
  String get upToDate;
  String importedStepDays(int count);
  String get healthConnectNote;
  String get healthConnectUnavailable;
  String get connectHealthConnect;
  String get importLast30;
  String get noStepsRecorded;
  String get reminderChannel;
  String get reminderChannelDescription;
  String get routine;
  String reminderDue(String clock);
  String get unlockBodyTmi;
  String get healthDataLocked;

  // Device unlock failure.
  String deviceUnlockFailed(String detail);

  // Last leftovers.
  String loggedPractice(Object minutes, String name);
  String get bpm;

  // Setup help (help.dart).
  String get help;
  String get howToSetUp;
  String get optional;
  String get youAreHere;
  String get goThere;
  String get helpTrainingTitle;
  String get helpTrainingIntro;
  String get helpGymsTitle;
  String get helpGymsBody;
  String get helpProgramTitle;
  String get helpProgramBody;
  String get helpRunTitle;
  String get helpRunBody;
  String get helpWorkoutTitle;
  String get helpWorkoutBody;
  String get helpProgressionTitle;
  String get helpProgressionBody;
  String get helpDietTitle;
  String get helpDietIntro;
  String get helpAboutTitle;
  String get helpAboutBody;
  String get helpWeighInTitle;
  String get helpWeighInBody;
  String get helpMaintenanceTitle;
  String get helpMaintenanceBody;
  String get helpStartPlanTitle;
  String get helpStartPlanBody;
  String get helpDietReviewTitle;
  String get helpDietReviewBody;
  String get helpCsvTitle;
  String get helpCsvIntro;
  String get helpCsvFileTitle;
  String get helpCsvFileBody;
  String get helpCsvFormatTitle;
  String get helpCsvFormatBody;
  String get helpCsvColumnsTitle;
  String get helpCsvColumnsBody;
  String get helpCsvImportTitle;
  String get helpCsvImportBody;
  String get helpCsvSaveTitle;
  String get helpCsvSaveBody;
  String get helpGoalsTitle;
  String get helpGoalsIntro;
  String get helpGoalsBody;
  String get helpRoutinesBody;
  String get helpTrialsBody;
  String get helpReviewsBody;

  // Workout editor (workout_editor.dart).
  String secondsShort(int n);
  String minutesShort(int n);
  String minutesSeconds(int m, int s);
  String get yourWorkouts;
  String get noWorkoutsYet;
  String get newWorkout;
  String get editWorkout;
  String get cannotEditWorkout;
  String get cannotEditWorkoutBody;
  String get ok;
  String get workoutNeedsName;
  String get workoutNeedsExercise;
  String workoutSaved(Object revision);
  String get workoutNameHint;
  String editPublishesRevision(int n);
  String get workoutEmpty;
  String get addExercise;
  String get addSuperset;
  String get saveWorkout;
  String get superset;
  String get moreOptions;
  String get moveUp;
  String get moveDown;
  String get remove;
  String roundsWithRest(int rounds, String rest);
  String get addToSuperset;
  String thenRest(String rest);
  String get addSets;
  String get editSets;
  String restBeforeNext(String rest);
  String get noRestBeforeNext;
  String get restBeforeNextTitle;
  String progressesWith(String preset);
  String restLower(String rest);
  String get tapToChoose;
  String get enterReps;
  String get enterWeightTarget;
  String get enterDurationSeconds;
  String get editExercise;
  String get implementation;
  String get noEquipment;
  String get repsAndWeight;
  String get repsOnly;
  String get timed;
  String get workTargetsNote;
  String get durationSeconds;
  String get startFromLastWeight;
  String get startFromLastWeightNote;
  String get noFittingPresets;
  String get noProgression;
  String get searchExercises;
  String get noCatalogExercises;
  String newExerciseNamed(String name);
  String get enterSetCount;
  String get enterRestSeconds;
  String get setRole;
  String get numberOfSets;
  String get restBetweenSetsSeconds;
  String get restAfterTheseSeconds;
  String get restAfterTheseHelp;
  String get overrideTargetsNote;
  String exerciseTargetIs(String value);
  String get removeTheseSets;
  String get enterRounds;
  String get supersetNote;
  String get rounds;
  String get restBetweenRoundsSeconds;
  String get removeLastExercise;
  String get seconds;
  String get zeroMeansNoRest;

  // Program editor (program_editor.dart).
  String get cannotEditProgram;
  String get cannotEditProgramBody;
  String get updateRunsTitle;
  String updateRunsBody(int runs, int revision);
  String get notNow;
  String get updateRuns;
  String someRunsNotUpdated(String reasons);
  String programSaved(int revision);
  String get newProgram;
  String get editProgram;
  String get programNameHint;
  String get programDaysNote;
  String programEditNote(int revision);
  String get makeWorkoutFirst;
  String useLatestWorkouts(int days);
  String get days;
  String newerRevision(int revision);
  String get addDay;
  String get editDay;
  String get saveProgram;
  String get chooseWorkout;
  String get workout;
  String get dayLabelOptional;
  String get dayLabelHint;
  String useLatestRevision(int revision);
  String pinnedRevision(int revision);
  String get programNeedsName;
  String get programNeedsDay;
  String get editPrograms;

  // About (about.dart).
  String get about;
  String versionLine(String version);
  String get aboutNote;
  String get aboutLegalese;
  String get licences;

  // Health Connect step sources (health_connect.dart).
  String get countStepsFrom;
  String get countStepsFromNote;
  String get allStepSources;
  String stepsLastWeek(String steps);

  // Label photo unit misreads (label_photo.dart).
  String unitMisread(String nutrient);

  // Program runs (train.dart).
  String get pausedPrograms;
  String get pauseProgram;
  String get resumeProgram;
  String get endProgram;
  String endProgramTitle(String name);
  String get endProgramBody;
  String programPaused(String name);
  String programResumed(String name);
  String programEnded(String name);

  // Body log (body_entry.dart).
  String get logBody;
  String get bodyFatScale;
  String get bodyFatScaleHelp;
  String get measurementsOptional;
  String get measurementsNote;
  String get addSite;
  String get bodyEntryNotNumber;
  String get bodyEntryNothing;
  String bodyEntrySaved(String what);
  String bodyEntryPartly(String saved, String error);
  String circumferenceSite(String site);

  // Body-fat trend (body.dart).
  String bodyFatTrendNote(String day);
  String readingDays(int days);
  String get bodyFatNeedMore;

  // Workout editor, simple view additions.
  String get maxReps;
  String repRange(String low, String high);
  String get eachSideLower;
  String get eachSideTitle;
  String get eachSideNote;
  String get untilReady;
  String minutesRange(int from, int to);
  String get restUntilReady;
  String get restUntilReadyNote;
  String get restUpTo;
  String get restUpToHelp;
  String get enterRestRange;
  String get enterRepRange;
  String get repsTarget;
  String get repsRange;
  String get repsMax;
  String get repsFrom;
  String get repsTo;
  String get repsTargetNote;
  String get repsRangeNote;
  String get repsMaxNote;
  String get sameAsBetweenSets;
  String sameAsBetweenSetsNote(String rest);
  String get sameRestSuffix;
  String get setupNoteField;
  String get setupNoteHelp;
  String get prepSeconds;
  String get prepSecondsHelp;

  // Workout editor, advanced view (workout_outline.dart).
  String get simpleView;
  String get advancedView;
  String get needsAdvancedView;
  String get exercisesTitle;
  String get planTitle;
  String get outlineNote;
  String get addPart;
  String get addAfter;
  String get addInside;
  String get wrapRepeat;
  String get wrapGroup;
  String get wrapWindow;
  String get unwrap;
  String get newExerciseEllipsis;
  String get secondExercise;
  String get partSet;
  String get partSetNote;
  String get partSets;
  String get partSetsNote;
  String get partRest;
  String get partRestNote;
  String get partSupersetNote;
  String get partDropSet;
  String get partDropSetNote;
  String get partCluster;
  String get partClusterNote;
  String get partRestPause;
  String get partRestPauseNote;
  String get partEmom;
  String get partEmomNote;
  String get partAmrap;
  String get partAmrapNote;
  String get partGroup;
  String get partOneSet;
  String get partRepeat;
  String get partWindow;
  String get oneSetLower;
  String timesCount(int n);
  String withinTime(String time);
  String amrapFor(String time);
  String lockedPart(String type);
  String sideName(String side);
  String get bothSides;
  String get timesLabel;
  String get restBetweenSeconds;
  String get countsAsOneSet;
  String get countsAsOneSetRepeatNote;
  String get countsAsOneSetGroupNote;
  String get groupNote;
  String get windowNote;
  String get restNeedsTime;
  String get amrapNote;
  String get minutesLabel;
  String get editRound;
  String get enterAmrapMinutes;
  String get amrapRound;

  // EMOM and AMRAP runners (timed_blocks.dart).
  String get timedWorkout;
  String get timedWorkoutDone;
  String get startClock;
  String get windowTimeUp;
  String windowRecover(String set);
  String get doneInTime;
  String get logPartialSet;
  String get didNotDoIt;
  String get enterWhatIDid;
  String get recoverClock;
  String get amrapStartNote;
  String get startAmrap;
  String get skipAmrap;
  String get skipAmrapTitle;
  String get skipAmrapBody;
  String get skipThis;
  String amrapRoundNow(int round, String set);
  String amrapTimeUp(int rounds);
  String get finishAmrap;
  String amrapDone(int rounds);
  String get nextWindow;

  // Workout editor: more options and variants.
  String get moreOptionsTitle;
  String get moreOptionsNote;
  String get settingsTitle;
  String get settingsNote;
  String get defaultLower;
  String get addSetting;
  String get editSetting;
  String get removeSetting;
  String get settingName;
  String get settingNameHint;
  String get settingValues;
  String get settingValuesHint;
  String get settingDefault;
  String get settingNeedsName;
  String get settingNeedsValues;
  String get tempoLabel;
  String get tempoHelp;
  String get enterTempo;
  String get nearEndLabel;
  String get nearEndHelp;
  String get confirmOnTarget;
  String get confirmOnTargetNote;
  String get bodyweightLoad;
  String get bodyweightLoadNote;
  String get bodyShare;
  String get bodyShareHelp;
  String get enterBodyShare;
  String get weightIsAdded;
  String get weightEntered;
  String get notSaid;
  String massBasis(String basis);
  String get implementsLabel;
  String get enterImplements;
  String get startFromLastTime;
  String variesBy(String lever);
  String whenSetting(String lever, String value);
  String get varyBySetting;
  String get keepOneBranch;
  String get chooseSetting;
  String get chooseBranch;
  String get noSettingsYet;
  String get settingsForSet;
  String defaultSetting(String value);
  String tempoPhaseName(String id);
  String get endSet;
  String get setEnded;

  // New progression preset (workout_options.dart).
  String get newProgression;
  String get newProgressionEllipsis;
  String get weightStep;
  String get enterWeightStep;
  String get deloadAfterLabel;
  String get deloadAfterHelp;
  String get deloadPercentLabel;
  String get enterDeload;
  String get progressionName;

  // Rest by outcome.
  String hardRest(String rest);
  String failedRest(String rest);
  String get restByOutcome;
  String get restByOutcomeNote;
  String get afterHardSet;
  String get afterFailedSet;
  String get logWithoutRating;
  String restElapsed(String time);
  String restReadyElapsed(String time);
  String suggestRest(String time);
  String suggestAfterHard(String time);
  String suggestAfterFailed(String time);

  // Effort targets.
  String effortChoice(String rpe, String rir);
  String get targetEffort;
  String get targetEffortHelp;
  String get noEffortTarget;
  String get howHardWasIt;
  String effortTargetWas(String target);
  String get effortRating;
  String atEffort(String effort);

  // Warm-up ramps.
  String get warmupType;
  String warmupMode(String mode);
  String warmupModeNote(String mode);
  String get repsLabel;
  String get percentOfWork;
  String get addWarmupSet;
  String get startWeight;
  String get rampStep;
  String get repsDropPerSet;
  String get repsDropHelp;
  String get roundDownTo;
  String get roundDownToHelp;
  String get enterRoundTo;
  String get enterRepsDrop;
  String get enterWarmupPercents;
  String get enterWarmupFields;
  String repsDropShort(int n);
  String rampIncrement(String start, String step, String reps);
  String rampCount(int sets, String start, String reps);
  String get warmupsGenerated;
  String get duplicate;

  // Archiving workouts.
  String get archiveWorkout;
  String get deleteWorkout;
  String get restoreWorkout;
  String archivedWorkouts(int n);
  String get archivedWorkoutsNote;
  String cannotDeleteWorkout(String name);
  String workoutPinnedBy(String by);
  String get archiveInstead;
  String deleteWorkoutTitle(String name);
  String get deleteUnusedBody;
  String workoutHasHistory(String name);
  String workoutHasHistoryBody(int n);
  String deleteWithHistoryBody(int n);
  String get deleteForGood;
  String archivedPrograms(int n);
  String get archivedProgramsNote;
  String get deleteUnusedProgramBody;
  String programWasRun(int n);
  String get programFromBlueprint;

  // Set grid.
  String get restColumn;
  String get addSet;
  String get addWarmups;
  String get gridColumns;
  String get restAfterThisSet;
  String cellMode(String mode);
  String get workFollowsProgression;
  String get percentOfFirstWork;
  String get percentOfAbove;
  String get relativeNote;
  String get enterPercentOf;
  String get changeForAllSets;
  String get atLeastReps;
  String get atLeastRepsHelp;
  String get enterAtLeastReps;
  String get discardChangesTitle;
  String get discardChangesBody;
  String get keepEditing;
  String get discard;

  // Exercise library.
  String get aiWritten;
  String get aiWrittenReviewed;
  String get unreviewedText;
  String get aboutThisExercise;
  String primaryMuscles(String m);
  String secondaryMuscles(String m);
  String usesEquipment(String e);
  String exerciseSource(String name, String licence);
  String get exerciseLibrary;
  String get exerciseLibraryNote;
  String get yourExercises;
  String get allMuscles;

  // Training maxes (training_max_review.dart).
  String get trainingMaxes;
  String trainingMaxStep(String observed, String from, String to);
  String trainingMaxApplied(String value);
  String get apply;

  // Archiving and deleting goals, routines, trials and reviews.
  String archivedItems(int n);
  String get planningArchivedNote;
  String get markAchieved;
  String get abandonGoal;
  String get makeActiveAgain;
  String get endRoutine;
  String get startRoutineAgain;
  String get routineNotToday;
  String routineEnded(String date);
  String deleteItemTitle(String name);
  String get deleteGoalBody;
  String get deleteRoutineBody;
  String get deleteTrialBody;
  String get deleteReviewBody;
  String get deleteThisWorkout;
  String get discardWorkout;
  String get deleteSessionBody;
  String get discardSessionBody;
  String get deleteImportedBody;

  // Archiving and deleting foods.
  String get archivedFoodsNote;
  String deleteFoodTitle(String name);
  String get deleteFoodUnusedBody;
  String foodLoggedBody(int n);
  String get deleteWithEntries;
  String foodInRecipes(String names);

  // Archiving and deleting catalog records.
  String get unusedRecordBody;
  String recordInUseBody(String reason);
  String get archivedEquipmentNote;

  // Archiving and deleting practices.
  String practiceLoggedBody(int n);
  String get deleteWithSessions;
  String practiceUsedBy(String names);
  String get practiceSessionRunning;
  String get deletePracticeSessionBody;
  String get archivedPracticesNote;
  String get deleteRunBody;
  String endedPlans(int n);
  String get deletePlanBody;
  String finishedPrograms(int n);
  String get deleteEndedRunBody;

  // Meditation (meditation.dart).
  String get meditation;
  String get meditationNote;
  String get addMeditation;
  String get meditationTimer;
  String get guidedAudio;
  String get addAudio;
  String get audioLinkedNote;
  String get addDuration;
  String get addDurationTooltip;
  String get startOnce;
  String removePresetTitle(String duration);
  String get removePresetHint;
  String get soundSettings;
  String get settleIn;
  String get settleInNote;
  String get off;
  String get startSound;
  String get intervalSound;
  String everyMinutes(int minutes);
  String get endSound;
  String soundName(String id);
  String get ownSoundFile;
  String get bellsOnlyTimer;
  String summaryStart(String sound);
  String summaryEvery(String sound, int minutes);
  String summaryEnd(String sound);
  String summarySettle(int seconds);
  String get noBells;
  String get relink;
  String audioMissing(String name);
  String get audioDifferentFile;
  String get audioUnplayable;
  String get audioLengthUnknown;
  String removeTrackTitle(String name);
  String get removeTrackBody;
  String get screenStaysOn;

  // Step goal (body_detail.dart, body.dart).
  String get stepGoal;
  String get noStepGoal;
  String get setStepGoal;
  String get changeStepGoal;
  String get noGoal;
  String get stepGoalFromPlan;
  String get stepGoalNote;
  String stepsToday(String done, String goal);
  String stepGoalMet(int met, int days);
  String get goalLineNote;
  String get stepGoalReached;
  String get water;
  String get noWaterYet;
  String get waterUndoHint;
  String waterLogged(String cup);
  String get waterUndone;
  String get noDrinkToUndo;
  String get editCups;
  String get addCup;
  String get cupsSaved;
  String get cupVolumeHint;
  String drinkCount(int count);
  String waterWithFood(String total, String target);
  String waterAtLeast(String total);
  String waterTargetNoFood(String target);
  String waterTargetBySex(String female, String male);
  String get waterSource;
  String get sweatRate;
  String perHour(String amount);
  String sweatDetail(String loss, String mass, String percent, String fluid);
  String sweatBetween(String from, String to);
  String get sweatEstimateNote;
  String get sweatHint;
  String get sweatInconsistent;
  String get logTrainingWeighIn;
  String get trainingWeighInSaved;
  String get measuresTitle;
  String get measuresHint;
  String get measuresShortHint;
  String get openEndedSession;
  String deleteProgramWithHistoryTitle(String name);
  String deleteProgramWithHistoryBody(int runs, int sessions);
  String get archiveBeforeDeleting;
  String get keepWhatWasEaten;
  String get setsPerMuscle;
  String get last7Days;
  String get last4Weeks;
  String perWeek(String n);
  String notTrained(String list);
  String noMusclesKnown(String list);
  String get muscleSetsNote;
  String get noMuscleSets;
  String get musclesTitle;
  String get musclesHint;
  String get mainMuscle;
  String get alsoWorks;
  String get musclesNotSet;
  String get chooseMainMuscle;
  String get musclesSaved;
  String get fluidLossOverLimit;
  String get fluidLossWithinLimit;
  String setMusclesFor(String name);
  String muscleGroup(String id);
  String get whatWasIt;
  String keepFoodName(String name);
  String get entryNotesStay;
  String cascadePart(String key, int n);
  String archiveFirstWithHistory(String parts);
  String deleteCatalogWithHistoryBody(String parts);
  String deleteWithHistoryTitle(String name);
  String endRunsFirst(int n);
  String get newMeasure;
  String get noMeasures;
  String get measureUnit;
  String get noUnit;
  String get addValue;
  String get valueLabel;
  String get yes;
  String get no;
  String get noValuesYet;
  String get valueSaved;
  String get measureCreated;
  String get measureNeedsName;
  String get valueNotNumber;
  String get valueMissing;
  String measureKind(String kind);

  // Clear data.
  String get clearData;
  String get clearDataHint;
  String get clearDataNote;
  String get clearOnlyBefore;
  String get clearEverything;
  String clearBefore(String date);
  String get clearLogged;
  String get clearSetUp;
  String get clearSetUpNote;
  String clearArea(String area);
  String clearAreaHint(String area);
  String clearItems(int n);
  String get clearKeepEaten;
  String get clearReview;
  String get clearReviewTitle;
  String clearReviewBody(int n);
  String clearCannot(String reason);
  String clearKept(String kind, int n);
  String clearDone(int n);
  String get clearNothing;
  String get editMeals;
  String get mealsSaved;
  String get addMeal;
  String get usualTime;
  String get noUsualTime;
  String get clearTime;
  String get mealNameHint;
  String get mealsHint;

  // Amount preview when logging food (quick_entry.dart).
  String get thisAmount;
  String get dayWithThis;
  String reachTarget(String nutrient, String amount);

  // Water estimated from a label (my_foods.dart, water.dart).
  String get waterFieldHelp;
  String get waterIncludesEstimates;

  // Water absorbed in cooking (quick_entry.dart).
  String cookedInWater(int grams);
  String cookingWaterName(String food);

  // Shared programs (program_share.dart).
  String get shareProgram;
  String get saveProgramFile;
  String get savedProgramFile;
  String get importSharedProgram;
  String get importSharedProgramTitle;
  String get notASharedProgram;
  String sharedProgramWorkouts(int count);
  String sharedProgramLibrary(int count);
  String sharedProgramNewExercises(String names);
  String sharedProgramKept(String names);
  String programImported(String name);
  String get measuredTimeRecorded;
  String get tempoPerValue;
  String get tempoFromSetting;
  String tempoOf(String value);
  String enterTempoFor(String value);
  String get progressionRules;
  String get progressionRulesHint;
  String get noProgressionRules;
  String get rulesNote;
  String get newRule;
  String get ruleThreshold;
  String get ruleOrdinal;
  String usedInWorkouts(String names);
  String get notUsedInWorkouts;
  String get exerciseGroups;
  String get exerciseGroupsHint;
  String get noExerciseGroups;
  String get newGroup;
  String get editGroup;
  String get groupNeedsName;
  String get groupEmpty;
  String get exerciseGroupNote;
  String get noExercisesForGroup;
  String get groupNoHistory;
  String get hotDay;
  String get sauna;
  String waterTargetRaised(String amount);
  String get waterTargetBack;
  String get waterExtraNote;
  String get waterExtraLabel;
  String get waterExtraRange;
  String get galpinSwitch;
  String get galpinNote;
  String galpinLine(String low, String high, String minutes);
  String get galpinNeedsMass;
  String get bodyFront;
  String get bodyBack;
  String get setsUnder5;
  String get sets5to9;
  String get sets10plus;
  String get weeklySetsNote;
  String get allGroups;
  String get assistantTitle;
  String get assistantHint;
  String get assistantIntro;
  String get assistantSetUp;
  String get assistantNoConversations;
  String get newConversation;
  String get assistantSettingsTitle;
  String get assistantEndpoint;
  String get assistantEndpointHelp;
  String get assistantModel;
  String get assistantModelHelp;
  String get assistantKey;
  String get assistantKeyHelp;
  String get assistantKeySaved;
  String get assistantRemoveKey;
  String get assistantHttpWarning;
  String get assistantWhatIsSent;
  String get assistantWhatIsSentBody;
  String get assistantSendTitle;
  String assistantSendBody(String endpoint);
  String get send;
  String get assistantAsk;
  String assistantWaiting(String model);
  String assistantFrom(String model, String host);
  String assistantLookups(int n);
  String get assistantLookupError;
  String assistantCharacters(String n);
  String get assistantSentContent;
  String get assistantFailed;
  String get assistantLimitReached;
  String get deleteConversation;
  String get deleteConversationBody;
  String get deleteAllConversations;
  String get sharePackTitle;
  String get sharePackHint;
  String get packTopicLabel;
  String packTopic(String id);
  String get packPeriod;
  String packLastDays(int n);
  String get packIncludeQuestion;
  String get packCreate;
  String get packNotice;
  String packCharacters(String n);
  String packNotIncluded(int n);
  String get packTooLarge;
  String get copy;
  String get copiedText;
  String get shareAction;
  String get packAnswerLanguage;
  String get assistantContextMode;
  String get assistantContextModeHint;
  String assistantSendBodyContext(String endpoint);
  String get contextNone;
  String contextLine(String topics, int days);
  String get contextChooseTitle;
  String assistantSummariesSent(int n);
  String assistantSummaryOf(String topic, String from, String until);
  String get assistantDrafts;
  String get assistantDraftsHint;
  String get suggestionsTitle;
  String get suggestionGoal;
  String get suggestionTrial;
  String suggestionFrom(String model, String host);
  String get suggestionAccept;
  String get suggestionDecline;
  String get suggestionAccepted;
  String suggestionBaseline(String from, String until);
  String suggestionTrialPeriod(String from, String until);
  String suggestionFromDate(String from);
  String suggestionToDate(String until);
  String targetAtLeast(String v);
  String targetAtMost(String v);
  String targetWithin(String a, String b);
  String get stepBy;
  String get stepFixed;
  String get stepEquipment;
  String get stepEquipmentHelp;
  String get equipmentMaximum;
  String get equipmentMaximumHelp;
  String equipmentSteps(String name, String step, String highest);
  String stepNotLoadable(String step, String name, String smallest);
  String get deloadField;
  String get noDeload;
  String get newDeload;
  String get newDeloadEllipsis;
  String get deloadNote;
  String deloadName(String after, String percent);
  String get deloadsTitle;
  String get noDeloads;
  String get deloadsNote;
  String rangeName(String low, String high);
  String ruleRange(String low, String high);
  String get rangeNote;
  String progressionStepNote(String step);
  String get ladderDeloadHelp;
  String deleteBlueprintProgramBody(int workouts, int rules);
  String allExercises(int n);
  String allWorkouts(int n);
  String get timedWithWeight;
  String get timedWithWeightNote;
  String get timeAndWeight;
  String timeRangeName(String low, String high);
  String ruleTimeRange(String low, String high, String step);
  String get timeRangeNote;
  String get enterTimeRange;
  String get enterTimeStep;
  String get secondsFrom;
  String get secondsTo;
  String get secondsMore;
  String targetAt(String time);
  String targetReached(String time);
  String topReached(String time);
}

final class _Delegate extends LocalizationsDelegate<S> {
  const _Delegate();

  @override
  bool isSupported(Locale locale) =>
      locale.languageCode == 'en' || locale.languageCode == 'sv';

  @override
  Future<S> load(Locale locale) => SynchronousFuture(
    locale.languageCode == 'sv' ? const StringsSv() : const StringsEn(),
  );

  @override
  bool shouldReload(_Delegate old) => false;
}

/// `count` with the singular or plural form; English and Swedish share the
/// rule "one is singular".
String plural(int count, String one, String other) => count == 1 ? one : other;

/// An identifier made readable: `bench-press` → `Bench press`.
String prettyId(String id) {
  final t = id.replaceAll('-', ' ');
  return t.isEmpty ? t : '${t[0].toUpperCase()}${t.substring(1)}';
}
