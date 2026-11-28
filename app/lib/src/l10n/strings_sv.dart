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

  // Shared training words (session.dart, history.dart, ...).
  String get or => 'eller';
  String metric(String id) => switch (id) {
    'mass' => 'Vikt',
    'reps' => 'Reps',
    'duration' => 'Tid',
    'distance' => 'Distans',
    _ => prettyId(id),
  };
  String reps(String count) => '$count reps';
  String sets(int count) => '$count set';
  String setsOf(int done, int total) => '$done av $total set';
  String role(String role) => switch (role) {
    'warmup' => 'uppvärmning',
    'backoff' => 'nedtrappning',
    'drop' => 'dropset',
    'work' => 'arbetsset',
    _ => role,
  };
  String setStatus(String status) => switch (status) {
    'planned' => 'planerat',
    'completed' => 'klart',
    'skipped' => 'överhoppat',
    'interrupted' => 'avbrutet',
    'unknown' => 'okänt',
    _ => status,
  };
  String get imported => 'importerat';
  String get importedWorkout => 'Importerat pass';
  String importedFrom(String namespace) => 'importerat från $namespace';
  String importedSeries(String namespace) => 'Importerat · $namespace';
  String setNumber(Object ordinal) => 'Set $ordinal';

  // Train tab (train.dart).
  String get startProgram => 'Starta ett program';
  String get startAnotherProgram => 'Starta ett till program';
  String get resumeThisWorkout => 'Fortsätt passet';
  String get startThisWorkout => 'Starta passet';
  String get history => 'Historik';
  String get noFinishedWorkouts => 'Inga avslutade pass än.';
  String importedSets(int sets, String namespace) =>
      '${this.sets(sets)} · importerat från $namespace';

  // Session (session.dart).
  String get finished => 'Avslutat';
  String get inProgressPlain => 'Pågår';
  String inProgressElapsed(String elapsed) => 'Pågår · $elapsed';
  String get timesUp => 'Tiden är ute';
  String get timesUpBody =>
      'Den uppmätta tiden sparas. Logga resten av setet som planerat, '
      'eller ange vad du gjorde?';
  String get enterResult => 'Ange resultat';
  String get asPlanned => 'Som planerat';
  String reviewOf(String title) => '$title · granskning';
  String get noEquipmentRecorded => 'ingen utrustning registrerad';
  String setRolePrefix(String role) => switch (role) {
    'warmup' => 'U',
    'backoff' => 'N',
    'drop' => 'D',
    _ => '',
  };
  String setOf(String title, String label) => '$title · set $label';
  String platesNote(String plates) => 'Viktskivor: $plates';
  String onInstance(String name) => 'På $name';
  String missingNote(String plates) => 'Saknas: $plates';
  String nearestAvailable(String settings) => 'Närmast tillgängligt: $settings';
  String get rest => 'Vila';
  String get continueWhenReady => 'fortsätt när du är redo';
  String get continueAction => 'Fortsätt';
  String get restReady => 'Vilan är klar';
  String restLeft(String time) => 'Vila $time';
  String get pausedLower => 'pausad';
  String get resumeRest => 'Fortsätt vilan';
  String get skipRest => 'Hoppa över';
  String get reviewTheSet => 'granska setet';
  String get review => 'Granska';
  String get getReady => 'Gör dig redo';
  String get effort => 'Arbete';
  String get timing => 'tar tid';
  String get pause => 'Pausa';
  String get resume => 'Fortsätt';
  String get allSetsLogged => 'Alla set loggade';
  String setsToGo(int count) => '${sets(count)} kvar';
  String get startTimer => 'Starta timer';
  String get finishWorkoutTitle => 'Avsluta passet?';
  String get everySetLogged => 'Alla set är loggade.';
  String unloggedSkipped(int count) => plural(
    count,
    '1 planerat set är inte loggat och sparas som överhoppat.',
    '$count planerade set är inte loggade och sparas som överhoppade.',
  );
  String get keepGoing => 'Fortsätt träna';
  String get finish => 'Avsluta';
  String get doneAsPlanned => 'Klart som planerat';
  String get enterWhatYouDid => 'Ange vad du gjorde.';
  String get correctResult =>
      'Rätta det loggade resultatet. Inget annat ändras.';
  String get noNumericMetrics => 'Setet har inga numeriska mått.';
  String enterMetricOrSkip(String metric) =>
      'Ange ${metric.toLowerCase()}, eller hoppa över setet.';
  String notANumber(String label) => '$label är inte ett tal.';
  String get recordPlates => 'Registrera viktskivor';
  String get plates => 'Viktskivor';
  String get missingPlates => 'Saknade viktskivor';
  String get otherEquipment => 'Annan utrustning';
  String get skipSet => 'Hoppa över set';
  String get logSet => 'Logga set';

  // Progression review (progression_review.dart).
  String get progression => 'Progression';
  String outcome(String id) => switch (id) {
    'increaseObjective' => 'Fler reps',
    'increaseLever' => 'Mer vikt',
    'advance' => 'Gå vidare',
    'hold' => 'Behåll',
    'deload' => 'Avlasta',
    'stage' => 'Nästa steg',
    'failed' => 'Missat',
    'review' => 'Behöver granskas',
    'unknown' => 'För lite data',
    'blocked' => 'Vid gränsen',
    'choice' => 'Välj nästa nivå',
    'retest' => 'Testa om',
    _ => id,
  };
  String decisionStatus(String status) => switch (status) {
    'accepted' => 'godkänt',
    'declined' => 'avböjt',
    _ => status,
  };
  String get targetsStay => 'Målen förblir som de var.';
  String nextTargets(String sets) => 'Nästa: $sets';
  String get editedAfterProposal =>
      'Passet ändrades efter förslaget; föreslå igen.';
  String get proposeAgain => 'Föreslå igen';
  String get decline => 'Avböj';
  String get accept => 'Godkänn';

  // Gym at start (gym_start.dart).
  String get whereTraining => 'Var tränar du?';
  String get noGym => 'Inget gym';
  String get noGymNote =>
      'Utan gym registreras ingen utrustning; historik och progression '
      'behandlar passet som tidigare.';
  String get useGymByDefault => 'Använd gymmet som standard för programmet';
  String get chooseEquipmentNote =>
      'Välj utrustningen som är markerad ovan, eller träna utan den.';
  String get preferredSuffix => ' (föredragen)';
  String get noneAtGym => 'Finns inte på gymmet.';
  String get trainWithout => 'Träna utan';
  String get withoutEquipment => 'Utan utrustning';
  String get undo => 'Ångra';
  String get pillChoose => 'välj';
  String get pillMissing => 'saknas';

  // Plates and equipment per set (set_equipment.dart).
  String get barOnly => 'bara stången';
  String get eachSide => ' per sida';
  String loadPlates(String plates) => 'Lasta $plates';
  String notLoadableExactly(String totals) =>
      'Går inte att lasta exakt: $totals';
  String notEnoughPlates(String totals) => 'För få viktskivor; högst $totals';
  String get belowBar => 'Under stångens eller handtagets vikt';
  String platesOn(String name) => 'Viktskivor på $name';
  String get platesEachSide => 'Viktskivor per sida.';
  String get platesLoaded => 'Pålastade viktskivor.';
  String fewer(String mass) => 'Färre $mass';
  String more(String mass) => 'Fler $mass';
  String total(String mass) => 'Totalt $mass';
  String loggedDiffers(String mass) =>
      'Den loggade vikten är $mass; skivorna sparas som de lastades.';
  String get clear => 'Rensa';
  String missingPlatesOn(String name) => 'Saknade viktskivor · $name';
  String get missingPlatesNote =>
      'Hur många av varje viktskiva som saknas idag, totalt. '
      'Lastningsförslag och närmaste vikter använder resten.';
  String ofCount(Object count) => ' (av $count)';
  String fewerMissing(String mass) => 'Färre saknade $mass';
  String moreMissing(String mass) => 'Fler saknade $mass';
  String get alsoRemainingSets => 'Även resten av övningens set';
  String get otherEquipmentNote =>
      'Registrera att setet görs på annan utrustning av samma slag. '
      'Målen behåller sin enhet; närmaste inställning på den räknas som '
      'att följa dem.';
  String get noOtherEquipment =>
      'Det finns ingen annan utrustning av det här slaget.';
  String get notAtGym => 'Inte på något gym';
  String get backToSessionEquipment => 'Tillbaka till passets utrustning';

  // Starting programs (program_start.dart).
  String get yourPrograms => 'Dina program';
  String get noProgramsYet =>
      'Inga program än. Fyll i en programmall nedan, eller publicera ett '
      'med CLI:t.';
  String revision(Object number) => 'Version $number';
  String get start => 'Starta';
  String get blueprints => 'Programmallar';
  String get starterCatalogNote =>
      'Startkatalogen lägger till väletablerade övningar och gymutrustning, '
      'och programmallar som GZCLP, med sina källor. Inget i din profil '
      'ändras eller tas bort.';
  String get addStarterCatalog => 'Lägg till startkatalogen';
  String programStarted(String name) => '$name har startat';
  String get startOverWhenEnds => 'Börja om när det är slut';
  String get usualGym => 'Vanligt gym';
  String get none => 'Inget';
  String enterField(String label) => 'Ange $label.';
  String wholeNumber(String label) => '$label ska vara ett heltal.';
  String chooseField(String label) => 'Välj $label.';
  String get required => 'Obligatoriskt';
  String setInCli(String label) => '$label: ange detta i CLI:t.';
  String source(String source) => 'Källa: $source';
  String get yourChoices => 'Dina val';
  String get choicesNote =>
      'Startvikter och steg väljer du själv; standardvärdena kommer från '
      'mallen.';
  String get createProgram => 'Skapa programmet';
  String get createProgramNote =>
      'Skapar passen och progressionsreglerna i din profil och frågar '
      'sedan hur programmet ska startas.';

  // Progress and records (history.dart).
  String get progress => 'Framsteg';
  String get progressEmpty => 'Avslutade pass visas här per övning.';
  String get records => 'Rekord';
  String get noRecords => 'Inga rekord än.';
  String get recordsNote =>
      'Bäst inom övningen som den utförts, jämfört bara med set med samma '
      'antal reps.';
  String bestAt(String held) => 'Bäst vid $held';
  String get best => 'Bäst';
  String get oneWorkoutSoFar => 'Ett pass hittills; ett diagram behöver två.';
}
