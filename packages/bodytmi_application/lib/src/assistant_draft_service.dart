import 'package:bodytmi_core/bodytmi_core.dart';

import 'planning_service.dart';
import 'series_registry.dart';
import 'training_repository.dart';

const assistantDraftKind = 'assistant-draft';

/// How many suggestions may wait for an answer at once.
const assistantMaxPendingDrafts = 50;

(String, int) decodeAssistantDraft(Map<String, Object?> s) =>
    (AssistantDraft.fromJson(s).id, 1);

String? _optionalText(Map<String, Object?> j, String key, int max) {
  final v = j[key];
  if (v == null) return null;
  if (v is! String || v.trim().isEmpty || v.length > max)
    invalid('$key is nonempty text of at most $max characters.');
  return v;
}

/// A goal or trial an AI service suggested (D25). It is not a goal or a
/// trial: nothing reads it until the person accepts it, which creates the
/// record through the ordinary goal or trial service; declining keeps only
/// this note of what was suggested.
final class AssistantDraft {
  AssistantDraft._(this.json);

  factory AssistantDraft.fromJson(Object? input) {
    final j = jsonObject(input, 'suggestion');
    checkKeys(j, {
      'schemaVersion',
      'id',
      'version',
      'kind',
      'record',
      'series',
      'reason',
      'createdAt',
      'origin',
      'status',
      'resolvedAt',
    });
    if (j['schemaVersion'] != 1) invalid('Unsupported suggestion version.');
    identifier(j, 'id');
    final status = j['status'];
    if (!const {'pending', 'accepted', 'declined'}.contains(status))
      invalid('A suggestion is pending, accepted or declined.');
    if (j['version'] != (status == 'pending' ? 1 : 2))
      invalid('A suggestion is version 1 until answered, then 2.');
    final record = jsonObject(j['record'], 'record');
    switch (j['kind']) {
      case 'goal':
        Goal.fromJson({...record, 'version': 1, 'status': 'active'});
      case 'trial':
        Trial.fromJson({...record, 'version': 1});
      default:
        invalid('A suggestion is a goal or a trial.');
    }
    final series = j['series'];
    if (series is! List ||
        series.isEmpty ||
        series.length > 16 ||
        series.any((s) => s is! String || s.isEmpty || s.length > 300))
      invalid('series lists the 1–16 series names used.');
    _optionalText(j, 'reason', 2000);
    final created = parseInstant(j['createdAt'], 'createdAt');
    if ((j['resolvedAt'] == null) != (status == 'pending'))
      invalid('resolvedAt is set once a suggestion is answered.');
    if (j['resolvedAt'] != null &&
        parseInstant(j['resolvedAt'], 'resolvedAt').isBefore(created))
      invalid('resolvedAt is not before createdAt.');
    if (j['origin'] != null) {
      final o = jsonObject(j['origin'], 'origin');
      checkKeys(o, {'conversationId', 'endpoint', 'model'});
      if (o['conversationId'] != null) identifier(o, 'conversationId');
      assistantEndpoint(o['endpoint']);
      if (_optionalText(o, 'model', 200) == null)
        invalid('origin names the model.');
    }
    return AssistantDraft._(Map.unmodifiable(j));
  }

  final Map<String, Object?> json;
  String get id => json['id']! as String;
  int get version => json['version']! as int;
  String get kind => json['kind']! as String;
  String get status => json['status']! as String;
  String get createdAt => json['createdAt']! as String;
  Map<String, Object?> get record => json['record']! as Map<String, Object?>;
  Map<String, Object?> toJson() => json;
}

/// Suggestions from an AI service and their answers.
final class AssistantDraftService {
  const AssistantDraftService(this.repository);
  final TrainingRepository repository;

  Future<List<AssistantDraft>> drafts({String? status}) async =>
      [
        for (final r in await repository.dietRecords(kind: assistantDraftKind))
          AssistantDraft.fromJson(r.snapshot),
      ].where((d) => status == null || d.status == status).toList()..sort((
        a,
        b,
      ) {
        final t = parseInstant(
          b.createdAt,
          'createdAt',
        ).compareTo(parseInstant(a.createdAt, 'createdAt'));
        return t != 0 ? t : a.id.compareTo(b.id);
      });

