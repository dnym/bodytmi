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
