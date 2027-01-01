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
  String get addFood => 'Logga mat';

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
      'Inga program än. Gör ett eget med Nytt program, eller fyll i en '
      'programmall nedan.';
  String revision(Object number) => 'Version $number';
  String get start => 'Starta';
  String get blueprints => 'Programmallar';
  String get starterCatalogNote =>
      'Startkatalogen lägger till grundläggande gymutrustning och '
      'programmallar som GZCLP, med sina källor; övningarna kommer från '
      'övningsbiblioteket. Inget i din profil ändras eller tas bort.';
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

  // Food tab (food.dart).
  String items(int count) => plural(count, '$count sak', '$count saker');
  String copyMeal(String meal) => 'Kopiera $meal';
  String pasteIntoMeal(String meal) => 'Klistra in i $meal';
  String get pasteInto => 'Klistra in i';
  String get paste => 'Klistra in';
  String pasted(int count, String meal) =>
      'Klistrade in ${items(count)} i $meal.';
  String get previousDay => 'Föregående dag';
  String get nextDay => 'Nästa dag';
  String get myFoods => 'Mina livsmedel och recept';
  String get totals => 'Summa';
  String diaryStatus(String status) => switch (status) {
    'complete' => 'komplett',
    'partial' => 'ofullständig',
    'empty' => 'tom',
    _ => status,
  };
  String copied(String what) => 'Kopierat: $what';
  String get pasteHint => 'Klistra in det i en måltid den här dagen.';
  String get forgetCopied => 'Glöm den kopierade måltiden';
  String get nothingLogged => 'Inget loggat.';
  String copyOrPaste(String meal) => 'Kopiera eller klistra in $meal';

  // Quick entry and food logging (quick_entry.dart, diary_edit.dart).
  String get weighIn => 'Vägning';
  String get quickKcal => 'Snabba kcal';
  String get day => 'Dag';
  String get weight => 'Vikt';
  String get time => 'Tid';
  String get enterWeight => 'Ange din vikt.';
  String get weighInSaved => 'Vägningen sparad';
  String get healthMassNote =>
      'Kroppsvikt för hälsa; träningsvikten hålls separat.';
  String get add => 'Lägg till';
  String get enterEnergy => 'Ange energin.';
  String get addedToDiary => 'Loggat i dagboken';
  String get energy => 'Energi';
  String get macroHint => 'Lämna ett makro tomt om du inte vet det.';
  String nutrient(String id) => switch (id) {
    'energy' => 'Energi',
    'fat' => 'Fett',
    'saturated-fat' => 'varav mättat fett',
    'carbohydrate' => 'Kolhydrat',
    'sugars' => 'varav sockerarter',
    'fibre' => 'Fiber',
    'protein' => 'Protein',
    'salt' => 'Salt',
    'water' => 'Vatten',
    _ => prettyId(id),
  };
  String get carbsShort => 'Kolhydr.';
  String addFoodOn(String day) => 'Logga mat · $day';
  String get readLabel => 'Läs av en näringsdeklaration';
  String get lookUpBarcode => 'Slå upp en streckkod';
  String get searchFoods =>
      'Sök bland dina livsmedel och i livsmedelsdatabasen';
  String get typeTwoLetters => 'Skriv minst två bokstäver för att söka.';
  String get noMatches => 'Inga träffar. Prova färre eller kortare ord.';
  String get yourFood => 'Ditt livsmedel';
  String get yourRecipeLower => 'ditt recept';
  String get yourFoodLower => 'ditt livsmedel';
  bool get showEnglishFoodNames => false;
  String get datasetCredit => 'Livsmedelsdatabas: Livsmedelsverket, CC BY 4.0.';
  String batchPortion(Object count) => 'Portion (1/$count)';
  String get wholeRecipe => 'Hela receptet';
  String get enterAmount => 'Ange en mängd.';
  String foodAdded(String name) => '$name loggat';
  String get amount => 'Mängd';
  String get portions => 'Portioner';
  String get entryUpdated => 'Posten uppdaterad';
  String get deleteEntryTitle => 'Ta bort posten?';
  String removedFromDiary(String name) => '$name tas bort ur dagboken.';
  String get entryDeleted => 'Posten borttagen';
  String get entryChangedElsewhere =>
      'Posten ändrades någon annanstans; stäng och öppna den igen.';
  String get deleteEntry => 'Ta bort posten';

  // My foods and recipes (my_foods.dart).
  String get importSharedRecipe => 'Importera ett delat recept';
  String get recipes => 'Recept';
  String get foods => 'Livsmedel';
  String get noRecipesYet =>
      'Inga recept än. Ett recept kombinerar dina livsmedel, gärna som en '
      'sats delad i portioner.';
  String get noFoodsYet =>
      'Inga livsmedel än. Lägg till ett från en förpackning, eller logga ett '
      'från databasen för att spara en kopia här.';
  String revisionLower(Object number) => 'version $number';
  String foodSource(String kind) => switch (kind) {
    'label' => 'från en förpackning',
    'dataset' => 'från livsmedelsdatabasen',
    'lookup' => 'uppslaget',
    _ => kind,
  };
  String get food => 'Livsmedel';
  String get foodHint => 'näringsvärden från förpackningen, per 100 g eller ml';
  String get foodFromPhoto => 'Livsmedel från ett foto av förpackningen';
  String get foodFromPhotoHint =>
      'läses av på telefonen; du kontrollerar varje värde';
  String get recipe => 'Recept';
  String get recipeHint => 'gjort av dina livsmedel';
  String get fileTooLarge => 'Filen är för stor.';
  String get notASharedRecipe => 'Det här är inget delat recept.';
  String get openRecipesHere =>
      'BodyTMI öppnar delade recept och program här; återställ säkerhetskopior under Mer.';
  String get importSharedRecipeTitle => 'Importera delat recept';
  String importNew(String names) => 'Nytt: $names';
  String importUnchanged(String names) =>
      'Finns redan bland dina livsmedel: $names';
  String importChanged(String names) =>
      'Uppdateras från en tidigare import: $names';
  String importConflict(String names) =>
      'Kan inte importera: $names krockar med dina livsmedel.';
  String get import => 'Importera';
  String get importedIntoMyFoods =>
      'Importerat till Mina livsmedel och recept.';
  String get nameFood => 'Ge livsmedlet ett namn.';
  String get enterAtLeastEnergy => 'Ange åtminstone energin.';
  String get portionNeedsAmount =>
      'Varje portion behöver ett namn och en mängd.';
  String get reviewFood => 'Granska livsmedel';
  String get newFood => 'Nytt livsmedel';
  String get name => 'Namn';
  String get per100g => 'per 100 g';
  String get per100ml => 'per 100 ml';
  String get valuesPer100g => 'Värden per 100 g';
  String get valuesPer100ml => 'Värden per 100 ml';
  String fromOpenFoodFacts(String url, String notes) =>
      'Från Open Food Facts$url. Jämför med förpackningen innan du '
      'sparar. $notes';
  String get asPrinted =>
      'Som det står på förpackningen. Lämna ett värde tomt om det inte '
      'anges; det är då okänt, inte noll.';
  String get removePortion => 'Ta bort portion';
  String get addPortion => 'Lägg till portion';
  String get newRevisionNote =>
      'Att spara skapar en ny version; loggade poster behåller den de '
      'använde.';
  String savedName(String name) => '$name sparat';
  String get nameRecipe => 'Ge receptet ett namn.';
  String get addOneIngredient => 'Lägg till minst en ingrediens.';
  String howMuchGoesIn(String name) => 'Ange hur mycket $name som ingår.';
  String get batchNeeds =>
      'Satsen behöver sin tillagade vikt, och portionerna som ett '
      'heltal.';
  String get portionNeedsWeight =>
      'Varje portion behöver ett namn och en vikt.';
  String get savedRecipeFile =>
      'Sparat. Mottagaren importerar det under Mina livsmedel och recept.';
  String get newRecipe => 'Nytt recept';
  String get shareRecipe => 'Dela recept';
  String get saveRecipeFile => 'Spara receptet som en fil';
  String get ingredients => 'Ingredienser';
  String get count => 'Antal';
  String get removeIngredient => 'Ta bort ingrediens';
  String get addIngredient => 'Lägg till ingrediens';
  String get batchOptional => 'Sats (valfritt)';
  String get batchNote =>
      'Väg den tillagade rätten för att logga efter vikt, eller dela den i '
      'lika stora portioner.';
  String get cookedWeight => 'Tillagad vikt';
  String get namedPortionsOptional => 'Namngivna portioner (valfritt)';
  String get namedPortionsNote =>
      'Till exempel 1 skiva = 39 g. Logga receptet, eller använd det i ett '
      'annat recept, som ett antal av dessa. ”Hela receptet” finns alltid.';
  String get nutrition => 'Näringsvärde';
  String wholeNutrition(String text) => 'Hela: $text';
  String portionNutrition(String text) => 'Portion: $text';
  String get nutritionNote =>
      'Från den sparade versionen; ofullständiga värden utelämnar '
      'ingredienser som saknar dem.';
  String get partialSuffix => ' (ofullständigt)';
  String get unknown => 'okänt';
  String get typeTwoLettersDatabase =>
      'Skriv minst två bokstäver för att söka i livsmedelsdatabasen.';
  String get openFoodFactsUnreachable =>
      'Det gick inte att nå Open Food Facts.';
  String get barcodeDigits => 'En streckkod har 6 till 14 siffror.';
  String get barcode => 'Streckkod';
  String get scanWithCamera => 'Skanna med kameran';
  String get barcodePrivacy =>
      'Skickar bara det här numret till Open Food Facts (openfoodfacts.org). '
      'Inget sparas förrän du har granskat resultatet. Skanning läser koden '
      'på telefonen (Google ML Kit, på enheten); att skriva den kräver ingen '
      'kamera.';
  String get lookUp => 'Slå upp';
  String get scanBarcode => 'Skanna en streckkod';
  String get cameraDenied =>
      'Kameran fick inte användas. Skriv streckkoden i stället, eller '
      'tillåt kameran i inställningarna.';
  String get cameraFailed =>
      'Kameran kunde inte starta. Skriv streckkoden i stället.';
  String get pointCamera => 'Rikta kameran mot streckkoden.';

  // Label photos (label_photo.dart).
  String get takePhoto => 'Ta ett foto';
  String get takePhotoHint => 'av näringstabellen, rakt framifrån';
  String get choosePicture => 'Välj en bild';
  String get choosePictureHint => 'ett foto eller en skärmbild du redan har';
  String get noTableFound =>
      'Ingen näringstabell hittades. Prova ett skarpare foto, rakt '
      'framifrån, med bara tabellen i bild.';
  String labelCheck(String id) => switch (id) {
    'energy-units' => 'kJ och kcal stämmer överens',
    'energy-macros' => 'Energin stämmer med fett, kolhydrat och protein',
    'saturated-fat-within-fat' => 'Mättat fett ryms i fettet',
    'sugars-within-carbohydrate' => 'Sockerarter ryms i kolhydraten',
    'total-mass' => 'Mängderna blir högst 100 g',
    _ => id,
  };
  String get readFromPhoto => 'Avläst från ett foto';
  String get labelMismatch =>
      'Några siffror stämmer inte ihop: en siffra lästes troligen fel. '
      'Jämför varje värde med förpackningen.';
  String get labelConsistent =>
      'Jämför varje värde med förpackningen innan du sparar; siffrorna '
      'stämmer ihop.';
  String get labelNoBasis =>
      'Fotot visade inte ”per 100 g” eller ”per 100 ml”; välj nedan.';
  String labelMissing(String nutrients) =>
      'Hittades inte: $nutrients. Fyll i det förpackningen anger; lämna '
      'resten tomt.';

  // Food additions.
  String get portion => 'Portion';

  // Nutrient names inside a sentence.
  String nutrientInText(String id) => switch (id) {
    'saturated-fat' => 'mättat fett',
    'sugars' => 'sockerarter',
    _ => nutrient(id).toLowerCase(),
  };

  // Body (body.dart, body_detail.dart).
  String bodyFatSource(String id) => switch (id) {
    'navy' => 'Navy',
    'navy-tape' => 'Navy (måttband)',
    'mean' => 'medel',
    'bia' => 'BIA-våg',
    'caliper' => 'Kalipermätning',
    'dexa' => 'DEXA-mätning',
    'source' => 'källa',
    _ => id,
  };
  String get mass => 'Vikt';
  String get trendHealth => 'trend · hälsa';
  String get weighInForTrend => 'Väg dig några dagar för att se en trend.';
  String weighInDays(int count) =>
      plural(count, '1 dag med vägning', '$count dagar med vägning');
  String get composition => 'Sammansättning';
  String get bodyFat => 'Kroppsfett';
  String get fatFreeMass => 'Fettfri massa';
  String get waistToHeight => 'Midja/längd';
  String get stepsLast7 => 'Steg · senaste 7 dagarna';
  String get noStepsYet => 'Inga steg än.';
  String get unavailable => 'saknas';
  String stepsTotal(String total) => 'Totalt $total · idag kan öka';
  String get heartRate => 'Puls';
  String get dailyLowest4Weeks => 'dagens lägsta · 4 veckor';
  String heartSummary(String day, String low, String mean, String high) =>
      '$day: lägst $low · medel $mean · högst $high';
  String get bodyFatFrom => 'Kroppsfett från';
  String get weeks4 => '4 v';
  String get weeks12 => '12 v';
  String get year1 => '1 år';
  String get stepsTitle => 'Steg';
  String get perDay => 'Per dag';
  String get dailyAveragePerWeek => 'Dagligt snitt per vecka';
  String get noStepsInPeriod => 'Inga steg under perioden.';
  String get stepsADay => 'steg om dagen';
  String stepsAverageNote(int known, int days) =>
      'Snitt av de $known av $days dagar med ett värde; dagar utan värde '
      'utelämnas, de räknas inte som noll.';
  String mostOn(String count, String day) => 'Flest: $count den $day';
  String get recentDays => 'Senaste dagarna';
  String get dailyLowest => 'Dagens lägsta';
  String get noHeartRateInPeriod => 'Ingen puls under perioden.';
  String get bpmOnAverage => 'slag/min i snitt';
  String heartAverageNote(int days, String lowest) =>
      'Medel av varje dags lägsta under $days dagar; lägst $lowest.';
  String get heartChartNote =>
      'stark linje: dagens lägsta, svag linje: dagens medel';
  String get lowest => 'lägst';
  String get meanLower => 'medel';
  String get highest => 'högst';
  String get noDaysYet => 'Inga dagar än.';

  // Sleep (sleep.dart).
  String get logSleep => 'Logga sömn';
  String get last14Nights => 'Senaste 14 nätterna';
  String planTimes(String sleep, String wake) => 'plan $sleep–$wake';
  String get averages4Weeks => 'Snitt · 4 veckor';
  String nightsOf(Object logged, Object total) => '$logged av $total nätter';
  String get noNights4Weeks => 'Inga nätter loggade de senaste fyra veckorna.';
  String get asleepToAwake =>
      'från insomning till uppvaknande, bara loggade nätter';
  String get fellAsleep => 'Somnade';
  String get wokeUp => 'Vaknade';
  String get midpoint => 'Mittpunkt';
  String get quality => 'Kvalitet';
  String get regularity => 'Regelbundenhet';
  String get markDaysBelow => 'Markera dagar i följd som kompletta nedan.';
  String get nights => 'Nätter';
  String get noSleep2Weeks => 'Ingen sömn loggad de senaste två veckorna.';
  String get napPrefix => 'Tupplur · ';
  String get daylightToday => 'Dagsljus idag';
  String get setLocation => 'Ange plats';
  String get change => 'Ändra';
  String get setLocationHint =>
      'Ange din plats för att se soluppgång, solnedgång och skymning.';
  String get sunriseSunset => 'Soluppgång → solnedgång';
  String get civilTwilight => 'Borgerlig skymning';
  String get sunAbove => 'Solen över horisonten';
  String get enterLocation => 'Ange latitud, longitud och tidszon.';
  String get location => 'Plats';
  String get locationNote =>
      'Används bara på telefonen för dagsljus och sömnens regelbundenhet. '
      'Decimala grader; tidszon som ett IANA-namn, till exempel '
      'Europe/Stockholm.';
  String get schedule => 'Schema';
  String get set => 'Ange';
  String get noSchedule => 'Inga planerade sömn- och vakentider än.';
  String get sleepToWake => 'Sömn → vaken';
  String get plannedSleepTime => 'Planerad sovtid';
  String get plannedWakeTime => 'Planerad vakentid';
  String scheduleFromToday(String sleep, String wake) =>
      'Schema $sleep–$wake från idag';
  String get deleteSleepTitle => 'Ta bort sömnen?';
  String get sleepDeleted => 'Sömnen borttagen';
  String get nap => 'Tupplur';
  String get night => 'Natt';
  String get sleepUpdated => 'Sömnen uppdaterad';
  String get sleepSaved => 'Sömnen sparad';
  String get completeDays => 'Kompletta dagar';
  String get completeDaysNote =>
      'Markera en dag när all sömn och alla tupplurar som berör den är '
      'loggade; tiden utanför räknas då som vaken. Omarkerade dagar förblir '
      'okända.';
  String markDaysBothNights(int count) => plural(
    count,
    'Markera dagen där båda nätterna är loggade',
    'Markera de $count dagarna där båda nätterna är loggade',
  );

  // Journal (journal.dart).
  String journalMeasure(String id) => switch (id) {
    'mood' => 'Humör',
    'energy-level' => 'Energi',
    'symptom' => 'Symtom',
    'pain' => 'Smärta',
    'illness' => 'Sjukdom',
    _ => id,
  };
  (String, String) journalAnchors(String id) => switch (id) {
    'mood' => ('mycket dåligt', 'mycket bra'),
    'energy-level' => ('utmattad', 'full av energi'),
    'symptom' => ('inga', 'värsta tänkbara'),
    'pain' => ('ingen smärta', 'värsta tänkbara'),
    _ => ('lågt', 'högt'),
  };
  String painChoice(String id) => switch (id) {
    'left' => 'vänster',
    'right' => 'höger',
    'both' => 'båda',
    'none' => 'inte alls',
    'minor' => 'lite',
    'limits-activity' => 'begränsar aktivitet',
    'prevents-activity' => 'hindrar aktivitet',
    _ => id.replaceAll('-', ' '),
  };
  String get last14Days => 'Senaste 14 dagarna';
  String get dailyMean010 => 'dagsmedel, 0–10';
  String get logTwoDays => 'Logga två dagar för att se en linje.';
  String get entries => 'Poster';
  String get nothingInJournal => 'Inget i dagboken på två veckor.';
  String illnessUntil(String name, String day) => 'Sjukdom · $name till $day';
  String get savedToJournal => 'Sparat i dagboken';
  String get rightNow => 'Just nu';
  String get notSet => 'inte angivet';
  String get chooseRating => 'Välj ett värde.';
  String get nameSite => 'Ange var, t.ex. ländrygg.';
  String get nameIt => 'Ge det ett namn, t.ex. huvudvärk.';
  String get endAfterStart => 'Slutet ska vara efter början.';
  String get where => 'Var';
  String get what => 'Vad';
  String get painHint => 'ländrygg, vänster knä…';
  String get illnessHint => 'förkylning, influensa…';
  String get symptomHint => 'huvudvärk, illamående…';
  String get howBad => 'Hur ont';
  String get rating => 'Värde';
  String get side => 'Sida';
  String get howMuchLimits => 'Hur mycket det begränsar dig';
  String get started => 'Började';
  String get ended => 'Slutade';
  String get stillIll => 'Fortfarande sjuk? Ange idag och förläng senare.';

  // Practices (practice.dart).
  String practicePhase(String id) => switch (id) {
    'inhale' => 'Andas in',
    'hold-in' => 'Håll',
    'exhale' => 'Andas ut',
    'hold-out' => 'Håll',
    _ => prettyId(id),
  };
  String practiceKind(String id) => switch (id) {
    'breathing' => 'andning',
    'meditation' => 'meditation',
    'deep-rest' => 'djup vila',
    'practice' => 'övning',
    _ => id.replaceAll('-', ' '),
  };
  String boxBreathingName(Object seconds) => 'Boxandning ($seconds s per sida)';
  String get inProgressTitle => 'Pågår';
  String get boxBreathing => 'Boxandning';
  String get boxBreathingNote =>
      'Lika långa in- och utandningar med uppehåll emellan, fem minuter om '
      'dagen (Balban m.fl., Cell Reports Medicine 2023).';
  String get addBoxBreathing => 'Lägg till boxandning';
  String get recentSessions => 'Senaste passen';
  String get noPracticeSessions => 'Inga övningspass på två veckor.';
  String get openEnded => 'utan tidsgräns';
  String get logWithoutTimer => 'Logga utan timer';
  String get changeTiming => 'Ändra tider';
  String get beforeYouStart => 'Innan du börjar';
  String get minutesEndingNow => 'Minuter, som slutar nu';
  String get log => 'Logga';
  String get low => 'lågt';
  String get high => 'högt';
  String get abandonTitle => 'Avbryta övningen?';
  String get nothingRecorded => 'Ingenting sparas för den.';
  String get abandon => 'Avbryt övningen';
  String get interrupted => 'Avbruten';
  String get interruptedNote =>
      'Appen stängdes medan övningen pågick. Återställ den för att behålla '
      'tiden hittills.';
  String get recover => 'Återställ';
  String get done => 'Klar';
  String soFar(String time) => '$time hittills';
  String left(String time) => '$time kvar';
  String get notesOptional => 'Anteckningar (valfritt)';
  String saveTime(String time) => 'Spara $time';
  String get endNow => 'Avsluta nu';
  String secondsPerSide(int seconds) =>
      '$seconds s per sida · ett andetag ${seconds * 4} s';
  String get boxSetupNote =>
      'Studien använde 5 minuter om dagen; 4 s per sida är vanligt. '
      'Inandning, uppehåll, utandning och uppehåll är alltid lika långa.';

  // Goals, routines, trials and reviews (goals.dart).
  String metricPreset(String id) => switch (id) {
    'steps' => 'Steg per dag',
    'body-mass' => 'Kroppsvikt (trend)',
    'sleep-period' => 'Sömn, insomning till uppvaknande',
    'sleep-quality' => 'Sömnkvalitet',
    'energy-eaten' => 'Energiintag',
    'protein-eaten' => 'Proteinintag',
    'practice-minutes' => 'Övningsminuter',
    'training-sessions' => 'Träningspass',
    'mood' => 'Humör',
    'energy-level' => 'Energinivå',
    _ => id,
  };
  String metricUnit(String unit) => switch (unit) {
    'steps' => 'steg',
    'sessions' => 'pass',
    _ => unit,
  };
  String aggregate(String id) => switch (id) {
    'daysMet' => 'Dagar då målet nås',
    'mean' => 'Snitt under perioden',
    'latest' => 'Senaste värdet',
    'sum' => 'Summa under perioden',
    'min' => 'Lägsta dagen',
    'max' => 'Högsta dagen',
    _ => id,
  };
  String goalStatus(String id) => switch (id) {
    'met' => 'nått',
    'not-met' => 'inte nått',
    'unknown' => 'okänt',
    'active' => 'aktivt',
    'achieved' => 'uppnått',
    'abandoned' => 'avbrutet',
    'in-progress' => 'pågår',
    _ => id.replaceAll('-', ' '),
  };
  String trialDecision(String id) => switch (id) {
    'keep' => 'behåll',
    'adjust' => 'justera',
    'stop' => 'sluta',
    'unclear' => 'oklart',
    _ => id,
  };
  String get addGoal => 'Lägg till mål';
  String get addRoutine => 'Lägg till rutin';
  String get addTrial => 'Lägg till försök';
  String get addReview => 'Lägg till utvärdering';
  String get goals => 'Mål';
  String get trials => 'Försök';
  String get reviews => 'Utvärderingar';
  String get noReviewsYet =>
      'Inga utvärderingar än. En utvärdering är en namngiven samling '
      'dagliga mått som du tittar på tillsammans, t.ex. varje söndag.';
  String get fromDietPlan => 'Från din kostplan';
  String get planTarget => 'Planens mål';
  String get noGoalsYet =>
      'Inga mål än. Ett mål följer ett dagligt mått under en period; dagar '
      'utan data är okända, inte misslyckade.';
  String fromDate(String day) => 'från $day';
  String daysMetOf(Object met, Object known, Object days) =>
      '$met av $known kända dagar nådda ($days dagar)';
  String noDataKnown(Object known) => 'Inga data än ($known kända dagar)';
  String nowOver(String value, Object known) =>
      'Nu $value under $known kända dagar';
  String get noRoutinesYet => 'Inga rutiner än.';
  String get routinesNote =>
      'Rutiner är klara när det som visar dem är loggat (en promenad, en '
      'övning, en vägning) eller, för bockar, när du bockar av dem. En '
      'ologgad dag är inte en missad dag; det finns inga sviter.';
  String routinePractice(String id) => 'övning $id';
  String routineActivity(String category) => 'aktivitet: $category';
  String routineLog(String measure) => 'logga $measure';
  String get tickWhenDone => 'bocka av när klar';
  String get noTrialsYet =>
      'Inga försök än. Ett försök jämför en utgångsperiod med en period då '
      'du gör något annorlunda.';
  String get trial => 'Försök';
  String concluded(String decision) => 'Avslutat · $decision';
  String trialPeriods(String action, String baseline, String trial) =>
      '$action · utgångsläge $baseline, försök $trial';
  String noDataDays(Object known, Object days) =>
      'inga data ($known/$days dagar)';
  String meanDays(String mean, Object known, Object days) =>
      '$mean ($known/$days dagar)';
  String baselineToTrial(String baseline, String trial) =>
      'utgångsläge $baseline → försök $trial';
  String difference(String value) => ' · skillnad $value';
  String get concludeEllipsis => 'Avsluta…';
  String get chooseDecision => 'Välj vad du bestämde.';
  String get concludeTrial => 'Avsluta försöket';
  String get conclude => 'Avsluta';
  String get goalNeedsNameTarget => 'Ge målet ett namn och ett målvärde.';
  String get goalAdded => 'Målet tillagt';
  String get goalUpdated => 'Målet uppdaterat';
  String get goal => 'Mål';
  String get newGoal => 'Nytt mål';
  String get goalNameHint => 't.ex. 8 000 steg';
  String get measure => 'Mått';
  String get judgedBy => 'Bedöms efter';
  String get atLeast => 'minst';
  String get atMost => 'högst';
  String get target => 'Mål';
  String get from => 'Från';
  String get nameRoutine => 'Ge rutinen ett namn.';
  String get namePracticeId => 'Ange övningens id, t.ex. box-breathing.';
  String get nameActivityCategory =>
      'Ange aktivitetens kategori, t.ex. outdoor-light.';
  String get minutesWholeNumber =>
      'Minuter efter uppvaknandet ska vara ett heltal.';
  String get routineAdded => 'Rutinen tillagd';
  String get newRoutine => 'Ny rutin';
  String get routineNameHint => 't.ex. Morgonpromenad i dagsljus';
  String get tick => 'Bock';
  String get activity => 'Aktivitet';
  String get practiceId => 'Övningens id';
  String get activityCategory => 'Aktivitetskategori';
  String get dueAt => 'Klockan';
  String get writeQuestion => 'Skriv frågan och vad du ska ändra.';
  String get chooseMeasureToCompare => 'Välj minst ett mått att jämföra.';
  String get baselineBeforeTrial =>
      'Utgångsperioden kommer före försöksperioden.';
  String get trialAdded => 'Försöket tillagt';
  String get newTrial => 'Nytt försök';
  String get question => 'Fråga';
  String get questionHint =>
      'Sover jag bättre om sista kaffet dricks tidigare?';
  String get whatYouChange => 'Vad du ändrar under försöket';
  String get whatYouChangeHint => 'Sista kaffet före 13:00';
  String get baselineFrom => 'Utgångsläge från';
  String get trialFrom => 'Försök från';
  String get trialUntil => 'Försök till';
  String get compare => 'Jämför';
  String get trialNote =>
      'Ett försök beskriver vad som hände under varje period. Årstider, '
      'rutiner och förväntningar skiljer sig också, så det bevisar ingen '
      'effekt.';
  String get editReview => 'Redigera utvärdering';
  String daysCount(int count) => '$count dagar';
  String noDataOnDays(Object days) => 'Inga data någon av $days dagar';
  String meanValue(String value) => 'Medel $value';
  String daysKnown(Object known, Object days) => '$known av $days dagar kända';
  String get nameReview => 'Ge utvärderingen ett namn.';
  String get chooseMeasure => 'Välj minst ett mått.';
  String get reviewAdded => 'Utvärderingen tillagd';
  String get reviewUpdated => 'Utvärderingen uppdaterad';
  String get newReview => 'Ny utvärdering';
  String get reviewNoun => 'Utvärdering';
  String get reviewNameHint => 't.ex. Veckoavstämning';
  String get measures => 'Mått';
  String alsoKept(String names) => 'Behålls också: $names';
  String get notificationsDenied =>
      'Aviseringar är inte tillåtna för BodyTMI; tillåt dem i telefonens '
      'inställningar för att få påminnelser.';
  String remindersScheduled(int count) => plural(
    count,
    '1 påminnelse de närmaste 7 dagarna.',
    '$count påminnelser de närmaste 7 dagarna.',
  );
  String get remindRoutines => 'Påminn mig när rutiner ska göras';
  String get remindNote =>
      'Bara på den här telefonen. En rutin som redan är gjord påminns inte.';

  // Diet plan (diet_plan.dart).
  String programmeField(String key, String english) => switch (key) {
    'deficit' => 'Underskott under underhåll',
    'proteinPerKg' => 'Protein, g per kg kroppsvikt',
    'activity' => 'Aktivitet',
    'carbohydrate' =>
      'Kolhydrat per ${english.contains('ERFL') ? 'ERFL' : 'RFL'}-dag',
    'fat' => 'Fett per ${english.contains('ERFL') ? 'ERFL' : 'RFL'}-dag',
    'breakActivity' => 'Aktivitet under pauser',
    'breakDays' => 'Dagar dietpaus (7–14)',
    'dietDays' => 'Dietdagar före pausen (11–12)',
    'refeedDays' => 'Påfyllningsdagar (2–3)',
    'refeedCarbohydratePerKg' =>
      'Kolhydrat vid påfyllning, g per kg fettfri massa (12–16)',
    'dietWeeks' => 'Dietveckor',
    'refeedCarbohydratePerLb' =>
      'Kolhydrat vid veckans påfyllning, g per lb fettfri massa (1,5–3)',
    'walking' => 'Promenad per ERFL-dag',
    'afterDays' => 'Dagar med normal kost efteråt (1–28)',
    'pattern' => 'Mönster (underhålls-:RFL-dagar)',
    'arrangement' => 'Dagarnas ordning, M och R',
    'fatPerLb' => 'Fett på underhållsdagar, g per lb (0,25–0,5)',
    'maintenanceAdjustment' =>
      'Energiändring på underhållsdagar (−0,1 till 0,1)',
    'fullVolumeTrainingDays' => 'Dagar med full träningsvolym per vecka',
    _ => key,
  };
  String programmeChoice(String value) => switch (value) {
    'inactive' => 'inaktiv',
    'aerobic' => 'kondition',
    'weights' => 'styrketräning',
    'none' => 'ingen',
    'sedentary' => 'stillasittande',
    'light' => 'lätt',
    'moderate' => 'måttlig',
    'very' => 'mycket aktiv',
    'extreme' => 'extrem',
    _ => value,
  };
  (String, String) bwpWork(String id, (String, String) english) => switch (id) {
    'very-light' => (
      'Mycket lätt',
      'Sitter vid datorn eller ett skrivbord större delen av dagen.',
    ),
    'light' => (
      'Lätt',
      'Lätt industriarbete, försäljning eller kontorsarbete med lätta '
          'sysslor.',
    ),
    'moderate' => (
      'Måttlig',
      'Städning, köksarbete eller att dela ut post till fots eller på '
          'cykel.',
    ),
    'heavy' => ('Tung', 'Tungt industriarbete, byggarbete eller jordbruk.'),
    _ => english,
  };
  (String, String) bwpLeisure(String id, (String, String) english) =>
      switch (id) {
        'very-light' => ('Mycket lätt', 'Nästan ingen aktivitet alls.'),
        'light' => (
          'Lätt',
          'Promenader, lugn cykling eller trädgårdsarbete ungefär en gång i '
              'veckan.',
        ),
        'moderate' => (
          'Måttlig',
          'Regelbunden aktivitet minst en gång i veckan, t.ex. promenader, '
              'cykling (även till jobbet) eller trädgårdsarbete.',
        ),
        'active' => (
          'Aktiv',
          'Regelbundna aktiviteter mer än en gång i veckan, t.ex. rask '
              'promenad, cykling eller sport.',
        ),
        'very-active' => (
          'Mycket aktiv',
          'Ansträngande aktiviteter flera gånger i veckan.',
        ),
        _ => english,
      };
  String get noGoalsLower => 'inga mål';
  String get yourOwnCycle => 'Egen cykel';
  String get startAPlan => 'Starta en plan';
  String get maintenanceEnergy => 'Underhållsenergi';
  String get chooseMethod => 'Välj metod';
  String get kcalADay => 'kcal om dagen';
  String get chooseMethodHint =>
      'Välj hur energin du gör av med per dag ska uppskattas; program och '
      'utvärderingar använder den.';
  String get notAvailable => 'Inte tillgängligt.';
  String get plan => 'Plan';
  String category(Object number) => 'kategori $number';
  String since(String day) => 'sedan $day';
  String planTargetLine(String measure, String relation, String value) =>
      'Mål: $measure $relation $value';
  String get massLower => 'vikt';
  String get bodyFatLower => 'kroppsfett';
  String get setTarget => 'Ange mål';
  String get endPlanTitle => 'Avsluta planen?';
  String get endPlan => 'Avsluta planen';
  String get dietRun => 'Dietomgång';
  String ownCycle(String id) => 'Egen cykel: $id';
  String endBeforeProgramme(String since) =>
      '$since. Avsluta den innan du startar en programplan.';
  String get endRunTitle => 'Avsluta dietomgången?';
  String get endRun => 'Avsluta omgången';
  String get endsAfterToday =>
      'Den slutar efter idag. Idag och tidigare dagar behåller sina mål.';
  String get end => 'Avsluta';
  String trendFinding(
    String from,
    String to,
    String period,
    String lost,
    String planned,
  ) =>
      'Trend $from → $to kg ($period): minskade $lost kg, planen räknade '
      'med $planned kg.';
  String targetFinding(String status) => 'Mål: $status.';
  String proposedChanges(int count) => count == 0
      ? 'Inga nya ändringar föreslås.'
      : plural(
          count,
          '1 ny ändring föreslås nedan.',
          '$count nya ändringar föreslås nedan.',
        );
  String proposed(String kind) => 'Förslag: $kind';
  String get acceptFromToday => 'Godkänn från idag';
  String get next7Days => 'Kommande 7 dagar';
  String get noDayType => 'Ingen dagtyp';
  String activityTimes(Object pal) => ' × aktivitet $pal';
  String adjusted(Object value) => ', justerat $value';
  String enteredKcal(Object value) => 'Angivet: $value kcal';
  String get enterMaintenance => 'Ange din underhållsenergi.';
  String get enterActivityFactor => 'Ange en aktivitetsfaktor från 1 till 3.';
  String get methodSaved => 'Metoden för underhållsenergi sparad';
  String get enter => 'Ange';
  String get activityFactor13 => 'Aktivitetsfaktor (1–3)';
  String get estimateFromWork => 'Uppskatta från arbete och fritid';
  String get mifflinNote =>
      'Viloenergi från vikt, längd, ålder och kön, gånger '
      'aktivitetsfaktorn (ungefär 1,4 för stillasittande arbete, 1,6 aktiv).';
  String get katchNote =>
      'Viloenergi från fettfri massa (kräver en källa för kroppsfett), '
      'gånger aktivitetsfaktorn.';
  String get appliesFromToday =>
      'Gäller från idag; tidigare dagar behåller sin metod.';
  String get enterValue => 'Ange ett värde.';
  String get planTargetReviewNote =>
      'En utvärdering föreslår att planen avslutas när trenden når målet; '
      'inget avslutas av sig självt.';
  String fieldWholeNumber(String label) => '$label ska vara ett heltal.';
  String get planStarted => 'Planen har startat';
  String dietRunOpen(String id) =>
      'Dietomgången $id pågår fortfarande; bara en kan pågå åt gången. '
      'Avsluta den på Kostplan först.';
  String dietCategoryNow(Object category) =>
      'Din dietkategori nu: $category (efter kroppsfett).';
  String get startDate => 'Startdatum';
  String get preview => 'Förhandsgranska';
  String get notReady => 'Inte klart';
  String get inputsMissing => 'Några uppgifter saknas.';
  String get dayTypes => 'Dagtyper';
  String get estimate => 'Uppskattning';
  String simulationLine(Object days, String mass, String fat, String lean) =>
      'Under $days dagar: $mass kg (fett $fat, fettfritt $lean).';
  String get noSimulation => 'Ingen simulering.';
  String fatPerWeek(String label, String lb) => '$label $lb lb fett i veckan.';
  String get also => 'Dessutom';
  String get usePlanSteps => 'Använd planens stegmål';
  String pauseRun(String id) => 'Pausa träningsomgången $id';
  String get training => 'Träning';
  String get startPlan => 'Starta planen';
  String get activityFactor => 'Aktivitetsfaktor';
  String get bwpNote =>
      'Som i NIDDK:s Body Weight Planner: vanliga värden ligger mellan 1,4 '
      '(stillasittande) och 2,5 (mycket aktiv).';
  String get atWorkOrSchool => 'På jobbet eller i skolan';
  String get inLeisure => 'På fritiden';
  String get use => 'Använd';

  // Gyms and equipment (gyms.dart).
  String get oneSide => 'en sida';
  String rangeSettings(String from, String to, String step) =>
      '$from–$to i steg om $step';
  String tickSettings(int count, String unit) => '$count lägen ($unit)';
  String get noLoadSettings => 'inga belastningslägen';
  String get noGymsYet =>
      'Inga gym eller utrustning än. Lägg till platserna där du tränar och '
      'stänger, hantlar och maskiner där; viktskivekalkylatorn och passen '
      'använder sedan det som faktiskt finns.';
  String get editGym => 'Redigera gym';
  String get noEquipmentHere => 'Ingen utrustning här än.';
  String get preferred => 'föredragen';
  String get setupNote => 'Inställningsanteckning';
  String get gym => 'Gym';
  String get equipment => 'Utrustning';
  String get equipmentHint => 'en stång, ett par hantlar, en maskin…';
  String get nameGym => 'Ge gymmet ett namn.';
  String get gymAdded => 'Gymmet tillagt';
  String get gymUpdated => 'Gymmet uppdaterat';
  String get newGym => 'Nytt gym';
  String get gymNameHint => 't.ex. Hemma, Stadsgymmet';
  String get nameKind => 'Ange vilken sorts utrustning.';
  String get enterTare => 'Ange stångens eller handtagets vikt (0 om ingen).';
  String get plateNeedsMassCount =>
      'Varje viktskiva behöver en vikt och ett antal.';
  String get addOnePlate => 'Lägg till minst en viktskiva.';
  String get enterSelector => 'Ange lättaste läget, steget och antal lägen.';
  String get equipmentAdded => 'Utrustningen tillagd';
  String get equipmentUpdated => 'Utrustningen uppdaterad';
  String get newEquipment => 'Ny utrustning';
  String get kind => 'Sort';
  String get newKind => 'Ny sort…';
  String get kindOfEquipment => 'Sorts utrustning';
  String get kindHint => 't.ex. Olympisk skivstång, Ställbar hantel';
  String get interchangeable => 'Utbytbar';
  String get interchangeableNote =>
      'Vilken som helst av dessa räknas som samma för historik och '
      'progression, t.ex. vanliga viktskivor eller kettlebells.';
  String get nameOptional => 'Namn (valfritt)';
  String get nameOptionalHint => 't.ex. Garagestången';
  String get settings => 'Lägen';
  String get neither => 'Inget av dem';
  String get bar => 'Stång';
  String get handle => 'Handtag';
  String get loadedTwoSides => 'Lastas på två sidor';
  String get matchingPairs => 'Viktskivorna sätts på i par.';
  String get platesTotalCount =>
      'Viktskivor (totalt antal, båda sidorna tillsammans)';
  String get plate => 'Viktskiva';
  String get removePlate => 'Ta bort viktskiva';
  String get addPlate => 'Lägg till viktskiva';
  String keepsTicks(int count) =>
      'Den har $count individuellt markerade lägen; de behålls som de '
      'är.';
  String get lightestSetting => 'Lättaste läget';
  String get numberOfSettings => 'Antal lägen';
  String get numberOfSettingsHelp =>
      'Hur många sprintlägen eller vikter det finns';
  String get step => 'Steg';
  String get selectorNote =>
      'Jämnt fördelade lägen. Exempel: ett viktmagasin med 16 plattor om '
      '6 kg är lättaste läget 6 kg, steg 6 kg, 16 lägen (6–96 kg). Ett '
      'hantelset från 2 till 40 kg i steg om 2 kg är 2 kg, 2 kg, 20 lägen.';
  String get enterTargetLoad => 'Ange en målvikt.';
  String get edit => 'Redigera';
  String get preferredHere => 'föredragen här';
  String get preferThisHere => 'Föredra den här';
  String get plateCalculator => 'Viktskivekalkylator';
  String get totalLoad => 'Total vikt';
  String tareNoun(String kind) => switch (kind) {
    'bar' => 'stång',
    'handle' => 'handtag',
    _ => 'stång och fasta delar',
  };
  String includingTare(String mass, String noun) => 'Inklusive $mass för $noun';
  String get noTareCounted => 'Ingen stång- eller handtagsvikt räknas';
  String loadArithmetic(
    String total,
    String? tare,
    String noun,
    String plates,
    String? perSide,
  ) =>
      '$total = ${tare == null ? '' : '$tare $noun + '}$plates viktskivor'
      '${perSide == null ? '' : ' ($perSide per sida)'}';
  String get calculate => 'Beräkna';
  String exactly(String mass) => 'Exakt $mass:';
  String notPossibleNearest(String mass) => '$mass går inte; närmast:';
  String notEnoughFor(String mass) =>
      'För få viktskivor för $mass; närmast lägre:';
  String belowTare(String mass, String tare) =>
      '$mass är under stångens eller handtagets $tare:';
  String get lowerSuffix => ' (lägre)';
  String get higherSuffix => ' (högre)';
  String loadLine(String plates) => 'Lasta: $plates';
  String eachSideLine(String plates) => 'Per sida: $plates';
  String sideLine(Object side, String plates) => 'Sida $side: $plates';
  String get noPlates => 'inga viktskivor';
  String get chooseExercise => 'Välj övningen.';
  String get writeNote => 'Skriv anteckningen, eller ta bort den.';
  String get setupNoteRemoved => 'Anteckningen borttagen';
  String get setupNoteSaved => 'Anteckningen sparad';
  String setupNoteAt(String gym) => 'Inställningsanteckning på $gym';
  String get noExercisesYet =>
      'Inga övningar än: publicera ett pass eller en katalogpost.';
  String get exercise => 'Övning';
  String get note => 'Anteckning';
  String get noteHint =>
      't.ex. Säkerhetsspärrar på 9, bänken på tredje markeringen';
  String get noteShownNote =>
      'Visas med övningen när ett pass startar på det här gymmet.';
  String get removeNote => 'Ta bort anteckningen';

  // Gyms additions.
  String atGym(String name) => 'På $name';

  // Gyms additions 2.
  String get interchangeableSuffix => ' (utbytbar)';

  // CSV import (csv_import.dart).
  String column(int number) => 'Kolumn $number';
  String get oneDateColumn => 'Välj exakt en datumkolumn.';
  String get atMostOneTime => 'Välj högst en tidskolumn.';
  String get oneColumnToImport => 'Välj minst en kolumn att importera.';
  String get enterTimeZone => 'Ange tidernas tidszon (t.ex. Europe/Stockholm).';
  String get nameImport => 'Ge importen ett namn.';
  String missingColumns(String columns) =>
      'Filen saknar kolumnen $columns från den sparade mappningen.';
  String deleteNamed(String name) => 'Ta bort $name?';
  String get mappingDeleteNote =>
      'Bara den sparade mappningen tas bort. Värden som redan importerats med den finns kvar.';
  String deletedMapping(String name) => 'Mappningen $name borttagen.';
  String get file => 'Fil';
  String get csvFileNote =>
      'En nedladdning från ett kalkylark (CSV) med en rad per dag: en '
      'datumkolumn och kolumner med värden som vikt eller kroppsfett. Att '
      'importera en nyare nedladdning igen lägger bara till och uppdaterar.';
  String get savedMapping => 'Sparad mappning';
  String get deleteSavedMapping => 'Ta bort sparad mappning';
  String get chooseCsvFileButton => 'Välj CSV-fil';
  String rows(int count) => plural(count, '1 rad', '$count rader');
  String get format => 'Format';
  String get separator => 'Avgränsare';
  String get tab => 'tabb';
  String get decimalMark => 'Decimaltecken';
  String get headerRow => 'Första raden är rubriker';
  String get dateFormat => 'Datumformat';
  String get importName => 'Namn på importen';
  String get columns => 'Kolumner';
  String get timeForEveryRow => 'Klockslag för varje rad (TT:MM)';
  String get bodyMassNeedsTime => 'Kroppsvikt registreras vid ett klockslag.';
  String get timeZone => 'Tidszon';
  String csvCounts(Object ok, Object blank, int errors) =>
      '$ok rader att importera · $blank tomma · $errors med fel';
  String planCounts(Object fresh, Object same, int changed, int conflicts) =>
      '$fresh nya · $same oförändrade · $changed ändrade · $conflicts konflikter';
  String rowError(Object row, Object reason) => 'Rad $row: $reason';
  String moreRows(int count) => '… och $count rader till';
  String get skipErrorRows => 'Hoppa över rader med fel';
  String updateChanged(int count) =>
      'Uppdatera $count värden som ändrats i filen';
  String get saveMapping => 'Spara mappning';
  String get updateMapping => 'Uppdatera mappning';
  String get importAs => 'Importera som';
  String get ignore => 'Hoppa över';
  String get date => 'Datum';
  String get timeOfDay => 'Klockslag';
  String get unit => 'Enhet';

  // CSV additions.
  String csvImported(Object fresh, Object changed, Object same) =>
      'Importerade $fresh nya och $changed uppdaterade värden; $same fanns redan.';
  String savedMappingNamed(String name) => 'Mappningen $name sparad.';

  // About you (profile_facts.dart) and the globe (globe.dart).
  String get birthDate => 'Födelsedatum';
  String get heightStepNumbers => 'Längd och steglängd anges som tal i cm.';
  String get locationNeedsAll =>
      'En plats behöver latitud, longitud och tidszon.';
  String get saved => 'Sparat.';
  String get aboutYouNote =>
      'Används bara på telefonen, som underlag för formler som viloenergi, '
      'Navy-uppskattningen av kroppsfett och dagsljus. Utelämna det du inte '
      'vill ange; det som behöver uppgiften säger då till.';
  String get sex => 'Kön';
  String get female => 'Kvinna';
  String get male => 'Man';
  String get notGiven => 'Inte angivet';
  String get chooseBirthDate => 'Välj födelsedatum';
  String ageYears(Object age) => ' · $age år';
  String get body => 'Kropp';
  String get height => 'Längd';
  String heightRecorded(String day) =>
      'Registrerad $day; en ändring registreras idag och den tidigare '
      'behålls.';
  String get stepLengthOptional => 'Steglängd (valfritt)';
  String get locationHint =>
      'För soluppgång, solnedgång och dagsljus. Decimala grader; norr och öster är positiva.';
  String get latitude => 'Latitud';
  String get longitude => 'Longitud';
  String get pickOnGlobe => 'Välj på jordgloben';
  String get timeZoneHint => 't.ex. Europe/Stockholm';
  String get pickLocation => 'Välj plats';
  String get tapWhereYouLive => 'Tryck där du bor';
  String get globeHelp =>
      'Dra för att vrida, nyp för att zooma. Konturer: Natural Earth.';
  String get north => 'N';
  String get south => 'S';
  String get east => 'Ö';
  String get west => 'V';

  // Backup (backup.dart), Health Connect, reminders and the lock prompt.
  String get backupAndExport => 'Säkerhetskopia och export';
  String get backupNote =>
      'En fullständig export av allt i profilen, sparad där du väljer. '
      'Kryptera den med en egen lösenfras, eller spara som vanlig JSON som '
      'alla appar kan läsa.';
  String get exportEllipsis => 'Exportera…';
  String get restoreFromExport => 'Återställ från export…';
  String fileError(String message) =>
      'Filen kunde inte läsas eller skrivas: $message';
  String exportSaved(bool encrypted, int kb) =>
      '${encrypted ? 'Krypterad' : 'Okrypterad'} export sparad ($kb kB)';
  String get fileTooLargeExport => 'Filen är större än någon BodyTMI-export.';
  String get notAnExport => 'Det här är ingen BodyTMI-exportfil.';
  String get restored =>
      'Återställt. Den tidigare profilen sparades som en återställningskopia.';
  String get replaceProfileTitle => 'Ersätta profilen?';
  String get replaceProfileBody =>
      'Allt i profilen ersätts av exporten. En återställningskopia av den '
      'nuvarande profilen sparas i appens lagring. Profilen behåller sitt '
      'eget lås.';
  String get exportEmpty => 'Exporten är tom.';
  String exportHolds(String counts) => 'Exporten innehåller $counts.';
  String get export => 'Exportera';
  String get encryptWithPassphrase => 'Kryptera med en lösenfras';
  String get exportPassphraseNote =>
      'Lösenfrasen hör bara till filen; den kan skilja sig från profilens '
      'lås. Utan den går filen inte att öppna.';
  String get plainExportNote =>
      'En okrypterad export kan läsas av alla som får filen, även '
      'molntjänster den sparas i.';
  String get encryptedExport => 'Krypterad export';
  String get exportPassphrase => 'Exportens lösenfras';
  String get open => 'Öppna';
  String get healthConnectDenied =>
      'Health Connect tillät inte att steg lästes. Du kan tillåta det i '
      'inställningarna för Health Connect.';
  String get healthConnectNoSteps =>
      'Health Connect har inga steg för de senaste 30 dagarna.';
  String get upToDate => 'Allt är uppdaterat.';
  String importedStepDays(int count) => plural(
    count,
    'Importerade steg för 1 dag.',
    'Importerade steg för $count dagar.',
  );
  String get healthConnectNote =>
      'BodyTMI läser bara antal steg från Health Connect, en summa per dag '
      'som Health Connect slår ihop dem (en telefon och ett armband räknas '
      'inte dubbelt). Ingenting skrivs till Health Connect eller skickas '
      'någonstans. Medan anslutningen finns läses de senaste dagarna igen '
      'när appen öppnas.';
  String get healthConnectUnavailable =>
      'Health Connect finns inte på telefonen. Steg kan fortfarande anges '
      'för hand eller importeras från en fil.';
  String get connectHealthConnect => 'Anslut Health Connect';
  String get importLast30 => 'Importera de senaste 30 dagarna';
  String get noStepsRecorded => 'Inga steg registrerade än.';
  String get reminderChannel => 'Påminnelser om rutiner';
  String get reminderChannelDescription => 'Dina rutiner när det är dags.';
  String get routine => 'Rutin';
  String reminderDue(String clock) => 'Kl. $clock';
  String get unlockBodyTmi => 'Lås upp BodyTMI';
  String get healthDataLocked => 'Din hälsodata är låst';

  // Device unlock failure.
  String deviceUnlockFailed(String detail) =>
      'Enhetsupplåsningen misslyckades eller avbröts. Telefonen måste ha '
      'ett skärmlås (pinkod, mönster eller lösenord). ($detail)';

  // Last leftovers.
  String loggedPractice(Object minutes, String name) =>
      'Loggade $minutes min $name';
  String get bpm => 'slag/min';

  // Setup help (help.dart).
  String get help => 'Hjälp';
  String get howToSetUp => 'Så kommer du igång';
  String get optional => 'valfritt';
  String get youAreHere => 'du är här';
  String get goThere => 'Gå dit';
  String get helpTrainingTitle => 'Komma igång med träning';
  String get helpTrainingIntro =>
      'Stegen i ordning. Bara ett program krävs; träning med kroppsvikt behöver varken gym eller utrustning.';
  String get helpGymsTitle => 'Lägg till ett gym och dess utrustning';
  String get helpGymsBody =>
      'Under Gym och utrustning lägger du till ett gym och sedan utrustningen där: en stång med sina viktskivor, ett viktmagasin och dess lägen, hantlar. Välj den sorts utrustning som programmet anger (t.ex. olympisk skivstång) så att passen kan använda den. Då får du viktskivekalkylatorn och det sparas vad du lyfte med. Du kan också lägga till utrustning som inte hör till något gym, t.ex. hemma.';
  String get helpProgramTitle => 'Skaffa ett program';
  String get helpProgramBody =>
      'Under Starta ett program lägger du antingen till startkatalogen och fyller i en programmall som GZCLP med dina startvikter, eller gör ett eget: skapa pass under Dina pass och sedan ett Nytt program som lägger dem i ordning som dagar. Program som publicerats med kommandoradsverktyget visas också här.';
  String get helpRunTitle => 'Starta programmet';
  String get helpRunBody =>
      'Tryck Starta vid ett program. Välj om det ska börja om när det tar slut och, om du har gym, var du brukar träna. Flera program kan pågå samtidigt, t.ex. styrka och kondition.';
  String get helpWorkoutTitle => 'Gör nästa pass';
  String get helpWorkoutBody =>
      'Under Träning trycker du Starta passet. Om passet använder utrustning och du har gym väljer du gymmet och vilken stång eller maskin varje övning använder, eller Inget gym. Logga sedan varje set.';
  String get helpProgressionTitle => 'Granska progressionen';
  String get helpProgressionBody =>
      'När passet är klart föreslår programmet nästa mål. Godkänn eller avböj varje förslag; inget ändras förrän du gör det.';
  String get helpDietTitle => 'Komma igång med en kostplan';
  String get helpDietIntro =>
      'Energiformlerna behöver några uppgifter om dig; planen byggs utifrån dem.';
  String get helpAboutTitle => 'Fyll i Om dig';
  String get helpAboutBody =>
      'Kön, födelsedatum och längd. Vilka som behövs beror på formeln.';
  String get helpWeighInTitle => 'Logga en vägning';
  String get helpWeighInBody =>
      'Alla formler använder din kroppsvikt. Väg dig regelbundet så att trenden följer dig.';
  String get helpMaintenanceTitle => 'Välj en formel för underhållsbehov';
  String get helpMaintenanceBody =>
      'På skärmen Kostplan, under Underhållsenergi, väljer du en formel eller anger ett eget värde.';
  String get helpStartPlanTitle => 'Starta en plan';
  String get helpStartPlanBody =>
      'Tryck Starta en plan, jämför programmen sida vid sida och aktivera ett. Dess dagliga mål visas sedan under Mat.';
  String get helpDietReviewTitle => 'Följ uppföljningarna';
  String get helpDietReviewBody =>
      'Uppföljningar av vägningar och dagbok kan föreslå ändringar, t.ex. 100 kcal mindre per dag. Godkänn eller avböj dem på skärmen Kostplan.';
  String get helpCsvTitle => 'Importera en CSV-fil';
  String get helpCsvIntro =>
      'Mätningar från en annan app eller ett kalkylark, en rad per dag eller tidpunkt.';
  String get helpCsvFileTitle => 'Välj filen';
  String get helpCsvFileBody =>
      'Välj CSV-filen, eller först en sparad koppling om du har importerat en sådan fil förut.';
  String get helpCsvFormatTitle => 'Kontrollera formatet';
  String get helpCsvFormatBody =>
      'Kontrollera avgränsare, decimaltecken, rubrikrad och vilken kolumn som har datumet (och tiden, som krävs för kroppsvikt).';
  String get helpCsvColumnsTitle => 'Koppla kolumnerna';
  String get helpCsvColumnsBody =>
      'Välj mått och enhet för varje kolumn som ska importeras; hoppa över de andra.';
  String get helpCsvImportTitle => 'Förhandsgranska och importera';
  String get helpCsvImportBody =>
      'Förhandsgranskningen visar nya, oförändrade och ändrade rader samt eventuella fel. Att importera samma fil igen ändrar ingenting.';
  String get helpCsvSaveTitle => 'Spara kopplingen';
  String get helpCsvSaveBody =>
      'Spara den för att använda nästa gång samma app exporterar en fil.';
  String get helpGoalsTitle => 'Mål, rutiner, försök och uppföljningar';
  String get helpGoalsIntro =>
      'Fyra fristående verktyg; inget behöver de andra. Alla läser det du redan loggar.';
  String get helpGoalsBody =>
      'Följ ett dagligt mått under en period, t.ex. minst 8000 steg om dagen i en månad. Dagar utan data är okända, inte misslyckanden.';
  String get helpRoutinesBody =>
      'Saker att göra vissa dagar, klara när de loggas (en promenad, en övning, en vägning) eller när du bockar av dem. De kan påminna dig.';
  String get helpTrialsBody =>
      'Jämför en utgångsperiod med en period där du gör något annorlunda, t.ex. sömn före och efter en tidigare läggtid.';
  String get helpReviewsBody =>
      'En namngiven samling dagliga mått som du tittar på tillsammans, t.ex. varje söndag.';

  // Workout editor (workout_editor.dart).
  String secondsShort(int n) => '$n s';
  String minutesShort(int n) => '$n min';
  String minutesSeconds(int m, int s) => '$m min $s s';
  String get yourWorkouts => 'Dina pass';
  String get noWorkoutsYet =>
      'Inga pass än. Skapa ett här och lägg sedan in det i ett program.';
  String get newWorkout => 'Nytt pass';
  String get editWorkout => 'Redigera pass';
  String get cannotEditWorkout => 'Kan inte redigeras i appen';
  String get cannotEditWorkoutBody =>
      'Det här passet använder strukturer som appens redigerare inte hanterar (t.ex. tidsfönster, AMRAP-block, varianter, enkelsidiga set eller droppset). Att spara det från appen kunde tappa dem, så redigera det med kommandoradsverktyget i stället.';
  String get ok => 'OK';
  String get workoutNeedsName => 'Ge passet ett namn.';
  String get workoutNeedsExercise => 'Lägg till minst en övning.';
  String workoutSaved(Object revision) => 'Passet sparat (version $revision)';
  String get workoutNameHint => 't.ex. Överkropp A';
  String editPublishesRevision(int n) =>
      'När du sparar publiceras version $n. Program behåller den version de använder tills du uppdaterar dem.';
  String get workoutEmpty => 'Inga övningar än.';
  String get addExercise => 'Lägg till övning';
  String get addSuperset => 'Lägg till superset';
  String get saveWorkout => 'Spara passet';
  String get superset => 'Superset';
  String get moreOptions => 'Fler alternativ';
  String get moveUp => 'Flytta upp';
  String get moveDown => 'Flytta ned';
  String get remove => 'Ta bort';
  String roundsWithRest(int rounds, String rest) =>
      '$rounds varv · vila $rest mellan';
  String get addToSuperset => 'Lägg till övning i superset';
  String thenRest(String rest) => 'sedan vila $rest';
  String get addSets => 'Lägg till set';
  String get editSets => 'Redigera set';
  String restBeforeNext(String rest) => 'Vila $rest före nästa övning';
  String get noRestBeforeNext => 'Ingen vila före nästa övning';
  String get restBeforeNextTitle => 'Vila före nästa övning';
  String progressesWith(String preset) => 'progression: $preset';
  String restLower(String rest) => 'vila $rest';
  String get tapToChoose => 'Tryck för att välja';
  String get enterReps => 'Ange antal repetitioner.';
  String get enterWeightTarget => 'Ange vikten.';
  String get enterDurationSeconds => 'Ange tiden i sekunder.';
  String get editExercise => 'Redigera övning';
  String get implementation => 'Variant';
  String get noEquipment => 'Ingen utrustning';
  String get repsAndWeight => 'Reps och vikt';
  String get repsOnly => 'Reps';
  String get timed => 'Tid';
  String get workTargetsNote =>
      'Mål för arbetsseten. Uppvärmning och nedtrappning kan ha egna.';
  String get durationSeconds => 'Tid (sekunder)';
  String get startFromLastWeight => 'Börja med vikten från förra gången';
  String get startFromLastWeightNote =>
      'Föreslår vikten du använde senast i stället för målet ovan.';
  String get noFittingPresets =>
      'Inga progressionsmallar passar de här målen. Program från startkatalogen har egna.';
  String get noProgression => 'Ingen (du sätter målen)';
  String get searchExercises => 'Sök eller namnge en ny övning';
  String get noCatalogExercises =>
      'Inga övningar i katalogen. Lägg till startkatalogen under Starta ett program, eller skriv ett namn för en egen.';
  String newExerciseNamed(String name) => 'Ny övning: $name';
  String get enterSetCount => 'Ange mellan 1 och 100 set.';
  String get enterRestSeconds => 'Ange vilan i hela sekunder.';
  String get setRole => 'Typ av set';
  String get numberOfSets => 'Antal set';
  String get restBetweenSetsSeconds => 'Vila mellan seten (sekunder)';
  String get restAfterTheseSeconds => 'Vila efter de här seten (sekunder)';
  String get restAfterTheseHelp => 'Före nästa grupp set av den här övningen';
  String get overrideTargetsNote =>
      'Lämna ett fält tomt för att använda övningens mål.';
  String exerciseTargetIs(String value) => 'Övningens mål: $value';
  String get removeTheseSets => 'Ta bort de här seten';
  String get enterRounds => 'Ange 1–100 varv och vilan i hela sekunder.';
  String get supersetNote =>
      'Övningarna görs efter varandra utan vila; vilan kommer efter varje varv.';
  String get rounds => 'Varv';
  String get restBetweenRoundsSeconds => 'Vila mellan varven (sekunder)';
  String get removeLastExercise => 'Ta bort den sista övningen';
  String get seconds => 'Sekunder';
  String get zeroMeansNoRest => '0 eller tomt betyder ingen vila';

  // Program editor (program_editor.dart).
  String get cannotEditProgram => 'Kan inte redigeras i appen';
  String get cannotEditProgramBody =>
      'Det här programmet har nästlade grupper, upprepade block eller ändringar på gruppnivå, som appens redigerare inte hanterar. Att spara det från appen kunde tappa dem, så redigera det med kommandoradsverktyget i stället.';
  String get updateRunsTitle => 'Uppdatera pågående program?';
  String updateRunsBody(int runs, int revision) =>
      '${runs == 1 ? "En körning" : "$runs körningar"} av programmet använder en äldre version. Uppdatera till version $revision från nästa pass? Gjorda pass behåller den version de gjordes med.';
  String get notNow => 'Inte nu';
  String get updateRuns => 'Uppdatera';
  String someRunsNotUpdated(String reasons) => 'Inte uppdaterat: $reasons';
  String programSaved(int revision) => 'Programmet sparat (version $revision)';
  String get newProgram => 'Nytt program';
  String get editProgram => 'Redigera program';
  String get programNameHint => 't.ex. Över/under';
  String get programDaysNote =>
      'Dagarna görs i den här ordningen, ett pass var. Om programmet börjar om i slutet väljer du när du startar det.';
  String programEditNote(int revision) =>
      'När du sparar publiceras version $revision. Pågående program behåller sin version tills du uppdaterar dem.';
  String get makeWorkoutFirst => 'Skapa först ett pass under Dina pass.';
  String useLatestWorkouts(int days) =>
      'Använd de senaste passversionerna (${days == 1 ? "1 dag" : "$days dagar"})';
  String get days => 'Dagar';
  String newerRevision(int revision) => 'version $revision finns';
  String get addDay => 'Lägg till dag';
  String get editDay => 'Redigera dag';
  String get saveProgram => 'Spara programmet';
  String get chooseWorkout => 'Välj passet.';
  String get workout => 'Pass';
  String get dayLabelOptional => 'Dagens namn (valfritt)';
  String get dayLabelHint => 'Visas under Träning; annars passets namn';
  String useLatestRevision(int revision) =>
      'Använd senaste versionen ($revision)';
  String pinnedRevision(int revision) =>
      'Annars behåller dagen version $revision';
  String get programNeedsName => 'Ge programmet ett namn.';
  String get programNeedsDay => 'Lägg till minst en dag.';
  String get editPrograms => 'Tryck på ett program för att redigera det.';

  // About (about.dart).
  String get about => 'Om appen';
  String versionLine(String version) => 'BodyTMI $version';
  String get aboutNote =>
      'Fri och öppen källkod (BSD-2-Clause-Patent). Dina uppgifter stannar på telefonen om du inte exporterar eller delar dem.';
  String get aboutLegalese =>
      'Copyright 2026 BodyTMI-bidragsgivarna. BSD-2-Clause-Patent.';
  String get licences => 'Licenser';

  // Health Connect step sources (health_connect.dart).
  String get countStepsFrom => 'Räkna steg från';
  String get countStepsFromNote =>
      'Health Connect lägger ihop alla appar och enheter som räknar steg, så en telefon och ett armband kan tillsammans visa fler steg än du gick. Om en av dem är din riktiga räkning, välj den. Dagarna importeras igen när du ändrar detta.';
  String get allStepSources => 'Alla källor (Health Connects summa)';
  String stepsLastWeek(String steps) => '$steps steg de senaste 7 dagarna';

  // Label photo unit misreads (label_photo.dart).
  String unitMisread(String nutrient) =>
      'Enheten för $nutrient kan vara feltolkad';

  // Program runs (train.dart).
  String get pausedPrograms => 'Pausade program';
  String get pauseProgram => 'Pausa programmet';
  String get resumeProgram => 'Återuppta programmet';
  String get endProgram => 'Avsluta programmet';
  String endProgramTitle(String name) => 'Avsluta $name?';
  String get endProgramBody =>
      'Programmet får inga fler pass och kan inte återupptas. Gjorda pass, historik och progression finns kvar. Vill du köra det igen senare startar du det på nytt.';
  String programPaused(String name) => '$name pausat';
  String programResumed(String name) => '$name återupptaget';
  String programEnded(String name) => '$name avslutat';

  // Body log (body_entry.dart).
  String get logBody => 'Logga kropp';
  String get bodyFatScale => 'Kroppsfett (våg)';
  String get bodyFatScaleHelp => 'Sparas som bioimpedansmätning';
  String get measurementsOptional => 'Mått';
  String get measurementsNote => 'Valfria mått med måttband';
  String get addSite => 'Lägg till mått';
  String get bodyEntryNotNumber => 'Varje ifyllt värde måste vara ett tal.';
  String get bodyEntryNothing => 'Fyll i minst ett värde.';
  String bodyEntrySaved(String what) => 'Sparat: $what';
  String bodyEntryPartly(String saved, String error) =>
      'Sparade $saved, sedan stopp: $error';
  String circumferenceSite(String site) => switch (site) {
    'waist' => 'Midja',
    'navel' => 'Navel',
    'hip' => 'Höft',
    'neck' => 'Hals',
    'chest' => 'Bröst',
    'shoulders' => 'Axlar',
    'upper-arm' => 'Överarm',
    'forearm' => 'Underarm',
    'thigh' => 'Lår',
    'calf' => 'Vad',
    'wrist' => 'Handled',
    'ankle' => 'Fotled',
    _ => prettyId(site),
  };

  // Body-fat trend (body.dart).
  String bodyFatTrendNote(String day) => 'Trend; senaste mätningen $day';
  String readingDays(int days) =>
      days == 1 ? '1 dag med mätningar' : '$days dagar med mätningar';
  String get bodyFatNeedMore =>
      'Två dagar med mätningar i perioden ger ett diagram.';

  // Workout editor, simple view additions.
  String get maxReps => 'max reps';
  String repRange(String low, String high) => '$low–$high reps';
  String get eachSideLower => 'per sida';
  String get eachSideTitle => 'Per sida';
  String get eachSideNote => 'Varje set görs på vänster och sedan höger sida.';
  String get untilReady => 'tills du är redo';
  String minutesRange(int from, int to) => '$from–$to min';
  String get restUntilReady => 'Tills du är redo';
  String get restUntilReadyNote => 'Ingen klocka; fortsätt när du är redo.';
  String get restUpTo => 'Upp till (s)';
  String get restUpToHelp => 'Valfritt, för ett intervall som 2–3 min';
  String get enterRestRange =>
      'Ange vilan i hela sekunder; en övre gräns måste vara högre.';
  String get enterRepRange => 'Ange ett repsintervall, t.ex. 8 till 12.';
  String get repsTarget => 'Mål';
  String get repsRange => 'Intervall';
  String get repsMax => 'Så många';
  String get repsFrom => 'Från';
  String get repsTo => 'Till';
  String get repsTargetNote => 'Ett bestämt antal reps.';
  String get repsRangeNote =>
      'Alla antal i intervallet räknas; målet ovan är förslaget.';
  String get repsMaxNote =>
      'Så många reps som möjligt; du anger hur många du gjorde.';
  String get sameAsBetweenSets => 'Samma som mellan seten';
  String sameAsBetweenSetsNote(String rest) =>
      'Följer vilan mellan seten ($rest), även när du ändrar den.';
  String get sameRestSuffix => ' (samma som mellan seten)';
  String get setupNoteField => 'Inställning (valfritt)';
  String get setupNoteHelp =>
      'T.ex. bänk på 30°, säte på 4. Ändras den senare får övningen separat historik.';
  String get prepSeconds => 'Gör dig redo (s)';
  String get prepSecondsHelp =>
      'Nedräkning före varje tidsatt set; 0 för ingen';

  // Workout editor, advanced view (workout_outline.dart).
  String get simpleView => 'Enkel';
  String get advancedView => 'Avancerad';
  String get needsAdvancedView =>
      'Passet använder delar som bara den avancerade vyn visar.';
  String get exercisesTitle => 'Övningar';
  String get planTitle => 'Upplägg';
  String get outlineNote =>
      'Delarna görs uppifrån och ned; indragna delar hör till den ovanför. Tryck på en del för att ändra den, ⋮ för mer.';
  String get addPart => 'Lägg till en del';
  String get addAfter => 'Lägg till en del efter';
  String get addInside => 'Lägg till en del inuti';
  String get wrapRepeat => 'Upprepa detta';
  String get wrapGroup => 'Lägg i en grupp';
  String get wrapWindow => 'Lägg i ett tidsfönster';
  String get unwrap => 'Ta ut ur detta';
  String get newExerciseEllipsis => 'Ny övning…';
  String get secondExercise => 'Andra övningen';
  String get partSet => 'Set';
  String get partSetNote => 'Ett set av en övning';
  String get partSets => 'Set';
  String get partSetsNote => '3 set med 2 min emellan';
  String get partRest => 'Vila';
  String get partRestNote => 'En egen vila, tidsatt eller tills du är redo';
  String get partSupersetNote => 'Två övningar direkt efter varandra, 3 varv';
  String get partDropSet => 'Dropset';
  String get partDropSetNote =>
      'Ett set, sedan två lättare (cirka 80 % och 60 %) utan vila; räknas som ett set';
  String get partCluster => 'Kluster';
  String get partClusterNote =>
      '4 minisets med 20 s emellan; räknas som ett set';
  String get partRestPause => 'Vila-paus';
  String get partRestPauseNote =>
      'Ett set, sedan två minisets med så många som möjligt efter 15 s; räknas som ett set';
  String get partEmom => 'EMOM';
  String get partEmomNote =>
      'Varje minut på minuten i 10 minuter; resten av minuten är vila';
  String get partAmrap => 'AMRAP';
  String get partAmrapNote =>
      'Så många varv som möjligt på 10 minuter; resultatet är antal varv';
  String get partGroup => 'Grupp';
  String get partOneSet => 'Räknas som ett set';
  String get partRepeat => 'Upprepa';
  String get partWindow => 'Tidsfönster';
  String get oneSetLower => 'ett set';
  String timesCount(int n) => '$n ×';
  String withinTime(String time) => 'Inom $time';
  String amrapFor(String time) => 'AMRAP $time';
  String lockedPart(String type) =>
      '$type (redigera med kommandoradsverktyget)';
  String sideName(String side) => side == 'left'
      ? 'vänster'
      : side == 'right'
      ? 'höger'
      : side;
  String get bothSides => 'Båda';
  String get timesLabel => 'Gånger';
  String get restBetweenSeconds => 'Vila emellan (s)';
  String get countsAsOneSet => 'Räknas som ett set';
  String get countsAsOneSetRepeatNote =>
      'För kluster: upprepningarna är tillsammans ett set i historiken.';
  String get countsAsOneSetGroupNote =>
      'För dropset och vila-paus: delarna är tillsammans ett set i historiken.';
  String get groupNote => 'Delarna inuti görs i ordning.';
  String get windowNote =>
      'Det som är inuti görs inom denna tid; det som är kvar är vila. Upprepa ett 60 s-fönster för EMOM.';
  String get restNeedsTime => 'En vila behöver en tid eller Tills du är redo.';
  String get amrapNote =>
      'Så många varv som möjligt inom tiden. Varvet är ett litet pass i sig.';
  String get minutesLabel => 'Minuter';
  String get editRound => 'Redigera varvet';
  String get enterAmrapMinutes => 'Ange tiden i minuter.';
  String get amrapRound => 'AMRAP-varv';

  // EMOM and AMRAP runners (timed_blocks.dart).
  String get timedWorkout => 'Tidsatt pass';
  String get timedWorkoutDone => 'Alla fönster är klara. Avsluta passet nedan.';
  String get startClock => 'Starta klockan';
  String get windowTimeUp => 'Tiden är ute för fönstret. Blev setet klart?';
  String windowRecover(String set) => 'Klart: $set. Vila till nästa fönster.';
  String get doneInTime => 'Klart i tid';
  String get logPartialSet => 'Logga vad jag gjorde';
  String get didNotDoIt => 'Gjorde det inte';
  String get enterWhatIDid => 'Ange vad jag gjorde';
  String get recoverClock =>
      'Klockan avbröts. Fortsätt från senast sparade tid';
  String get amrapStartNote =>
      'Så många varv som möjligt innan tiden är ute. Tryck Klar efter varje set.';
  String get startAmrap => 'Starta AMRAP';
  String get skipAmrap => 'Hoppa över denna AMRAP';
  String get skipAmrapTitle => 'Hoppa över AMRAP?';
  String get skipAmrapBody => 'Den sparas som överhoppad, utan varv.';
  String get skipThis => 'Hoppa över';
  String amrapRoundNow(int round, String set) => 'Varv $round · $set';
  String amrapTimeUp(int rounds) =>
      'Tid! $rounds hela varv. Logga setet du var på om du gjorde en del av det.';
  String get finishAmrap => 'Avsluta AMRAP';
  String amrapDone(int rounds) => 'AMRAP klar: $rounds hela varv.';
  String get nextWindow => 'Nästa fönster…';

  // Workout editor: more options and variants.
  String get moreOptionsTitle => 'Fler alternativ';
  String get moreOptionsNote =>
      'Inställningar, tempo, kroppsvikt, hur vikten anges';
  String get settingsTitle => 'Inställningar';
  String get settingsNote =>
      'Val som grepp eller fotställning. Varje set kan använda ett; progression kan flytta mellan dem.';
  String get defaultLower => 'standard';
  String get addSetting => 'Lägg till en inställning';
  String get editSetting => 'Redigera inställning';
  String get removeSetting => 'Ta bort inställningen';
  String get settingName => 'Namn';
  String get settingNameHint => 't.ex. Grepp';
  String get settingValues => 'Val, åtskilda med kommatecken';
  String get settingValuesHint => 't.ex. Smalt, Axelbrett, Brett';
  String get settingDefault => 'Standard';
  String get settingNeedsName =>
      'Ge inställningen ett namn som inte redan används.';
  String get settingNeedsValues => 'Ange minst två val.';
  String get tempoLabel => 'Tempo';
  String get tempoHelp =>
      'Sekunder: sänkning, paus, lyft, paus (t.ex. 3-1-2-0). Klockan markerar varje fas.';
  String get enterTempo => 'Ange tempot som sekunder per fas, t.ex. 3-1-2-0.';
  String get nearEndLabel => 'Varna före slutet (s)';
  String get nearEndHelp =>
      'En signal så många sekunder innan ett tidsatt set slutar';
  String get confirmOnTarget => 'Klart när tiden nås';
  String get confirmOnTargetNote =>
      'När hela tiden nås sparas setet som planerat, utan tryck (intervaller).';
  String get bodyweightLoad => 'Kroppsviktsbelastning';
  String get bodyweightLoadNote =>
      'Uppskatta belastningen från din kroppsvikt, t.ex. armhävningar eller chins.';
  String get bodyShare => 'Andel av kroppsvikten';
  String get bodyShareHelp =>
      'Från 0 till 1: cirka 0,65 för armhävningar, 1 för chins och dips';
  String get enterBodyShare => 'Ange en andel över 0 och högst 1.';
  String get weightIsAdded => 'Viktfältet är extra vikt';
  String get weightEntered => 'Vikten anges som';
  String get notSaid => 'Inte angivet';
  String massBasis(String basis) => switch (basis) {
    'per-implement' => 'Per hantel eller kettlebell',
    'per-side' => 'Per sida av stången',
    'assembly-total' => 'Totalt, med stången',
    'added-load' => 'Bara viktskivor, utan stången',
    'nominal-setting' => 'Maskinens inställning',
    _ => basis,
  };
  String get implementsLabel => 'Hur många (t.ex. 2 hantlar)';
  String get enterImplements => 'Ange 1–64.';
  String get startFromLastTime => 'Börja från förra gången';
  String variesBy(String lever) => 'Varierar efter $lever';
  String whenSetting(String lever, String value) => '$lever: $value';
  String get varyBySetting => 'Variera efter en inställning…';
  String get keepOneBranch => 'Behåll ett val…';
  String get chooseSetting => 'Variera efter vilken inställning?';
  String get chooseBranch => 'Behåll vilket val?';
  String get noSettingsYet =>
      'Ingen övning har inställningar än. Lägg till en under övningens Fler alternativ.';
  String get settingsForSet => 'Inställningar för setet';
  String defaultSetting(String value) => 'Standard ($value)';
  String tempoPhaseName(String id) => switch (id) {
    'lower' => 'Sänk',
    'bottom' => 'Paus',
    'lift' => 'Lyft',
    'top' => 'Paus',
    _ => prettyId(id),
  };
  String get endSet => 'Avsluta setet';
  String get setEnded => 'Setet avslutat';

  // New progression preset (workout_options.dart).
  String get newProgression => 'Ny progression';
  String get newProgressionEllipsis => 'Ny progression…';
  String get weightStep => 'Viktökning';
  String get enterWeightStep => 'Ange hur mycket vikten ökar.';
  String get deloadAfterLabel => 'Avlasta efter';
  String get deloadAfterHelp => 'misslyckade pass i rad';
  String get deloadPercentLabel => 'Minska med';
  String get enterDeload =>
      'Ange misslyckade pass före avlastning och procentsatsen (0–100).';
  String get progressionName => 'Namn (valfritt)';

  // Rest by outcome.
  String hardRest(String rest) => 'tungt $rest';
  String failedRest(String rest) => 'misslyckat $rest';
  String get restByOutcome => 'Längre efter ett tungt eller misslyckat set';
  String get restByOutcomeNote =>
      'Vilan föreslår då dessa i stället; du fortsätter ändå när du är redo.';
  String get afterHardSet => 'Efter tungt set (s)';
  String get afterFailedSet => 'Efter misslyckat set (s)';
  String get logWithoutRating => 'Logga utan betyg';
  String restElapsed(String time) => 'Vila $time';
  String restReadyElapsed(String time) => 'Vila $time · redo';
  String suggestRest(String time) => 'Förslag $time';
  String suggestAfterHard(String time) => 'Tungt set: förslag $time';
  String suggestAfterFailed(String time) => 'Misslyckat set: förslag $time';

  // Effort targets.
  String effortChoice(String rpe, String rir) => 'RPE $rpe · $rir RIR';
  String get targetEffort => 'Målansträngning';
  String get targetEffortHelp =>
      'Valfritt. När du loggar ett set frågas hur tungt det var; en poäng eller mer tyngre än planerat ger den längre vilan.';
  String get noEffortTarget => 'Ingen målansträngning';
  String get howHardWasIt => 'Hur tungt var det?';
  String effortTargetWas(String target) => 'Mål: $target';
  String get effortRating => 'Ansträngning (valfritt)';
  String atEffort(String effort) => '@ $effort';

  // Warm-up ramps.
  String get warmupType => 'Typ av uppvärmning';
  String warmupMode(String mode) => switch (mode) {
    'percent' => '% av första arbetssetet',
    'increment' => 'Startvikt + fast steg',
    'count' => 'Startvikt + antal set',
    _ => 'Fasta set',
  };
  String warmupModeNote(String mode) => switch (mode) {
    'percent' => 'Varje set är en andel av dagens första arbetsset, så uppvärmningen följer med när vikten ökar. Standardvalet, 6 reps på 40 % och sedan 6 på 80 %, är den stegvisa uppvärmningen från Ribeiro m.fl. 2020.',
    'increment' => 'Från startvikten i lika steg, alla vikter under arbetssetet: ju tyngre arbetsset, desto fler uppvärmningsset.',
    _ =>
      'Från startvikten i jämna steg mot arbetssetet, alltid så här många set.',
  };
  String get repsLabel => 'Reps';
  String get percentOfWork => 'Av arbetsset';
  String get addWarmupSet => 'Lägg till uppvärmningsset';
  String get startWeight => 'Startvikt';
  String get rampStep => 'Steg';
  String get repsDropPerSet => 'Färre reps per set';
  String get repsDropHelp => 'Valfritt; aldrig under 1';
  String get roundDownTo => 'Avrunda nedåt till';
  String get roundDownToHelp => 'Används när ingen stång med vikter är vald';
  String get enterRoundTo => 'Ange en positiv vikt att avrunda till.';
  String get enterRepsDrop => 'Färre reps per set är ett heltal, 1 eller mer.';
  String get enterWarmupPercents =>
      'Varje uppvärmningsset behöver reps och en procentsats mellan 0 och 100.';
  String get enterWarmupFields =>
      'Ange startvikt, reps och steg eller antal set (högst 20).';
  String repsDropShort(int n) => '−$n per set';
  String rampIncrement(String start, String step, String reps) =>
      'från $start i steg om $step × $reps';
  String rampCount(int sets, String start, String reps) =>
      '$sets set från $start × $reps';
  String get warmupsGenerated => 'Uppvärmning';
  String get duplicate => 'Duplicera';

  // Archiving workouts.
  String get archiveWorkout => 'Arkivera';
  String get deleteWorkout => 'Ta bort';
  String get restoreWorkout => 'Återställ';
  String archivedWorkouts(int n) => 'Arkiverade pass ($n)';
  String get archivedWorkoutsNote =>
      'Dolda bland dina pass och program; deras historik, rekord och diagram finns kvar.';
  String cannotDeleteWorkout(String name) => '$name kan inte tas bort';
  String workoutPinnedBy(String by) => 'Det ingår i $by.';
  String get archiveInstead => 'Du kan arkivera det för att dölja det.';
  String deleteWorkoutTitle(String name) => 'Ta bort $name?';
  String get deleteUnusedBody =>
      'Det har aldrig använts, så inget annat påverkas.';
  String workoutHasHistory(String name) => '$name har historik';
  String workoutHasHistoryBody(int n) =>
      'Det har gjorts $n ${n == 1 ? 'gång' : 'gånger'}. Arkivera det för att dölja det och behålla historiken; arkiverade pass kan tas bort med sin historik från arkivlistan.';
  String deleteWithHistoryBody(int n) =>
      'Detta tar också bort dess $n pass: resultat, rekord, diagram och progression från dem försvinner för gott. Det går inte att ångra.';
  String get deleteForGood => 'Ta bort för gott';
  String archivedPrograms(int n) => 'Arkiverade program ($n)';
  String get archivedProgramsNote =>
      'Dolda bland dina program; deras körningar och historik finns kvar.';
  String get deleteUnusedProgramBody =>
      'Det har aldrig körts, så inget annat påverkas.';
  String programWasRun(int n) =>
      'Det har körts $n ${n == 1 ? 'gång' : 'gånger'}, och körningarna behåller sin historik.';
  String get programFromBlueprint =>
      'Det fylldes i från en mall, som håller reda på det.';

  // Set grid.
  String get restColumn => 'Vila';
  String get addSet => 'Lägg till set';
  String get addWarmups => 'Lägg till uppvärmning';
  String get gridColumns => 'Kolumner';
  String get restAfterThisSet => 'Vila efter detta set (sekunder)';
  String cellMode(String mode) => switch (mode) {
    'above' => 'Samma som ovan',
    'firstWork' => '% av första arbetssetet',
    'previous' => '% av setet ovan',
    'range' => 'Repintervall',
    'max' => 'Så många som möjligt',
    _ => 'Exakt',
  };
  String get workFollowsProgression =>
      'Arbetsset följer progressionen; gör detta till ett nedtrappnings- eller dropset först.';
  String get percentOfFirstWork => 'Av första arbetssetet';
  String get percentOfAbove => 'Av setet ovan';
  String get relativeNote =>
      'Räknas ut varje gång du startar passet, så det följer med när arbetssetet ökar.';
  String get enterPercentOf =>
      'Ange en procentsats över 0 (högst 200) och en positiv vikt att avrunda till.';
  String get changeForAllSets => 'Ändra för alla set';
  String get atLeastReps => 'Minst (reps)';
  String get atLeastRepsHelp =>
      'Valfritt: visas som 6+; färre räknas som ett misslyckat set';
  String get enterAtLeastReps => 'Minst är ett helt antal reps, 1 eller fler.';
  String get discardChangesTitle => 'Släng ändringarna?';
  String get discardChangesBody =>
      'Du har ändringar som inte är sparade. Om du går härifrån försvinner de.';
  String get keepEditing => 'Fortsätt redigera';
  String get discard => 'Släng';

  // Exercise library.
  String get aiWritten => 'AI-skriven';
  String get aiWrittenReviewed => 'AI-skriven, granskad';
  String get unreviewedText => 'Ej granskad';
  String get aboutThisExercise => 'Om övningen';
  String primaryMuscles(String m) => 'Främst: $m';
  String secondaryMuscles(String m) => 'Även: $m';
  String usesEquipment(String e) => 'Utrustning: $e';
  String exerciseSource(String name, String licence) =>
      'Från $name ($licence), delvis från wger.';
  String get exerciseLibrary => 'Övningsbibliotek';
  String get exerciseLibraryNote =>
      'OpenExerciseDB, på engelska. Välj en för att lägga till den bland dina övningar.';
  String get yourExercises => 'Dina övningar';
  String get allMuscles => 'Alla';

  String get trainingMaxes => 'Träningsmax';
  String trainingMaxStep(String observed, String from, String to) =>
      '$observed i det räknade setet: $from → $to';
  String trainingMaxApplied(String value) => 'Nu $value';
  String get apply => 'Verkställ';

  // Archiving and deleting goals, routines, trials and reviews.
  String archivedItems(int n) => 'Arkiverade ($n)';
  String get planningArchivedNote =>
      'Sparas med sin historik men visas inte längre i Idag eller som påminnelse.';
  String get markAchieved => 'Markera som uppnått';
  String get abandonGoal => 'Avbryt målet';
  String get makeActiveAgain => 'Gör aktivt igen';
  String get endRoutine => 'Avsluta (behåll historik)';
  String get startRoutineAgain => 'Starta igen';
  String get routineNotToday => 'Inte idag';
  String routineEnded(String date) => 'Avslutad $date';
  String deleteItemTitle(String name) => 'Ta bort ”$name”?';
  String get deleteGoalBody =>
      'Målet tas bort för gott. Datan det mätte finns kvar. Markera det som uppnått eller avbryt det om du vill behålla det.';
  String get deleteRoutineBody =>
      'Rutinen och dess bockar tas bort för gott. Aktiviteter, övningar och mätningar du loggat finns kvar. Avsluta den i stället om du vill behålla historiken.';
  String get deleteTrialBody =>
      'Försöket och dess slutsats tas bort för gott. Datan det jämförde finns kvar. Avsluta försöket med en slutsats om du vill behålla det.';
  String get deleteReviewBody =>
      'Den sparade utvärderingen tas bort. Datan den visar finns kvar.';
  String get deleteThisWorkout => 'Ta bort passet';
  String get discardWorkout => 'Släng passet';
  String get deleteSessionBody =>
      'Passet och allt som loggats i det tas bort för gott. Var det den senaste dagen i ett program kommer dagen tillbaka; en tidigare programdag räknas som hoppad över.';
  String get discardSessionBody =>
      'Inget som loggats i passet sparas. Är det en programdag ligger dagen kvar som nästa.';
  String get deleteImportedBody =>
      'Det importerade passet tas bort för gott. Importerar du samma fil igen kommer det tillbaka.';

  // Archiving and deleting foods.
  String get archivedFoodsNote =>
      'Dolda i livsmedelssökningen; dagboksposter och recept som använder dem behåller dem.';
  String deleteFoodTitle(String name) => 'Ta bort $name?';
  String get deleteFoodUnusedBody =>
      'Det finns inte i dagboken och används inte i något recept, så det tas bort för gott.';
  String foodLoggedBody(int n) =>
      'Det finns i $n ${n == 1 ? 'dagbokspost' : 'dagboksposter'}. Arkivera det för att dölja det och behålla dagboken, ta bort det men behåll det som ätits (${n == 1 ? 'posten blir en snabbregistrering' : 'posterna blir snabbregistreringar'} med dess namn, så ditt tidigare intag förblir detsamma), eller ta bort det för gott tillsammans med ${n == 1 ? 'den posten' : 'de posterna'}. En säkerhetskopia av profilen sparas först.';
  String get deleteWithEntries => 'Ta bort med poster';
  String foodInRecipes(String names) =>
      'Det används i $names och kan bara arkiveras. Ta först bort det ur de recepten om du vill ta bort det.';

  // Archiving and deleting catalog records.
  String get unusedRecordBody =>
      'Inget använder det, så det tas bort för gott.';
  String recordInUseBody(String reason) =>
      'Det används fortfarande och kan bara arkiveras: det döljs i listor och val, medan allt som använder det behåller det.\n\n$reason';
  String get archivedEquipmentNote =>
      'Dolda i listor och val; pass som använde dem behåller dem.';

  // Archiving and deleting practices.
  String practiceLoggedBody(int n) =>
      'Den har $n ${n == 1 ? 'loggat pass' : 'loggade pass'}. Arkivera den för att dölja den och behålla dem, eller ta bort den för gott tillsammans med ${n == 1 ? 'det passet' : 'de passen'}.';
  String get deleteWithSessions => 'Ta bort med pass';
  String practiceUsedBy(String names) =>
      'Den nämns av $names och kan bara arkiveras.';
  String get practiceSessionRunning =>
      'Ett pass av den här övningen pågår; avsluta eller avbryt det först.';
  String get deletePracticeSessionBody =>
      'Det loggade passet tas bort för gott.';
  String get archivedPracticesNote =>
      'Dolda i listan; deras loggade pass finns kvar.';
  String get deleteRunBody =>
      'Avslutar du programmet finns dess genomförda pass, rekord och progression kvar. Tar du bort det försvinner programomgången och alla pass i den för gott.';
  String endedPlans(int n) => 'Avslutade planer ($n)';
  String get deletePlanBody =>
      'Planen, dess dagliga mål och dess förslag tas bort för gott. Dina vägningar och din dagbok finns kvar.';
  String finishedPrograms(int n) => 'Avslutade program ($n)';
  String get deleteEndedRunBody =>
      'Programomgången och alla pass i den tas bort för gott, med rekord och progression.';

  // Meditation (meditation.dart).
  String get meditation => 'Meditation';
  String get meditationNote =>
      'En tyst timer med klockor, eller dina egna guidade inspelningar.';
  String get addMeditation => 'Lägg till meditation';
  String get meditationTimer => 'Timer';
  String get guidedAudio => 'Guidat ljud';
  String get addAudio => 'Lägg till ljud';
  String get audioLinkedNote =>
      'Länkad, inte kopierad: filen ligger kvar där den är och ingår inte i säkerhetskopior.';
  String get addDuration => 'Lägg till en längd';
  String get addDurationTooltip => 'Lägg till en knapp för en längd';
  String get startOnce => 'Starta en gång';
  String removePresetTitle(String duration) => 'Ta bort knappen $duration?';
  String get removePresetHint => 'Håll in en längd för att ta bort den.';
  String get settleIn => 'Kom till ro';
  String get settleInNote =>
      'Tyst tid innan timern börjar, för att hitta en bekväm ställning.';
  String get off => 'Av';
  String get startSound => 'I början';
  String get intervalSound => 'Intervallklocka';
  String everyMinutes(int minutes) => 'Var $minutes:e min';
  String get endSound => 'I slutet';
  String soundName(String id) => switch (id) {
    'bell' => 'Klocka',
    'gong' => 'Gonggong',
    'bowl' => 'Klangskål',
    _ => prettyId(id),
  };
  String get ownSoundFile => 'Egen fil…';
  String get bellsOnlyTimer =>
      'Klockorna ringer i timerpass; guidat ljud spelas för sig.';
  String summaryStart(String sound) => '$sound i början';
  String summaryEvery(String sound, int minutes) => '$sound var $minutes:e min';
  String summaryEnd(String sound) => '$sound i slutet';
  String summarySettle(int seconds) => '$seconds s att komma till ro';
  String get noBells => 'Inga klockor';
  String get relink => 'Länka om';
  String audioMissing(String name) =>
      'Kan inte öppna $name. Den kan ha flyttats eller tagits bort; länka om den till filen.';
  String get audioDifferentFile =>
      'Länkad. Det här är inte samma fil som tidigare.';
  String get audioUnplayable =>
      'Ljudet gick inte att spela; timern fortsätter.';
  String get audioLengthUnknown =>
      'Längden gick inte att läsa; pass med filen har inget bestämt slut.';
  String removeTrackTitle(String name) => 'Ta bort $name?';
  String get removeTrackBody =>
      'Bara länken tas bort; filen och tidigare pass finns kvar.';
  String get screenStaysOn =>
      'Skärmen hålls tänd medan timern går; lämnar du appen pausas den.';

  // Step goal (body_detail.dart, body.dart).
  String get stepGoal => 'Dagligt stegmål';
  String get noStepGoal => 'Inget stegmål satt.';
  String get setStepGoal => 'Sätt ett mål';
  String get changeStepGoal => 'Ändra mål';
  String get noGoal => 'Inget mål';
  String get stepGoalFromPlan => 'Sätts av din kostplan medan den pågår.';
  String get stepGoalNote =>
      'Gäller från i dag; tidigare dagar behåller sitt mål.';
  String stepsToday(String done, String goal) => '$done av $goal i dag';
  String stepGoalMet(int met, int days) => 'Målet nått $met av $days dagar';
  String get goalLineNote =>
      'Streckad linje: dagens mål; ljusare staplar nådde inte dagens mål.';
  String get stepGoalReached => 'Målet nått';
  @override
  String get water => 'Vatten';
  @override
  String get noWaterYet => 'Inget vatten loggat ännu';
  @override
  String get waterUndoHint =>
      'Tryck på en kopp för att logga den; håll inne för att ångra senaste.';
  @override
  String waterLogged(String cup) => 'Loggade $cup';
  @override
  String get waterUndone => 'Tog bort senaste drycken';
  @override
  String get noDrinkToUndo => 'Inget att ångra den här dagen';
  @override
  String get editCups => 'Ändra koppar';
  @override
  String get addCup => 'Lägg till kopp';
  @override
  String get cupsSaved => 'Kopparna sparade';
  @override
  String get cupVolumeHint =>
      'Varje kopp behöver ett namn och en volym över 0 och högst 5 000 ml.';
  @override
  String drinkCount(int count) => plural(count, '1 dryck', '$count drycker');
  @override
  String waterWithFood(String total, String target) =>
      '$total av $target med vatten i maten';
  @override
  String waterAtLeast(String total) => 'minst $total';
  @override
  String waterTargetNoFood(String target) =>
      'Mål $target inklusive vatten i maten; logga mat för att räkna med det.';
  @override
  String waterTargetBySex(String female, String male) =>
      'Mål $female för kvinnor, $male för män; ange kön under Om dig.';
  @override
  String get waterSource =>
      'Adekvat intag (NNR 2023), vid måttlig temperatur och aktivitet';
  @override
  String get sweatRate => 'Svettning';
  @override
  String perHour(String amount) => '$amount per timme';
  @override
  String sweatDetail(String loss, String mass, String percent, String fluid) =>
      'Förlorade $loss: kroppsvikt $mass ($percent) och $fluid drucket';
  @override
  String sweatBetween(String from, String to) =>
      'Mellan vägningarna $from och $to';
  @override
  String get sweatEstimateNote =>
      'En uppskattning: 1 kg räknas som 1 l; urin och mat räknas inte.';
  @override
  String get sweatHint =>
      'Väg dig före och efter passet för att uppskatta hur mycket du svettas. Vatten loggat under tiden räknas som drucket.';
  @override
  String get sweatInconsistent =>
      'Siffrorna går inte ihop; en dryck kan saknas.';
  @override
  String get logTrainingWeighIn => 'Logga träningsvägning';
  @override
  String get trainingWeighInSaved => 'Träningsvägning sparad';
  @override
  String get measuresTitle => 'Egna mått';
  @override
  String get measuresHint =>
      'Följ sådant som de andra delarna inte täcker, till exempel vilopuls, blodsocker eller ett dagligt betyg.';
  @override
  String get measuresShortHint => 'puls, blodsocker, allt möjligt';
  @override
  String get openEndedSession => 'Öppen tid';
  @override
  String deleteProgramWithHistoryTitle(String name) =>
      'Ta bort $name och dess historik?';
  @override
  String deleteProgramWithHistoryBody(int runs, int sessions) =>
      'Det här tar bort ${runs == 1 ? 'dess körning' : 'dess $runs körningar'} och ${sessions == 1 ? 'passet' : 'de $sessions pass'} som loggats i ${runs == 1 ? 'den' : 'dem'}, med resultat och progression. Själva passen finns kvar. En säkerhetskopia av profilen sparas först.';
  @override
  String get archiveBeforeDeleting =>
      'Arkivera det först om du vill ta bort det med historiken.';
  @override
  String get keepWhatWasEaten => 'Ta bort, behåll det som ätits';
  @override
  String get setsPerMuscle => 'Set per muskel';
  @override
  String get last7Days => 'Senaste 7 dagarna';
  @override
  String get last4Weeks => 'Senaste 4 veckorna';
  @override
  String perWeek(String n) => '$n / vecka';
  @override
  String notTrained(String list) => 'Inte tränat: $list';
  @override
  String noMusclesKnown(String list) =>
      'Inga muskler kända för $list, så de räknas inte.';
  @override
  String get muscleSetsNote =>
      'Genomförda arbetsset i avslutade pass. Ett set räknas helt för grupperna med övningens huvudmuskler och till hälften för övriga muskler. Uppvärmning och importerad historik räknas inte.';
  @override
  String get noMuscleSets => 'Inga avslutade pass under perioden.';
  @override
  String get musclesTitle => 'Muskler';
  @override
  String get musclesHint =>
      'Tryck en gång på en muskelgrupp för en huvudmuskel, två gånger för en som också arbetar, en tredje gång för att ta bort den.';
  @override
  String get mainMuscle => 'Huvud';
  @override
  String get alsoWorks => 'Arbetar också';
  @override
  String get musclesNotSet => 'Inte angivna: räknas inte i set per muskel';
  @override
  String get chooseMainMuscle => 'Välj minst en huvudmuskelgrupp.';
  @override
  String get musclesSaved => 'Muskler sparade';
  @override
  String get fluidLossOverLimit =>
      'Du förlorade mer än 2 % av din kroppsvikt. American College of Sports Medicine rekommenderar att dricka under träning för att undvika förluster över 2 %, och att ersätta underskottet efteråt.';
  @override
  String get fluidLossWithinLimit =>
      'Inom American College of Sports Medicines mål att inte förlora mer än 2 % av kroppsvikten under träning.';
  @override
  String setMusclesFor(String name) => 'Ange muskler: $name';
  @override
  String muscleGroup(String id) => switch (id) {
    'chest' => 'Bröst',
    'back' => 'Rygg',
    'lower_back' => 'Ländrygg',
    'shoulders' => 'Axlar',
    'biceps' => 'Biceps',
    'triceps' => 'Triceps',
    'forearms' => 'Underarmar',
    'abs' => 'Bål',
    'glutes' => 'Säte',
    'quads' => 'Lårets framsida',
    'hamstrings' => 'Lårets baksida',
    'adductors' => 'Lårets insida',
    'calves' => 'Vader',
    'neck' => 'Nacke',
    _ => prettyId(id),
  };
  @override
  String get whatWasIt => 'Vad var det? (valfritt)';
  @override
  String keepFoodName(String name) => 'Behåll namnet ”$name”';
  @override
  String get entryNotesStay =>
      'Om du behåller det som ätits finns anteckningar på posterna kvar som de är.';
  @override
  String cascadePart(String key, int n) => switch (key) {
    'observations' => n == 1 ? '1 registrerat värde' : '$n registrerade värden',
    'implementations' => n == 1 ? '1 variant' : '$n varianter',
    'instances' => n == 1 ? '1 utrustningsdel' : '$n utrustningsdelar',
    'sessions' =>
      n == 1
          ? 'gymmet på 1 loggat pass (passet finns kvar)'
          : 'gymmet på $n loggade pass (passen finns kvar)',
    'runs' =>
      n == 1
          ? 'standardgymmet för 1 programkörning'
          : 'standardgymmet för $n programkörningar',
    _ => '$n $key',
  };
  @override
  String archiveFirstWithHistory(String parts) =>
      'Att ta bort det skulle också ta bort $parts. Arkivera det först; sedan kan du ta bort det tillsammans med det.';
  @override
  String deleteCatalogWithHistoryBody(String parts) =>
      'Det här tar också bort $parts. Det går inte att ångra, men en säkerhetskopia av profilen sparas först.';
  @override
  String deleteWithHistoryTitle(String name) =>
      'Ta bort ”$name” och dess historik?';
  @override
  String endRunsFirst(int n) =>
      '${n == 1 ? 'En körning' : '$n körningar'} pågår fortfarande. Avsluta ${n == 1 ? 'den' : 'dem'} under Träning först.';
  @override
  String get newMeasure => 'Nytt mått';
  @override
  String get noMeasures => 'Inga egna mått ännu.';
  @override
  String get measureUnit => 'Enhet';
  @override
  String get noUnit => 'Ingen enhet (ett tal)';
  @override
  String get addValue => 'Lägg till värde';
  @override
  String get valueLabel => 'Värde';
  @override
  String get yes => 'Ja';
  @override
  String get no => 'Nej';
  @override
  String get noValuesYet => 'Inget registrerat ännu.';
  @override
  String get valueSaved => 'Sparat';
  @override
  String get measureCreated => 'Måttet skapat';
  @override
  String get measureNeedsName => 'Ge måttet ett namn.';
  @override
  String get valueNotNumber => 'Ange ett tal.';
  @override
  String get valueMissing => 'Ange ett värde.';
  @override
  String measureKind(String kind) => switch (kind) {
    'quantity' => 'Tal',
    'rating' => 'Betyg 0–10',
    'boolean' => 'Ja eller nej',
    _ => 'Anteckning',
  };

  // Clear data.
  String get clearData => 'Rensa data';
  String get clearDataHint => 'radera hela områden för gott';
  String get clearDataNote =>
      'Raderar allt i de områden du kryssar i, för gott. En '
      'säkerhetskopia av hela profilen sparas på telefonen först. Om dig '
      'och dina inställningar rensas aldrig.';
  String get clearOnlyBefore => 'Bara det som är daterat före';
  String get clearEverything => 'Allt';
  String clearBefore(String date) => 'Före $date';
  String get clearLogged => 'Loggat';
  String get clearSetUp => 'Upplagt';
  String get clearSetUpNote =>
      'Rensas alltid helt, oavsett datum. Det du har lagt upp kan bara tas '
      'bort när det som loggats med det också rensas.';
  String clearArea(String area) => switch (area) {
    'body' => 'Kroppsmått',
    'steps' => 'Steg',
    'water' => 'Vatten',
    'journal' => 'Dagbok',
    'measures' => 'Värden för dina egna mått',
    'food-diary' => 'Matdagbok',
    'sleep' => 'Sömn',
    'activities' => 'Aktiviteter',
    'practice-sessions' => 'Övningspass och startade dagstimrar',
    'workouts' => 'Loggade pass',
    'imported-workouts' => 'Importerade pass',
    'foods' => 'Mina livsmedel och recept',
    'training-setup' => 'Pass och program',
    'gyms' => 'Gym och utrustning',
    'goals' => 'Mål, rutiner, försök och utvärderingar',
    'practices' => 'Övningar och dagstimrar',
    'diet-plans' => 'Kostplaner',
    'measure-definitions' => 'Dina egna mått',
    _ => area,
  };
  String clearAreaHint(String area) => switch (area) {
    'body' => 'Vikt, kroppsfett, omkrets och hudveck. Längden finns kvar.',
    'journal' => 'Humör, energi, symtom, smärta och sjukdom.',
    'measures' => 'Även importerade, till exempel puls.',
    'food-diary' => 'Loggad mat och markeringar för hela dagar.',
    'workouts' =>
      'Med programkörningar och progression; starta programmet igen '
          'efteråt. En körning som fortsätter efter datumet behålls hel.',
    'foods' => 'Kräver att matdagboken rensas, eller att det ätna behålls.',
    'training-setup' =>
      'Även övningar och progressionsregler. Kräver att alla loggade pass '
          'rensas.',
    'gyms' => 'Kräver att loggade pass som använt dem rensas.',
    'goals' => 'Med avbockade rutiner.',
    'practices' => 'Kräver att övningspass och rutiner rensas.',
    'diet-plans' => 'Planer, cykler och dagtyper.',
    'measure-definitions' => 'Kräver att deras värden rensas.',
    _ => '',
  };
  String clearItems(int n) =>
      n == 0 ? 'Inget att radera' : plural(n, '1 post', '$n poster');
  String get clearKeepEaten => 'Behåll loggad mat som snabbregistreringar';
  String get clearReview => 'Granska och radera…';
  String get clearReviewTitle => 'Radera för gott?';
  String clearReviewBody(int n) =>
      '${plural(n, '1 post', '$n poster')} raderas. En säkerhetskopia '
      'sparas på telefonen först.';
  String clearCannot(String reason) => 'Kan inte rensas: $reason';
  String clearKept(String kind, int n) => switch (kind) {
    'run' => plural(
      n,
      '1 pass behålls: programkörningen fortsätter efter datumet.',
      '$n pass behålls: programkörningen fortsätter efter datumet.',
    ),
    'equipment' => plural(
      n,
      '1 sorts utrustning behålls: dina pass anger den.',
      '$n sorters utrustning behålls: dina pass anger dem.',
    ),
    _ => plural(
      n,
      '1 loggad post behålls som snabbregistrering.',
      '$n loggade poster behålls som snabbregistreringar.',
    ),
  };
  String clearDone(int n) =>
      plural(n, 'Raderade 1 post.', 'Raderade $n poster.');
  String get clearNothing => 'Här finns inget att rensa.';
  String get editMeals => 'Ändra måltider';
  String get mealsSaved => 'Måltiderna sparades';
  String get addMeal => 'Lägg till måltid';
  String get usualTime => 'Vanlig tid';
  String get noUsualTime => 'Ingen vanlig tid';
  String get clearTime => 'Ta bort tiden';
  String get mealNameHint => 'Ge varje måltid ett namn.';
  String get mealsHint =>
      'När du väljer en måltid sätts tiden till dess vanliga tid, eller till tiden för det som redan är loggat för måltiden.';

  @override
  String get thisAmount => 'Den här mängden';
  @override
  String get dayWithThis => 'Dagen med detta';
  @override
  String reachTarget(String nutrient, String amount) =>
      'Nå målet för $nutrient: $amount';
  @override
  String get waterFieldHelp =>
      'Valfritt. Lämnas fältet tomt uppskattas vattnet som det som återstår '
      'efter fett, kolhydrat, fiber, protein och salt.';
  @override
  String get waterIncludesEstimates =>
      'Vattnet i vissa livsmedel är uppskattat från näringsdeklarationen.';
  @override
  String cookedInWater(int grams) =>
      'Kokt i vatten: lägg till cirka $grams g vatten';
  @override
  String cookingWaterName(String food) => 'Kokvatten ($food)';
  @override
  String get shareProgram => 'Dela';
  @override
  String get saveProgramFile => 'Spara som fil';
  @override
  String get savedProgramFile => 'Programfilen sparades.';
  @override
  String get importSharedProgram => 'Importera ett delat program';
  @override
  String get importSharedProgramTitle => 'Importera delat program';
  @override
  String get notASharedProgram => 'Det här är inget delat program.';
  @override
  String sharedProgramWorkouts(int count) => 'Pass: $count';
  @override
  String sharedProgramLibrary(int count) =>
      'Övningar från övningsbiblioteket: $count';
  @override
  String sharedProgramNewExercises(String names) => 'Nya övningar: $names';
  @override
  String sharedProgramKept(String names) =>
      'Finns redan hos dig; dina behålls: $names';
  @override
  String programImported(String name) =>
      '$name har lagts till bland dina program.';
  @override
  String get measuredTimeRecorded => 'Den uppmätta tiden sparas.';
  @override
  String get tempoPerValue => 'Varje värde har sitt eget tempo';
  @override
  String get tempoFromSetting => 'Tempot kommer från en inställning ovan.';
  @override
  String tempoOf(String value) => 'Tempo för $value';
  @override
  String enterTempoFor(String value) =>
      'Ange tempot för $value som sekunder per fas, till exempel 3-1-2-0.';
  @override
  String get progressionRules => 'Progressionsregler';
  @override
  String get progressionRulesHint =>
      'Hur vikter och repetitioner ökar mellan pass';
  @override
  String get noProgressionRules =>
      'Inga progressionsregler ännu. Skapa en här, eller när du väljer en övning i ett pass.';
  @override
  String get rulesNote =>
      'En sparad regel kan inte ändras, eftersom pass och tidigare beslut hänvisar till den. Vill du ändra hur en övning ökar skapar du en ny regel och väljer den i passet.';
  @override
  String get newRule => 'Ny regel';
  @override
  String get ruleThreshold => 'Tröskelregel';
  @override
  String get ruleOrdinal => 'Nivåstege';
  @override
  String usedInWorkouts(String names) => 'Används i: $names';
  @override
  String get notUsedInWorkouts => 'Används inte i något pass.';
  @override
  String get exerciseGroups => 'Övningsgrupper';
  @override
  String get exerciseGroupsHint =>
      'Egna grupper av övningar, för att filtrera utvecklingen';
  @override
  String get noExerciseGroups => 'Inga grupper ännu.';
  @override
  String get newGroup => 'Ny grupp';
  @override
  String get editGroup => 'Ändra grupp';
  @override
  String get groupNeedsName => 'Ge gruppen ett namn.';
  @override
  String get groupEmpty => 'Inga övningar';
  @override
  String get exerciseGroupNote =>
      'En grupp samlar bara övningar för visning, och en övning kan ingå i flera. Varje övning behåller sin egen historik och progression.';
  @override
  String get noExercisesForGroup =>
      'Inga övningar ännu. Lägg först till dem i ett pass.';
  @override
  String get groupNoHistory => 'Inget loggat för övningarna i den här gruppen.';
  @override
  String get allGroups => 'Alla';
  @override
  String get hotDay => 'Varm dag';
  @override
  String get sauna => 'Bastu';
  @override
  String waterTargetRaised(String amount) => 'Målet höjt med $amount';
  @override
  String get waterTargetBack => 'Målet är tillbaka på det vanliga';
  @override
  String get waterExtraNote =>
      'Hur mycket mer du ska dricka väljer du själv: behovet i värme skiljer sig för mycket mellan personer för att ge en siffra. Att väga dig före och efter visar din egen förlust.';
  @override
  String get waterExtraLabel => 'Lägg till dagens mål (ml)';
  @override
  String get waterExtraRange => 'Ange 1–5000 ml.';
  @override
  String get galpinSwitch => 'Visa Galpins tumregel';
  @override
  String get galpinNote =>
      'För dagar med ett loggat pass: kroppsvikt i kg × 2 ml var 15–20 minut under träning, 50–100 % mer en varm dag. Från Huberman Labs nyhetsbrev (2023); en tumregel, inte en prövad riktlinje, och läggs inte till målet.';
  @override
  String galpinLine(String low, String high, String minutes) =>
      'Galpins tumregel: $low–$high till för $minutes min träning (ingår inte i målet)';
  @override
  String get galpinNeedsMass =>
      'Galpins tumregel: logga en vägning för att se den.';
  @override
  String get bodyFront => 'Framsida';
  @override
  String get bodyBack => 'Baksida';
  @override
  String get setsUnder5 => 'under 5 set i veckan';
  @override
  String get sets5to9 => '5–9';
  @override
  String get sets10plus => '10 eller fler';
  @override
  String get weeklySetsNote =>
      'Grupperna av set per vecka som Schoenfeld, Ogborn och Krieger (2017) jämförde; de fann mer muskeltillväxt med fler set per vecka. De beskriver hur mycket du gjort och är inget mål.';
  @override
  String get assistantTitle => 'Assistent';
  @override
  String get assistantHint => 'Fråga en AI-tjänst om dina data';
  @override
  String get assistantIntro =>
      'BodyTMI har ingen egen AI. Du kan ansluta en tjänst du själv väljer (på din egen dator eller på nätet) och ställa frågor om dina data. Den läser dem genom ett fast antal uppslagningar och kan inte ändra något.';
  @override
  String get assistantSetUp => 'Ställ in';
  @override
  String get assistantNoConversations => 'Inga samtal än.';
  @override
  String get newConversation => 'Nytt samtal';
  @override
  String get assistantSettingsTitle => 'Inställningar för assistenten';
  @override
  String get assistantEndpoint => 'Tjänstens adress';
  @override
  String get assistantEndpointHelp =>
      'Basadressen till en OpenAI-kompatibel tjänst, till exempel http://192.168.1.20:8080/v1';
  @override
  String get assistantModel => 'Modell';
  @override
  String get assistantModelHelp => 'Modellens namn så som tjänsten anger det';
  @override
  String get assistantKey => 'API-nyckel (valfri)';
  @override
  String get assistantKeyHelp =>
      'Sparas i telefonens nyckellager, aldrig i profilen eller i säkerhetskopior.';
  @override
  String get assistantKeySaved =>
      'En nyckel är sparad för den här adressen. Lämna tomt för att behålla den.';
  @override
  String get assistantRemoveKey => 'Ta bort den sparade nyckeln';
  @override
  String get assistantHttpWarning =>
      'Adressen är inte krypterad (http). Det går bra för en tjänst i ditt eget nätverk; över internet kan andra läsa det som skickas.';
  @override
  String get assistantWhatIsSent => 'Vad som skickas';
  @override
  String get assistantWhatIsSentBody =>
      'Dina frågor, och de data tjänsten slår upp för att svara (till exempel vikt, mat, sömn eller träning för de datum den frågar om), skickas till den här adressen. BodyTMI kan inte styra vad tjänsten sparar. Varje samtal visar exakt vad som skickades.';
  @override
  String get assistantSendTitle => 'Skicka till den här tjänsten?';
  @override
  String assistantSendBody(String endpoint) =>
      'Din fråga och de data som behövs för att svara skickas till $endpoint. BodyTMI kan inte styra vad tjänsten sparar.';
  @override
  String get send => 'Skicka';
  @override
  String get assistantAsk => 'Fråga om dina data';
  @override
  String assistantWaiting(String model) => 'Väntar på $model…';
  @override
  String assistantFrom(String model, String host) =>
      'Från $model på $host, inte från BodyTMI';
  @override
  String assistantLookups(int n) =>
      "${plural(n, '$n uppslagning skickad', '$n uppslagningar skickade')} till tjänsten";
  @override
  String get assistantLookupError => 'Gav ett fel till tjänsten';
  @override
  String assistantCharacters(String n) => '$n tecken';
  @override
  String get assistantSentContent => 'Skickat till tjänsten';
  @override
  String get assistantFailed => 'Tjänsten svarade inte';
  @override
  String get assistantLimitReached =>
      'Tjänsten använde alla sina uppslagningar för den här frågan och svarade utifrån det den hade.';
  @override
  String get deleteConversation => 'Ta bort samtalet';
  @override
  String get deleteConversationBody =>
      'Det tas bort från telefonen. Det som redan skickats till tjänsten finns kvar där.';
  @override
  String get deleteAllConversations => 'Ta bort alla samtal';
  @override
  String get sharePackTitle => 'Dela en sammanfattning';
  @override
  String get sharePackHint =>
      'Gör en sammanfattning av dina data att klistra in i valfri AI-tjänst eller app. Inget skickas förrän du kopierar eller delar den.';
  @override
  String get packTopicLabel => 'Ämne';
  @override
  String packTopic(String id) => switch (id) {
    'overview' => 'Översikt',
    'body' => 'Kropp',
    'food' => 'Mat och dryck',
    'sleep' => 'Sömn',
    'training' => 'Träning',
    'plans' => 'Planer och mål',
    _ => id,
  };
  @override
  String get packPeriod => 'Period';
  @override
  String packLastDays(int n) => 'Senaste $n dagarna';
  @override
  String get packIncludeQuestion => 'Börja med en föreslagen fråga';
  @override
  String get packCreate => 'Skapa sammanfattning';
  @override
  String get packNotice =>
      'När du kopierar eller delar lämnar texten BodyTMI. Vad den mottagande appen eller tjänsten gör med den kan BodyTMI inte styra. Läs igenom den först.';
  @override
  String packCharacters(String n) => '$n tecken';
  @override
  String packNotIncluded(int n) =>
      "${plural(n, '$n del', '$n delar')} kunde inte tas med; sammanfattningen anger vilka.";
  @override
  String get packTooLarge =>
      'Sammanfattningen är för stor. Välj en kortare period.';
  @override
  String get copy => 'Kopiera';
  @override
  String get copiedText => 'Kopierat';
  @override
  String get shareAction => 'Dela';
  @override
  String get packAnswerLanguage => 'Svara på svenska.';
  @override
  String get assistantContextMode => 'Modellen kan inte slå upp saker';
  @override
  String get assistantContextModeHint =>
      'För modeller utan verktygsanrop: en sammanfattning av dina data skickas med frågan i stället, och tjänsten kan inte be om mer.';
  @override
  String assistantSendBodyContext(String endpoint) =>
      'Din fråga och de sammanfattningar av dina data du skickar med den går till $endpoint. BodyTMI kan inte styra vad tjänsten sparar.';
  @override
  String get contextNone => 'Ingen sammanfattning med den här frågan';
  @override
  String contextLine(String topics, int days) =>
      'Med den här frågan: $topics, senaste $days dagarna';
  @override
  String get contextChooseTitle => 'Sammanfattning att skicka';
  @override
  String assistantSummariesSent(int n) =>
      "${plural(n, '$n sammanfattning skickad', '$n sammanfattningar skickade')} till tjänsten";
  @override
  String assistantSummaryOf(String topic, String from, String until) =>
      'Sammanfattning: $topic, $from till $until';
  @override
  String get assistantDrafts => 'Låt tjänsten föreslå mål och försök';
  @override
  String get assistantDraftsHint =>
      'Av om du inte slår på det. Ett förslag ändrar ingenting förrän du godkänner det här; tjänsten kan också be BodyTMI granska din kostplan, och eventuella förslag från det väntar i Kostplan. Den kan aldrig själv ändra data, planer eller mål.';
  @override
  String get suggestionsTitle => 'Förslag';
  @override
  String get suggestionGoal => 'Föreslaget mål';
  @override
  String get suggestionTrial => 'Föreslaget försök';
  @override
  String suggestionFrom(String model, String host) =>
      'Föreslaget av $model på $host, inte av BodyTMI';
  @override
  String get suggestionAccept => 'Godkänn';
  @override
  String get suggestionDecline => 'Avböj';
  @override
  String get suggestionAccepted =>
      'Tillagt. Du hittar det under Mål och försök.';
  @override
  String suggestionBaseline(String from, String until) =>
      'Jämförelseperiod $from till $until';
  @override
  String suggestionTrialPeriod(String from, String until) =>
      'Försök $from till $until';
  @override
  String suggestionFromDate(String from) => 'från $from';
  @override
  String suggestionToDate(String until) => 'till $until';
  @override
  String targetAtLeast(String v) => 'minst $v';
  @override
  String targetAtMost(String v) => 'högst $v';
  @override
  String targetWithin(String a, String b) => '$a till $b';
  @override
  String get stepBy => 'Vikten ökar med';
  @override
  String get stepFixed => 'Ett fast steg';
  @override
  String get stepEquipment => 'Utrustningens nästa läge';
  @override
  String get stepEquipmentHelp =>
      'Använder nästa vikt som passets valda utrustning kan lastas med. Steget ovan används när ingen utrustning är vald.';
  @override
  String get equipmentMaximum => 'Stanna vid utrustningens tyngsta vikt';
  @override
  String get equipmentMaximumHelp =>
      'Vikten går aldrig över vad den använda utrustningen kan lastas med.';
  @override
  String equipmentSteps(String name, String step, String highest) =>
      '$name: minsta steg $step, upp till $highest';
  @override
  String stepNotLoadable(String step, String name, String smallest) =>
      '$step går inte att lasta på $name, vars minsta steg är $smallest.';
  @override
  String get deloadField => 'Avlastning';
  @override
  String get noDeload => 'Ingen (misslyckade pass räknas bara)';
  @override
  String get newDeload => 'Ny avlastning';
  @override
  String get newDeloadEllipsis => 'Ny avlastning…';
  @override
  String get deloadNote =>
      'Efter så här många misslyckade pass i rad på en övning minskar vikten och repsen börjar om. Du godkänner eller avböjer det efter passet.';
  @override
  String deloadName(String after, String percent) =>
      'Efter $after misslyckade pass, $percent % lättare';
  @override
  String get deloadsTitle => 'Avlastningar';
  @override
  String get noDeloads => 'Inga avlastningar än.';
  @override
  String get deloadsNote =>
      'En sparad avlastning ändras aldrig, eftersom pass hänvisar till den; en annan är en ny avlastning.';
  @override
  String rangeName(String low, String high) =>
      '$low–$high reps, sedan mer vikt';
  @override
  String ruleRange(String low, String high) =>
      '$low–$high reps, sedan ökar vikten';
  @override
  String get rangeNote =>
      'Dubbel progression: varje pass en rep till på varje set. När alla set når toppen av intervallet ökar vikten och repsen börjar om längst ned. Hur mycket vikten ökar, och eventuell avlastning, ställs in på varje övning.';
  @override
  String progressionStepNote(String step) => '+$step';
  @override
  String get ladderDeloadHelp =>
      'På en nivåstege går en avlastning tillbaka till nivån som regeln anger; procentsatsen används inte.';
  @override
  String deleteBlueprintProgramBody(int workouts, int rules) =>
      'Detta tar bort programmet tillsammans med det som mallen skapade för det: $workouts pass och $rules progressionsregler. Inget har loggats med dem. Själva mallen finns kvar.';
  @override
  String allExercises(int n) => 'Alla övningar ($n)';
  @override
  String allWorkouts(int n) => 'Alla pass ($n)';
  @override
  String get timedWithWeight => 'Med vikt';
  @override
  String get timedWithWeightNote =>
      'För håll och bärövningar med vikt, till exempel resväskebärning.';
  @override
  String get timeAndWeight => 'Tid och vikt';
  @override
  String timeRangeName(String low, String high) =>
      '$low–$high s, sedan mer vikt';
  @override
  String ruleTimeRange(String low, String high, String step) =>
      '$low till $high, $step mer varje pass, sedan ökar vikten';
  @override
  String get timeRangeNote =>
      'Dubbel progression på tid: varje pass hålls varje set lite längre. När alla set når toppen av intervallet ökar vikten och tiden börjar om längst ned. Hur mycket vikten ökar, och eventuell avlastning, ställs in på varje övning.';
  @override
  String get enterTimeRange =>
      'Ange ett intervall i sekunder, t.ex. 30 till 60.';
  @override
  String get enterTimeStep =>
      'Ange hur många sekunder som läggs till varje pass, högst intervallets bredd.';
  @override
  String get secondsFrom => 'Från (sekunder)';
  @override
  String get secondsTo => 'Till (sekunder)';
  @override
  String get secondsMore => 'Lägg till varje pass (sekunder)';
  @override
  String targetAt(String time) => 'mål $time';
  @override
  String targetReached(String time) => 'mål $time nått';
  @override
  String topReached(String time) => 'intervallets topp, $time, nådd';
  @override
  String get fixedTarget => 'Behåll målet längst ned';
  @override
  String get fixedTargetHelp =>
      'All tid från intervallets botten räknas; målet höjs inte mellan passen.';
  @override
  String fixedTimeName(String low, String high) =>
      'Minst $low s; mer vikt vid $high s';
  @override
  String ruleFixedTime(String low, String high) =>
      'Minst $low per set; när alla set når $high ökar vikten';
  @override
  String get fixedTimeNote =>
      'Målet ligger kvar längst ned i intervallet: att hålla varje set minst så länge är ett bra pass. När alla set når toppen av intervallet ökar vikten. Hur mycket vikten ökar, och eventuell avlastning, ställs in på varje övning.';
  @override
  String get addTime => 'Mer tid';
  @override
  String get setsHeading => 'Set';
  @override
  String get setsField => 'Set';
  @override
  String get upToOptional => 'Upp till (valfritt)';
  @override
  String get repRangeHelp => 'För ett intervall som 6–9';
  @override
  String get timeRangeHelp => 'För ett intervall som 30–60';
  @override
  String get byRange => 'Öka vikten vid intervallets topp';
  @override
  String get byRepRangeHelp =>
      'En rep till på varje set varje pass. När alla set når toppen av intervallet ökar vikten och repsen börjar om längst ned.';
  @override
  String get byTimeRangeHelp =>
      'När alla set når toppen av intervallet ökar vikten och tiden börjar om längst ned.';
  @override
  String get secondsMoreHelp =>
      '0 behåller målet längst ned: all tid därifrån och uppåt räknas.';
  @override
  String get exerciseDetails => 'Detaljer';
  @override
  String get exerciseDetailsNote =>
      'Utrustning, uppställningsnotering, tempo och andra val';
  @override
  String get enterSets => 'Ange antal set, 1 till 50.';
  @override
  String aimFor(String effort) => 'Sikta på $effort';
  @override
  String percentOfFirst(String percent) => '$percent % av #1';
  @override
  String get effortColumn => 'Ansträngning';
  @override
  String get restSecondsField => 'Vila (s)';
  @override
  String exerciseCount(int count) =>
      plural(count, '1 övning', '$count övningar');
  @override
  String workoutDays(int count) => plural(count, '1 pass', '$count pass');
  @override
  String copyOf(String name) => '$name kopia';
  @override
  String get workoutSavedPlain => 'Passet sparat';
  @override
  String get workoutChangedSince => 'Passet har ändrats sedan dess';
  @override
  String get dayWithNewWorkout => 'Nytt pass';
  @override
  String get backoffSets => 'Nedtrappningsset';
  @override
  String get backoffSetsField => 'Nedtrappningsset';
  @override
  String get backoffSetsHelp =>
      'Valfritt. Lättare set efter de ovan, som en andel av deras vikt.';
  @override
  String get backoffPercent => 'Av första setet';
  @override
  String get enterBackoffSets => 'Ange antal nedtrappningsset, 1 till 20.';
  @override
  String get enterBackoffPercent =>
      'Ange nedtrappningsvikten som en procentsats över 0 (högst 200).';
  @override
  String get howMany => 'Antal';
  @override
  String get backoffRestHelp => 'Tomt: samma som ovan';
  @override
  String plusBackoff(int count) => '+ $count nedtrappning';
  @override
  String get noLibraryMatches =>
      'Inget i biblioteket med det namnet. Prova färre eller kortare ord, '
      'eller lägg till det som en ny övning.';
  @override
  String get nothingToDecide => 'Inget att besluta: målen är kvar som de är.';

  // Reminders per item (measure_reminder.dart).
  @override
  String logItem(String item) => 'Logga $item';
  @override
  String remindMe(String item) => 'Påminn mig: $item';
  @override
  String get remindMeToMeasure => 'Påminn mig att mäta:';
  @override
  String get stopReminding => 'Sluta påminna mig';
  @override
  String get skipThisTime => 'Hoppa över den här gången';
  @override
  String get routineSkipped => 'överhoppad';
  @override
  String dueSince(String date) => 'skulle göras $date';
  @override
  String get dueNow => 'dags i dag';
  @override
  String nextOn(String date) => 'nästa $date';
  @override
  String get dueMeasurements => 'Dags att mäta';
  @override
  String get changeSchedule => 'Ändra dagar och tid';
  @override
  String get measurement => 'Mätning';
  @override
  String get whatToMeasure => 'Vad som ska mätas';
  @override
  String get chooseWhatToMeasure => 'Välj vad som ska mätas.';
  @override
  String get onDays => 'Valda dagar';
  @override
  String get everyNWeeks => 'Med veckors mellanrum';
  @override
  String get everyNMonths => 'Med månaders mellanrum';
  @override
  String get weeksBetween => 'Veckor emellan';
  @override
  String get monthsBetween => 'Månader emellan';
  @override
  String get intervalHelp =>
      'Räknas från när du senast loggade eller hoppade över.';
  @override
  String get intervalDayHelp =>
      'Valfritt: den veckodag som är närmast det datumet.';
  @override
  String get enterInterval => 'Ange ett heltal från 1 till 52.';
  @override
  String get chooseADay => 'Välj minst en dag.';
  @override
  String get staysDueNote => 'Ligger kvar tills du loggar eller hoppar över.';
  @override
  String get lapsesNote => 'En missad dag släpps; nästa kommer som vanligt.';
  @override
  String get everyDay => 'Varje dag';
  @override
  String everyWeekday(int day) => '${prettyId(weekdays[day - 1])}ar';
  @override
  String weekdayShort(int day) => prettyId(weekdays[day - 1].substring(0, 3));
  @override
  String everyInterval(int count, String unit) {
    final what = unit == 'week' ? 'vecka' : 'månad';
    return switch (count) {
      1 => 'Varje $what',
      2 => 'Varannan $what',
      _ when const {1, 2}.contains(count % 10) && count ~/ 10 != 1 =>
        'Var $count:a $what',
      _ => 'Var $count:e $what',
    };
  }

  @override
  String get stop => 'Stoppa';
  @override
  String get audioChannel => 'Ljuduppspelning';
  @override
  String get trackKeepsPlaying =>
      'Du kan släcka skärmen; ljudet och timern fortsätter.';
  @override
  String get fallAsleep => 'Somna';
  @override
  String get fallAsleepNote =>
      'Musik, regn, en berättelse, yoga nidra: ditt eget ljud. Det spelar vidare med släckt skärm, och inget ringer när det är slut.';
  @override
  String get sleepTimer => 'Stoppa efter';
  @override
  String get wholeTrack => 'Hela filen';
  @override
  String get wholeTrackNote => 'Spelas en gång, till slutet.';
  @override
  String get sleepTimerNote =>
      'Upprepas om filen är kortare, och tonas ut på slutet.';
  @override
  String get removeSleepTrackBody =>
      'Bara länken tas bort; filen och nätterna den spelades finns kvar.';
  @override
  String get audioCannotPlay => 'Ljudet gick inte att spela.';
  @override
  String audioStopsIn(String time) => 'Stoppar om $time';
  @override
  String audioPlayedAt(String title, String when) => 'Spelades $when: $title';

  @override
  String audioThatNight(String title) => 'Ljud vid läggdags: $title';

  @override
  String get deepRest => 'Djup vila';
  @override
  String get deepRestNote =>
      'NSDR, yoga nidra: vila liggande men vaken, med en inspelning eller en bestämd tid. Något att prova; det ersätter inte sömn och räknas inte som sömn.';
  @override
  String get addDeepRest => 'Lägg till djup vila';
  @override
  String get deepRestInPractices => 'Vila vaken? Djup vila';
  @override
  String get sessionSettings => 'Klockor, skattningar och sparande';
  @override
  String get askCalmSleepy => 'Fråga hur lugn och sömnig du är';
  @override
  String get never => 'Aldrig';
  @override
  String get ratingAfter => 'Efteråt';
  @override
  String get ratingBeforeAfter => 'Före och efter';
  @override
  String get ratingCalm => 'Lugn';
  @override
  String get ratingSleepy => 'Sömnig';
  @override
  String get saveWhenDone => 'Spara av sig själv';
  @override
  String get saveWhenDoneNote =>
      'När tiden är ute eller inspelningen är slut. Avslutar du tidigare får du frågan.';
  @override
  String get savedByItself => 'Sparat. Skattningar är frivilliga.';

  @override
  String get dayTimers => 'Dagstimrar';
  @override
  String get dayTimer => 'Dagstimer';
  @override
  String get dayTimersHint => 'sitta och stå, pauser, lunch';
  @override
  String get dayTimersNote =>
      'Timrar genom dagen, en efter en, med en signal vid varje byte. De håller tiden även när appen är stängd.';
  @override
  String get addDayTimer => 'Lägg till en dagstimer';
  @override
  String get workDay => 'Arbetsdag';
  @override
  String get startFromWorkDay => 'Utgå från en exempeldag';
  @override
  String get startEmpty => 'Börja tomt';
  @override
  String get timerSit => 'Sitt';
  @override
  String get timerStand => 'Stå';
  @override
  String get timerLunch => 'Lunch';
  @override
  String get timerMorning => 'Förmiddag';
  @override
  String get timerAfternoon => 'Eftermiddag';
  @override
  String get timerLabel => 'Timer';
  @override
  String get circuit => 'Slinga';
  @override
  String get wholeDay => 'Hela dagen';
  @override
  String get putInCircuit => 'Lägg i en slinga';
  @override
  String get noChime => 'ingen signal';
  @override
  String get chimeAtEnd => 'Signal vid slutet';
  @override
  String get endsByRounds => 'Varv';
  @override
  String get endsByTime => 'Tid';
  @override
  String get endsByRoundsNote =>
      'Upprepas så många gånger. Hoppar du över en timer slutar den tidigare.';
  @override
  String get endsByTimeNote =>
      'Upprepas tills så lång tid har gått och slutar då direkt, även mitt i en timer.';
  @override
  String get roundsCount => 'Antal varv';
  @override
  String get emptyCircuitNote =>
      'Lägg en timer i varje slinga för att se tiderna.';
  @override
  String get cutShort => 'avkortad';
  @override
  String get pausedLabel => 'Pausad';
  @override
  String get mutedLabel => 'Ljudlös';
  @override
  String get mute => 'Stäng av ljudet';
  @override
  String get unmute => 'Sätt på ljudet';
  @override
  String get skipTimer => 'Hoppa över';
  @override
  String get postponeFive => '+5 min';
  @override
  String get skipCircuit => 'Hoppa över slingan';
  @override
  String get pausedTimesNote => 'Tider om du fortsätter nu:';
  @override
  String get deleteStartedDay => 'Ta bort den här dagen?';
  @override
  String get deleteStartedDayBody =>
      'Bara den här starten tas bort; dagstimern finns kvar. Om den pågår stoppas den.';
  @override
  String get deleteWithRuns => 'Ta bort med dess dagar';
  @override
  String get chimesNeedPermission =>
      'Startad, men aviseringar är avstängda för BodyTMI, så inga signaler hörs. Slå på dem i telefonens inställningar.';
  @override
  String get dayTimerSilentChannel => 'Dagstimer, ljudlös';
  @override
  String dayTimerChannel(String sound) => 'Dagstimer: $sound';
  @override
  String untilTime(String time) => 'till $time';
  @override
  String thenNext(String name) => 'sedan $name';
  @override
  String dayTimerFinished(String name) => '$name är slut';
  @override
  String skipRestOf(String name) => 'Hoppa över resten av $name';
  @override
  String showAllCount(int count) => 'Visa alla $count';
  @override
  String dayEndsAt(String time) => 'Slutar $time';
  @override
  String startingAt(String time) => 'Från $time';
  @override
  String startedDays(int count) => 'Startade dagar ($count)';
  @override
  String dayTimerHasRuns(int count) =>
      'Den har startats $count gånger. Arkivera den för att dölja den och behålla dagarna, eller ta bort den med dem.';
  @override
  String timesRounds(int count) => '× $count';
  @override
  String forLength(String length) => 'i $length';

  @override
  String get remindMeOfThis => 'Påminn mig';
  @override
  String get atAClockTime => 'Klockslag';
  @override
  String get beforeAnchor => 'Före';
  @override
  String get afterAnchor => 'Efter';
  @override
  String anchorName(String anchor) => switch (anchor) {
    'wake' => 'Uppvaknande',
    'bedtime' => 'Läggdags',
    'sunrise' => 'Soluppgång',
    _ => 'Solnedgång',
  };
  @override
  String relativeTime(String anchor, int minutes) {
    final name = switch (anchor) {
      'wake' => 'uppvaknandet',
      'bedtime' => 'läggdags',
      'sunrise' => 'soluppgången',
      _ => 'solnedgången',
    };
    if (minutes == 0) return 'Vid $name';
    final m = minutes.abs();
    return '${m % 60 == 0 ? '${m ~/ 60} h' : '$m min'} '
        '${minutes < 0 ? 'före' : 'efter'} $name';
  }

  @override
  String anchorSource(String clock, String anchor, String time, String basis) =>
      'I dag $clock. ${anchorName(anchor)} är $time, ${switch (basis) {
        'actual' => 'som loggat',
        'planned' => 'enligt ditt sömnschema',
        'usual' => 'din vanliga tid de senaste fyra veckorna',
        _ => 'där du bor; tiden följer årstiderna',
      }}.';
  @override
  String anchorMissing(String anchor) => switch (anchor) {
    'wake' || 'bedtime' => 'Ingen tid är känd än, så det kommer ingen påminnelse. Ange ett sömnschema under Sömn, eller logga fem nätter.',
    _ => 'Ingen tid i dag. Ange din plats under Om dig; långt norrut kan solen utebli eller vara uppe hela dygnet.',
  };

  @override
  String addTo(String meal) => 'Lägg till i $meal';
  @override
  String usuallyAt(String meal) => 'Vanligt till ${meal.toLowerCase()}';
  @override
  String get otherRecentFoods => 'Annat du brukar logga';
  @override
  String get allYourFoods => 'Alla dina livsmedel';
  @override
  String sameAs(String meal, String day) => '$meal som $day';
  @override
  String logUsual(String food, String amount) => 'Logga $food, $amount';
  @override
  String unlog(String food) => 'Ta bort $food igen';
  @override
  String get alreadyLogged => 'Loggat';
  @override
  String mealSoFar(String meal, int count, String kcal) =>
      '$meal: ${items(count)} · $kcal kcal';
  @override
  String mealEmptySoFar(String meal) => '$meal: inget loggat än';
  @override
  String removedEntry(String name) => '$name borttaget';
  @override
  String get newPortion => 'Ny portion';
  @override
  String get portionNameLabel => 'Portion';
  @override
  List<String> get commonPortions => const [
    'dl',
    'msk',
    'tsk',
    'krm',
    'st',
    'skiva',
  ];
  @override
  String get newPortionHint =>
      'Vad en sådan väger. Den sparas med livsmedlet till nästa gång.';
}