  Future<AssistantDraft> draft(String id) async =>
      (await drafts()).where((d) => d.id == id).firstOrNull ??
      (throw BodyTmiException('not_found', 'No suggestion $id.'));

  /// The stored metric of a plain (not derived) series.
  Future<Map<String, Object?>> _metric(Object? name) async {
    if (name is! String || name.trim().isEmpty)
      invalid('A series is named as the series list gives it.');
    final spec = await SeriesRegistry(repository).spec(name.trim());
    return spec.metric ??
        invalid(
          '$name is a derived series; a suggestion uses a plain series '
          '(without ratio, difference, sum or latest).',
        );
  }

  static String _slug(String text, String fallback) {
    var slug = text
        .toLowerCase()
        .replaceAll(RegExp('[åä]'), 'a')
        .replaceAll('ö', 'o')
        .replaceAll(RegExp('[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    if (slug.length > 40) {
      slug = slug.substring(0, 40).replaceAll(RegExp(r'-+$'), '');
    }
    return slug.isEmpty ? fallback : slug;
  }

  static String _decimal(Map<String, Object?> j, String key) {
    final v = j[key];
    final text = v is num
        ? (v.isFinite && v == v.roundToDouble() ? '${v.round()}' : '$v')
        : v;
    if (text is! String || double.tryParse(text) == null)
      invalid('$key is a number.');
    return text;
  }

  /// Stores a suggestion built from [input], which names series instead of
  /// metrics: {kind: goal, name, series, relation atLeast|atMost|within,
  /// value | minimum+maximum, aggregate?, from?, until?, notes?, reason?} or
  /// {kind: trial, question, action, outcomes [series], baselineFrom,
  /// baselineUntil, trialFrom, trialUntil, reason?}. Nothing but the
  /// suggestion is written.
  Future<AssistantDraft> suggest(
    Object? input, {
    required String now,
    Object? origin,
  }) => repository.transaction(() async {
    final j = jsonObject(input, 'suggestion');
    parseInstant(now, 'now');
    final all = await drafts();
    final pending = all.where((d) => d.status == 'pending').toList();
    if (pending.length >= assistantMaxPendingDrafts)
      throw const BodyTmiException(
        'conflict',
        'Too many suggestions are waiting for an answer; the person has to '
            'accept or decline some first.',
      );
    final kind = j['kind'];
    final Map<String, Object?> record;
    final List<String> series;
    final planning = PlanningService(repository);
    String freshId(String wanted, Set<String> taken) {
      var id = wanted;
      for (var n = 2; taken.contains(id); n++) {
        id = '$wanted-$n';
      }
      return id;
    }

    Set<String> pendingIds(String kind) => {
      for (final d in pending)
        if (d.kind == kind) '${d.record['id']}',
    };
    if (kind == 'goal') {
      checkKeys(j, {
        'kind',
        'name',
        'series',
        'aggregate',
        'relation',
        'value',
        'minimum',
        'maximum',
        'from',
        'until',
        'notes',
        'reason',
      });
      final name =
          _optionalText(j, 'name', 200) ?? invalid('A goal has a name.');
      final relation = j['relation'];
      final target = relation == 'within'
          ? {
              'relation': relation,
              'minimum': _decimal(j, 'minimum'),
              'maximum': _decimal(j, 'maximum'),
            }
          : {'relation': relation, 'value': _decimal(j, 'value')};
      if (relation == 'within'
          ? j['value'] != null
          : j['minimum'] != null || j['maximum'] != null)
        invalid(
          'within takes minimum and maximum; atLeast and atMost take value.',
        );
      series = ['${j['series']}'.trim()];
      record = {
        'id': freshId(_slug(name, 'goal'), {
          for (final g in await planning.goals()) g.id,
          ...pendingIds('goal'),
        }),
        'name': name,
        'metric': await _metric(j['series']),
        'aggregate': ?j['aggregate'],
        'target': target,
        'from': j['from'] ?? now.substring(0, 10),
        'until': ?j['until'],
        'notes': ?j['notes'],
      };
    } else if (kind == 'trial') {
      checkKeys(j, {
        'kind',
        'question',
        'action',
        'outcomes',
        'baselineFrom',
        'baselineUntil',
        'trialFrom',
        'trialUntil',
        'reason',
      });
      final question =
          _optionalText(j, 'question', 1000) ??
          invalid('A trial asks a question.');
      final outcomes = j['outcomes'];
      if (outcomes is! List || outcomes.isEmpty || outcomes.length > 16)
        invalid('outcomes lists 1–16 series names.');
      series = [for (final o in outcomes) '$o'.trim()];
      if (series.toSet().length != series.length)
        invalid('outcomes are distinct.');
      record = {
        'id': freshId(_slug(question, 'trial'), {
          for (final t in await planning.trials()) t.id,
          ...pendingIds('trial'),
        }),
        'question': question,
        'action': {'description': j['action']},
        'baseline': {'from': j['baselineFrom'], 'until': j['baselineUntil']},
        'trial': {'from': j['trialFrom'], 'until': j['trialUntil']},
        'outcomes': [for (final o in outcomes) await _metric(o)],
      };
    } else {
      invalid('A suggestion is a goal or a trial.');
    }
    final stamp = now.replaceAll(RegExp('[^0-9]'), '').substring(0, 14);
    final draft = AssistantDraft.fromJson({
      'schemaVersion': 1,
      'id': freshId('draft-$stamp', {for (final d in all) d.id}),
      'version': 1,
      'kind': kind,
      'record': record,
      'series': series,
      'reason': ?j['reason'],
      'createdAt': now,
      'origin': ?origin,
      'status': 'pending',
    });
    await repository.saveDietRecord(
      DietRecord(assistantDraftKind, draft.id, 1, draft.toJson()),
    );
    return draft;
  });

  Future<AssistantDraft> _resolve(
    String id,
    int expectedVersion,
    String status,
    String at,
  ) async {
    final before = await draft(id);
    if (before.version != expectedVersion)
      throw BodyTmiException('conflict', 'Suggestion $id changed.');
    if (before.status != 'pending')
      throw BodyTmiException(
        'conflict',
        'Suggestion $id is already ${before.status}.',
      );
    final next = AssistantDraft.fromJson({
      ...before.toJson(),
      'version': 2,
      'status': status,
      'resolvedAt': at,
    });
    await repository.saveDietRecord(
      DietRecord(assistantDraftKind, id, 1, next.toJson()),
    );
    return next;
  }

  /// Accepts a pending suggestion: creates its goal or trial (a conflict
  /// when one with that id exists by now) and marks it accepted, together.
  Future<({AssistantDraft draft, Map<String, Object?> record})> accept(
    String id,
    int expectedVersion,
    String at,
  ) => repository.transaction(() async {
    final next = await _resolve(id, expectedVersion, 'accepted', at);
    final planning = PlanningService(repository);
    final record = next.kind == 'goal'
        ? (await planning.saveGoal({...next.record}, 0)).toJson()
        : (await planning.saveTrial({...next.record}, 0)).toJson();
    return (draft: next, record: record);
  });

  Future<AssistantDraft> decline(String id, int expectedVersion, String at) =>
      repository.transaction(
        () => _resolve(id, expectedVersion, 'declined', at),
      );

  /// Deletes a suggestion (answered or not); an accepted one's goal or
  /// trial stays.
  Future<void> delete(String id, int expectedVersion) =>
      repository.transaction(() async {
        final before = await draft(id);
        if (before.version != expectedVersion)
          throw BodyTmiException('conflict', 'Suggestion $id changed.');
        await repository.deleteDietRecord(assistantDraftKind, id);
      });
}
