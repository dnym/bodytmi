import 'dart:convert';
import 'dart:io';

import 'package:bodytmi_core/bodytmi_core.dart';
import 'package:flutter/services.dart' show MethodChannel;
import 'package:health/health.dart';
import 'package:material_ui/material_ui.dart';

import 'format.dart';
import 'l10n/strings.dart';
import 'profile.dart';
import 'widgets.dart';

/// Where daily step totals come from; tests use a fake.
abstract interface class StepsSource {
  /// Health Connect is installed and usable on this phone.
  Future<bool> available();

  /// Steps may be read (asks nothing).
  Future<bool> permitted();

  /// Asks for read access to steps; true when granted.
  Future<bool> authorize();

  /// The deduplicated total between [start] and [end], or null when no
  /// app wrote steps for it.
  Future<int?> total(DateTime start, DateTime end);

  /// The individual step records between [start] and [end], with the app
  /// (package) that wrote each.
  Future<List<StepRecord>> records(DateTime start, DateTime end);

  /// The app's display name for a writing package, or null when unknown.
  Future<String?> label(String origin);
}

/// One step record as Health Connect stores it.
final class StepRecord {
  const StepRecord(this.origin, this.from, this.to, this.steps);

  /// The package of the app that wrote it.
  final String origin;
  final DateTime from, to;
  final int steps;
}

/// Steps per local day from [origin]'s records only: a record crossing
/// midnight is split by the share of its time in each day. Days are
/// `(isoDate, start, end)`; days without steps are left out.
Map<String, int> dailyStepTotals(
  List<StepRecord> records,
  String origin,
  List<(String, DateTime, DateTime)> days,
) {
  final out = <String, int>{};
  for (final (date, start, end) in days) {
    var sum = 0.0;
    for (final r in records) {
      if (r.origin != origin) continue;
      final span = r.to.difference(r.from).inMilliseconds;
      if (span <= 0) {
        if (!r.from.isBefore(start) && r.from.isBefore(end)) sum += r.steps;
        continue;
      }
      final a = r.from.isAfter(start) ? r.from : start;
      final b = r.to.isBefore(end) ? r.to : end;
      final overlap = b.difference(a).inMilliseconds;
      if (overlap > 0) sum += r.steps * overlap / span;
    }
    final steps = sum.round();
    if (steps > 0) out[date] = steps;
  }
  return out;
}

/// Total steps per writing app in [records].
Map<String, int> stepsByOrigin(List<StepRecord> records) {
  final out = <String, int>{};
  for (final r in records) {
    out[r.origin] = (out[r.origin] ?? 0) + r.steps;
  }
  return out;
}

/// Which Health Connect source the app counts steps from on this phone:
/// null counts Health Connect's merged total of every app. Kept beside
/// the profile (`<profile>.steps.json`), like the language, because the
/// sources belong to the phone.
final class StepsOrigin {
  static File _file(String profilePath) => File('$profilePath.steps.json');

  static Future<String?> load(String profilePath) async {
    try {
      final json = jsonDecode(await _file(profilePath).readAsString());
      return (json as Map)['origin'] as String?;
    } on Object {
      return null;
    }
  }

  static Future<void> save(String profilePath, String? origin) =>
      _file(profilePath)
          .writeAsString(jsonEncode({'schemaVersion': 1, 'origin': origin}));
}

/// Health Connect through the `health` plugin, read-only.
final class HealthConnectSteps implements StepsSource {
  final _health = Health();
  bool _configured = false;

  Future<void> _ready() async {
    if (_configured) return;
    await _health.configure();
    _configured = true;
  }

  @override
  Future<bool> available() async {
    await _ready();
    return await _health.getHealthConnectSdkStatus() ==
        HealthConnectSdkStatus.sdkAvailable;
  }

  @override
  Future<bool> permitted() async {
    await _ready();
    return await _health.hasPermissions(
          const [HealthDataType.STEPS],
          permissions: const [HealthDataAccess.READ],
        ) ??
        false;
  }

  @override
  Future<bool> authorize() async {
    await _ready();
    return _health.requestAuthorization(
      const [HealthDataType.STEPS],
      permissions: const [HealthDataAccess.READ],
    );
  }

  @override
  Future<int?> total(DateTime start, DateTime end) async {
    await _ready();
    return _health.getTotalStepsInInterval(start, end);
  }

  @override
  Future<List<StepRecord>> records(DateTime start, DateTime end) async {
    await _ready();
    final points = await _health.getHealthDataFromTypes(
      types: const [HealthDataType.STEPS],
      startTime: start,
      endTime: end,
    );
    return [
      for (final p in points)
        if (p.value case final NumericHealthValue v)
          StepRecord(
            // Android reports the writing app's package as the source name.
            p.sourceId.isNotEmpty ? p.sourceId : p.sourceName,
            p.dateFrom,
            p.dateTo,
            v.numericValue.round(),
          ),
    ];
  }

