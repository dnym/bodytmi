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
}
