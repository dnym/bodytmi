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