  static const _labels = MethodChannel('org.bodytmi.app/app-labels');

  @override
  Future<String?> label(String origin) async {
    try {
      return await _labels.invokeMethod<String>('label', origin);
    } on Object {
      return null;
    }
  }
}

/// The source the app uses; tests replace it.
StepsSource stepsSource = HealthConnectSteps();

/// The import namespace for Health Connect daily totals.
const healthConnectNamespace = 'health-connect';

/// Imports one deduplicated step total per local day for the last [days]
/// days (today included) as `steps` observations, keyed by date so a day
/// is never counted twice; a day whose total grew since (today, or late
/// band syncs) is updated. Days without steps are left out, never zero.
/// Returns the days Health Connect had steps for and the days written.
Future<({int found, int written})> importSteps(
  ProfileClient profile, {
  int days = 30,
  DateTime? now,
  StepsSource? source,
}) async {
  final from = source ?? stepsSource;
  final origin = await StepsOrigin.load(profile.path);
  final clock = now ?? DateTime.now();
  final today = DateTime(clock.year, clock.month, clock.day);
  final windows = [
    for (var i = days - 1; i >= 0; i--)
      (
        isoDate(DateTime(today.year, today.month, today.day - i)),
        DateTime(today.year, today.month, today.day - i),
        i == 0 ? clock : DateTime(today.year, today.month, today.day - i + 1),
      ),
  ];
  final totals = <String, int>{};
  var label = 'Health Connect';
  if (origin == null) {
    for (final (date, start, end) in windows) {
      final steps = await from.total(start, end);
      if (steps != null && steps > 0) totals[date] = steps;
    }
  } else {
    totals.addAll(
      dailyStepTotals(
        await from.records(windows.first.$2, clock),
        origin,
        windows,
      ),
    );
    label = 'Health Connect: ${await from.label(origin) ?? origin}';
  }
  final observations = <Object?>[
    for (final MapEntry(key: date, value: steps) in totals.entries)
      <String, Object?>{
        'sourceId': 'day-$date',
        'measure': 'steps',
        'date': date,
        'value': <String, Object?>{'value': '$steps', 'unit': 'step'},
        'source': label,
      },
  ];
  if (observations.isEmpty) return (found: 0, written: 0);
  final document = <String, Object?>{
    'format': 'bodytmi-observation-import/1',
    'source': <String, Object?>{
      'namespace': healthConnectNamespace,
      'app': 'Health Connect',
    },
    'observations': observations,
  };
  final result = await profile.write<Map<String, Object?>>(
    'observation import-apply',
    {'document': document, 'confirm': true, 'onChanged': 'update'},
  );
  final counts = (result['counts'] as Map?) ?? const {};
  return (
    found: observations.length,
    written:
        ((counts['new'] as int?) ?? 0) + ((counts['changed'] as int?) ?? 0),
  );
}

/// Opens Steps from Health Connect (from More).
Future<void> openHealthConnect(BuildContext context) => Navigator.of(context)
    .push(MaterialPageRoute<void>(builder: (_) => const HealthConnectScreen()));

final class HealthConnectScreen extends StatefulWidget {
  const HealthConnectScreen({super.key});

  @override
  State<HealthConnectScreen> createState() => _HealthConnectScreenState();
}

final class _HealthConnectScreenState extends State<HealthConnectScreen> {
  bool? available;
  bool permitted = false;
  bool busy = false;
  String? message;
  List<Map<String, Object?>> recent = const [];

