// Members follow the order of S; @override on each would double the file.
// ignore_for_file: annotate_overrides

import 'strings.dart';

final class StringsSv extends S {
  const StringsSv();

  // Shared words.
  String get cancel => 'Avbryt';
  String get save => 'Spara';
  String get replace => 'Ersätt';
  String get delete => 'Ta bort';
  String get close => 'Stäng';
  String get show => 'Visa';
  String get hide => 'Dölj';

  // Dates.
  List<String> get weekdays => const [
    'måndag',
    'tisdag',
    'onsdag',
    'torsdag',
    'fredag',
    'lördag',
    'söndag',
  ];
  List<String> get months => const [
    'januari',
    'februari',
    'mars',
    'april',
    'maj',
    'juni',
    'juli',
    'augusti',
    'september',
    'oktober',
    'november',
    'december',
  ];
  List<String> get monthsShort => const [
    'jan',
    'feb',
    'mar',
    'apr',
    'maj',
    'jun',
    'jul',
    'aug',
    'sep',
    'okt',
    'nov',
    'dec',
  ];

  // Shell.
  String get tabToday => 'Idag';
  String get tabTrain => 'Träning';
  String get tabFood => 'Mat';
  String get tabBody => 'Kropp';
  String get tabMore => 'Mer';
  String get quickAdd => 'Snabbregistrera';
  String get addFood => 'Lägg till mat';

  // Today.
  String get byArea => 'Per område';
  String get byTime => 'Per tid';
  String get bodyMassTrend => 'Vikttrend';
  String kgPerWeek(String signedValue) => '$signedValue kg/v';
  String get noWeighInsYet => 'Inga vägningar än.';
  String weighed(String mass) => 'Vägde $mass';
  String get notWeighedToday => 'Ingen vägning idag';
  String get foodBudget => 'Matbudget';
  String get planDay => 'Plandag';
  String get nextWorkout => 'Nästa pass';
  String get noActiveProgram => 'Inget aktivt program.';
  String inProgress(String program) => '$program · pågår';
  String resumeWorkout(String label) => 'Fortsätt $label';
  String startWorkout(String label) => 'Starta $label';
  String get routines => 'Rutiner';
  String get noRoutines => 'Inga rutiner.';
  String get lastNight => 'I natt';
  String get noSleepLastNight => 'Ingen sömn loggad för i natt.';
  String sleepQuality(Object quality) => 'kvalitet $quality/5';
  String slept(String duration) => 'Sov $duration';
  String woke(String time) => 'vaknade $time';
  String get bodyMassLower => 'kroppsvikt';
  String meal(String id) => switch (id) {
    'breakfast' => 'Frukost',
    'lunch' => 'Lunch',
    'dinner' => 'Middag',
    'snack' => 'Mellanmål',
    _ => id.isEmpty ? id : '${id[0].toUpperCase()}${id.substring(1)}',
  };
  String get quickEntry => 'Snabbregistrering';
  String steps(String count) => '$count steg';
  String get practice => 'Övning';
  String practiceStatus(String status) => switch (status) {
    'active' => 'pågår',
    'confirmed' => 'klar',
    'abandoned' => 'avbruten',
    _ => status,
  };
  String get routineLower => 'rutin';
  String get nothingToday => 'Inget loggat eller planerat än idag.';
  String get anyTimeToday => 'När som helst idag';
  String get now => 'nu';
  String get kcalEaten => 'kcal intaget';
  String get kcalOver => 'kcal över';
  String get kcalLeft => 'kcal kvar';
  String ofTotal(String total) => 'av $total';
  String get protein => 'protein';
  String get carbs => 'kolhydrater';
  String get fat => 'fett';
  String get nothingLoggedToday => 'Inget loggat idag.';
  String get partialDay =>
      'Ofullständig dag: summorna räknar det som loggats hittills.';
  String get routineDone => 'klar';
  String get routineAnyTime => 'när som helst';
  String routineDue(String clock) => 'kl. $clock';

