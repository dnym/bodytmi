import 'package:bodytmi_core/bodytmi_core.dart';

import 'workout_model.dart' show NotEditable, freshId;

/// The shape of program the app edits: an ordered list of days, each doing
/// one pinned workout revision. Whether it loops is chosen when a run is
/// started, not here.
///
/// Like workouts, a program is only editable when encoding its decoded
/// form gives back exactly the published definition, so nested groups,
/// repeats and group-level overrides are never dropped.
final class DayDraft {
  DayDraft({
    required this.id,
    required this.templateId,
    required this.revision,
    this.label,
    Map<String, Object?>? extra,
  }) : extra = extra ?? {},
       _pinned = (templateId, revision);

  String id;
  String? label;
  String templateId;
  int revision;

  /// Day fields the editor does not show (derived plan, prescription
  /// overrides). They belong to the pinned workout revision and are kept
  /// only while the day still does that revision.
  final Map<String, Object?> extra;
  final (String, int) _pinned;

  Map<String, Object?> toJson() => {
    if ((templateId, revision) == _pinned) ...extra,
    'id': id,
    'type': 'day',
    if ((label ?? '').trim().isNotEmpty) 'label': label!.trim(),
    'templateId': templateId,
    'revision': revision,
  };
}

final class ProgramDraft {
  ProgramDraft({
    required this.id,
    required this.name,
    required this.days,
    this.planId = 'days',
    this.planLabel,
  });

  String id;
  String name;
  String planId;
  String? planLabel;
  final List<DayDraft> days;
}

/// Reads a published program definition into a draft, or throws
/// [NotEditable] when the app cannot write it back unchanged.
ProgramDraft decodeProgram(Map<String, Object?> definition) {
  final plan = definition['plan'];
  if (plan is! Map || plan['type'] != 'group' || plan['overrides'] != null) {
    throw const NotEditable('plan');
  }
  final days = <DayDraft>[];
  for (final raw in (plan['children'] as List?) ?? const []) {
    final d = (raw as Map).cast<String, Object?>();
    if (d['type'] != 'day') throw const NotEditable('nested');
    days.add(
      DayDraft(
        id: '${d['id']}',
        label: d['label'] as String?,
        templateId: '${d['templateId']}',
        revision: d['revision']! as int,
        extra: {
          for (final e in d.entries)
            if (const {'derivedPlan', 'overrides'}.contains(e.key))
              e.key: e.value,
        },
      ),
    );
  }
  final draft = ProgramDraft(
    id: '${definition['id']}',
    name: '${definition['name'] ?? ''}',
    days: days,
    planId: '${plan['id']}',
    planLabel: plan['label'] as String?,
  );
  if (!_same(encodeProgram(draft), definition)) {
    throw const NotEditable('round trip');
  }
  return draft;
}

/// The program definition [draft] describes, for `program publish`. Days
/// without an identifier get a fresh one.
Map<String, Object?> encodeProgram(ProgramDraft draft) {
  final taken = {draft.planId, for (final d in draft.days) d.id}..remove('');
  for (final d in draft.days) {
    if (d.id.isEmpty) {
      d.id = freshId(d.label ?? d.templateId, taken, fallback: 'day');
      taken.add(d.id);
    }
  }
  return {
    'id': draft.id,
    'name': draft.name.trim(),
    'plan': {
      'id': draft.planId,
      'type': 'group',
      if ((draft.planLabel ?? '').isNotEmpty) 'label': draft.planLabel,
      'children': [for (final d in draft.days) d.toJson()],
    },
  };
}

bool _same(Map<String, Object?> a, Map<String, Object?> b) {
  try {
    return '${ProgramDefinition.fromJson(a).toJson()}' ==
        '${ProgramDefinition.fromJson(b).toJson()}';
  } on Object {
    return false;
  }
}