  /// The counted source ('' = Health Connect's merged total) and the
  /// sources seen in the last week: origin → (name, steps).
  String origin = '';
  int? mergedWeek;
  Map<String, (String, int)> sources = const {};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (available == null) _check();
  }

  Future<void> _check() async {
    final ok = await stepsSource.available();
    final allowed = ok && await stepsSource.permitted();
    if (!mounted) return;
    setState(() {
      available = ok;
      permitted = allowed;
    });
    await _loadRecent();
    if (allowed) await _loadSources();
  }

  Future<void> _loadSources() async {
    final path = ProfileScope.of(context).path;
    final now = DateTime.now();
    final weekAgo = DateTime(now.year, now.month, now.day - 6);
    try {
      final saved = await StepsOrigin.load(path);
      final merged = await stepsSource.total(weekAgo, now);
      final records = await stepsSource.records(weekAgo, now);
      // Counted like the imported days: records crossing the window's
      // edge only add their share inside it.
      final named = <String, (String, int)>{
        for (final origin in stepsByOrigin(records).keys)
          origin: (
            await stepsSource.label(origin) ?? origin,
            dailyStepTotals(records, origin, [
                  ('week', weekAgo, now),
                ])['week'] ??
                0,
          ),
      };
      if (!mounted) return;
      setState(() {
        origin = saved ?? '';
        mergedWeek = merged;
        sources = named;
      });
    } on Object {
      // Without records the choice is simply not offered.
    }
  }

  Future<void> _choose(String value) async {
    final path = ProfileScope.of(context).path;
    await StepsOrigin.save(path, value.isEmpty ? null : value);
    if (!mounted) return;
    setState(() => origin = value);
    await _import();
  }

  Future<void> _loadRecent() async {
    final rows = await ProfileScope.of(context)
        .call<List<Object?>>('observation list', {'measure': 'steps'});
    if (!mounted) return;
    setState(() {
      recent = [
        for (final r in rows.cast<Map<String, Object?>>())
          if (r['deleted'] != true) r['observation']! as Map<String, Object?>,
      ]..sort((a, b) => '${b['date']}'.compareTo('${a['date']}'));
    });
  }

  Future<void> _connect() async {
    setState(() => busy = true);
    final denied = S.of(context).healthConnectDenied;
    final granted = await stepsSource.authorize();
    if (!mounted) return;
    setState(() {
      permitted = granted;
      busy = false;
      message = granted ? null : denied;
    });
    if (granted) {
      await _import();
      await _loadSources();
    }
  }

  Future<void> _import() async {
    final profile = ProfileScope.of(context);
    final s = S.of(context);
    setState(() {
      busy = true;
      message = null;
    });
    try {
      final (:found, written: n) = await importSteps(profile);
      if (!mounted) return;
      setState(
        () => message = found == 0
            ? s.healthConnectNoSteps
            : n == 0
            ? s.upToDate
            : s.importedStepDays(n),
      );
      await _loadRecent();
    } on BodyTmiException catch (e) {
      if (mounted) setState(() => message = e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = Fmt.of(context);
    final s = f.s;
    return Scaffold(
      appBar: AppBar(title: Text(s.healthConnectSteps)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        children: [
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(s.healthConnectNote),
                const SizedBox(height: 12),
                if (available == null)
                  const Center(child: CircularProgressIndicator())
                else if (!available!)
                  Muted(s.healthConnectUnavailable)
                else if (!permitted)
                  FilledButton(
                    onPressed: busy ? null : _connect,
                    child: Text(s.connectHealthConnect),
                  )
                else
                  FilledButton.tonal(
                    onPressed: busy ? null : _import,
                    child: Text(s.importLast30),
                  ),
                if (message != null) ...[
                  const SizedBox(height: 8),
                  Muted(message!),
                ],
              ],
            ),
          ),
          if (permitted && sources.isNotEmpty)
            SectionCard(
              title: s.countStepsFrom,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Muted(s.countStepsFromNote),
                  RadioGroup<String>(
                    groupValue: origin,
                    onChanged: (v) {
                      if (!busy && v != null) _choose(v);
                    },
                    child: Column(
                      children: [
                        RadioListTile<String>(
                          contentPadding: EdgeInsets.zero,
                          value: '',
                          title: Text(s.allStepSources),
                          subtitle: mergedWeek == null
                              ? null
                              : Text(
                                  s.stepsLastWeek(
                                    f.number(mergedWeek, digits: 0),
                                  ),
                                ),
                        ),
                        for (final MapEntry(key: id, value: (name, steps))
                            in sources.entries)
                          RadioListTile<String>(
                            contentPadding: EdgeInsets.zero,
                            value: id,
                            title: Text(name),
                            subtitle: Text(
                              s.stepsLastWeek(f.number(steps, digits: 0)),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          SectionCard(
            title: s.stepsTitle,
            child: recent.isEmpty
                ? EmptyNote(s.noStepsRecorded)
                : Column(
                    children: [
                      for (final r in recent.take(14))
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  f.longDate(
                                    DateTime.parse(
                                      '${r['date'] ?? r['observedAt']}',
                                    ),
                                  ),
                                ),
                              ),
                              Text(
                                f.number(at(r, ['value', 'value']), digits: 0),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Muted('${r['source'] ?? ''}'),
                            ],
                          ),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

/// Reads the last week again when the app opens, only when Health Connect
/// is available and already allowed; never asks, and failures stay quiet.
Future<void> refreshStepsQuietly(ProfileClient profile) async {
  try {
    if (!await stepsSource.available() || !await stepsSource.permitted()) {
      return;
    }
    await importSteps(profile, days: 7);
  } catch (_) {
    // A later explicit import reports problems.
  }
}