  // More.
  String get areas => 'Områden';
  String get areaSleep => 'Sömn';
  String get areaSleepHint => 'sömnlogg, schema, dagsljus';
  String get areaJournal => 'Dagbok';
  String get areaJournalHint => 'humör, energi, symtom';
  String get areaPractices => 'Övningar';
  String get areaPracticesHint => 'andning och tidsatta övningar';
  String get areaGoals => 'Mål och försök';
  String get areaGoalsHint => 'mål, rutiner, utvärderingar';
  String get areaDietPlan => 'Kostplan';
  String get areaDietPlanHint => 'underhåll, program';
  String get setupAndData => 'Inställningar och data';
  String get aboutYou => 'Om dig';
  String get aboutYouHint => 'kön, födelsedatum, längd, plats';
  String get gymsAndEquipment => 'Gym och utrustning';
  String get gymsAndEquipmentHint => 'gym, utrustning, viktskivor';
  String get healthConnectSteps => 'Steg från Health Connect';
  String get healthConnectStepsHint => 'dagliga steg, bara läsning';
  String get importCsv => 'Importera CSV';
  String get importCsvHint => 'vikt, kroppsfett med mera från ett kalkylark';
  String get profile => 'Profil';
  String get replaceWithDemo => 'Ersätt med demodata';
  String get replaceWithDemoTitle => 'Ersätta med demodata?';
  String get replaceWithDemoBody =>
      'Allt i profilen tas bort och ersätts med påhittade exempeldata.';
  String get language => 'Språk';
  String get languagePhone => 'Telefonens';

  // Lock.
  String get lock => 'Lås';
  String get noLock => 'Inget lås';
  String get noLockHint => 'Datan stannar på telefonen, okrypterad.';
  String get deviceUnlock => 'Enhetsupplåsning';
  String get deviceUnlockHint =>
      'Fingeravtryck eller skärmlås. Nyckeln förvaras i telefonens '
      'nyckellager.';
  String get passphrase => 'Lösenfras';
  String get passphraseHint =>
      'Efterfrågas när appen öppnas. Kan inte återställas om den glöms.';
  String get changePassphrase => 'Byt lösenfras';
  String get lockAgainAfter => 'Lås igen efter att ha lämnat appen';
  String get immediately => 'Direkt';
  String get lockEncryptionNote =>
      'Låsta profiler, deras WAL och interna säkerhetskopior krypteras '
      '(ChaCha20-Poly1305). Utan nyckeln går ingenting att återställa.';
  String get useDeviceUnlockTitle => 'Använda enhetsupplåsning?';
  String get useDeviceUnlockBody =>
      'En slumpad nyckel förvaras i telefonens nyckellager och låses upp '
      'med fingeravtryck eller skärmlås. Om skärmlåset tas bort eller '
      'telefonen återställs går profilen inte att öppna: behåll en '
      'säkerhetskopia eller en krypterad export.';
  String get useDeviceUnlock => 'Använd enhetsupplåsning';
  String get removeLockTitle => 'Ta bort låset?';
  String get removeLockBody =>
      'Profilen kommer att sparas på telefonen utan kryptering.';
  String get removeLock => 'Ta bort lås';
  String get lockRemoved => 'Profilen är inte längre låst';
  String get lockedWithDevice => 'Låst med enhetsupplåsning';
  String get lockedWithPassphrase => 'Låst med lösenfras';
  String get passphraseTooShort => 'Använd minst 8 tecken.';
  String get passphrasesDiffer => 'Lösenfraserna skiljer sig åt.';
  String get setPassphrase => 'Välj en lösenfras';
  String get repeatPassphrase => 'Upprepa lösenfrasen';
  String get passphraseWarning =>
      'Den efterfrågas varje gång appen öppnas. Glömmer du den förloras '
      'datan: ingen kan återställa den.';
  String get lockAction => 'Lås';
  String get appLocked => 'BodyTMI är låst';
  String get unlock => 'Lås upp';
  String get enterPassphraseInstead =>
      'Om profilen låstes med en lösenfras, skriv den här:';
  String get unlockWithPassphrase => 'Lås upp med lösenfras';
  String get noDeviceKey =>
      'Ingen enhetsnyckel finns på telefonen; använd lösenfrasen.';
}
