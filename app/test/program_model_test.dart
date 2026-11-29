import 'dart:convert';
import 'dart:io';

import 'package:bodytmi_app/src/program_model.dart';
import 'package:bodytmi_app/src/workout_model.dart' show NotEditable;
import 'package:bodytmi_core/bodytmi_core.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> stored(Map<String, Object?> definition) =>
    ProgramDefinition.fromJson(definition).toJson();

Map<String, Object?> example(String name) => stored(
  (jsonDecode(File('../examples/$name').readAsStringSync())
          as Map<String, Object?>)['definition']!
      as Map<String, Object?>,
);

Map<String, Object?> day(String id, String template, int revision) => {
  'id': id,
  'type': 'day',
  'templateId': template,
  'revision': revision,
};

void main() {
  test('a labelled group of days round-trips', () {
    final def = stored({
      'id': 'gzclp',
      'name': 'GZCLP',
      'plan': {
        'id': 'rotation',
        'type': 'group',
        'label': 'A1 B1 A2 B2',
        'children': [
          {...day('a1', 'a1', 1), 'label': 'GZCLP A1'},
          day('b1', 'b1', 3),
        ],
      },
    });
    final draft = decodeProgram(def);
    expect(draft.days.map((d) => d.templateId), ['a1', 'b1']);
    expect(stored(encodeProgram(draft)), def);
  });

  test('nested, repeated or group-overridden programs are refused', () {
    expect(
      () => decodeProgram(example('program-overrides.json')),
      throwsA(isA<NotEditable>()),
    );
    expect(
      () => decodeProgram(example('program-cardio.json')),
      throwsA(isA<NotEditable>()),
    );
    expect(
      () => decodeProgram(
        stored({
          'id': 'p',
          'name': 'P',
          'plan': {
            'id': 'g',
            'type': 'group',
            'children': [
              day('a', 'a', 1),
              {
                'id': 'r',
                'type': 'repeat',
                'count': 2,
                'child': day('b', 'b', 1),
              },
            ],
          },
        }),
      ),
      throwsA(isA<NotEditable>()),
    );
  });

  test('day overrides stay with their pinned workout revision', () {
    final override = [
      {'slotId': 'bench', 'metric': 'mass', 'mode': 'scale', 'factor': '0.6'},
    ];
    final def = stored({
      'id': 'p',
      'name': 'P',
      'plan': {
        'id': 'g',
        'type': 'group',
        'children': [
          {...day('deload', 'upper', 1), 'overrides': override},
        ],
      },
    });
    final draft = decodeProgram(def);
    expect(stored(encodeProgram(draft)), def);
    draft.days.single.revision = 2;
    final changed = encodeProgram(draft);
    expect(((changed['plan']! as Map)['children'] as List).single, {
      'id': 'deload',
      'type': 'day',
      'templateId': 'upper',
      'revision': 2,
    });
  });

  test('new days get fresh identifiers', () {
    final draft = ProgramDraft(
      id: 'full',
      name: 'Full body',
      days: [
        DayDraft(id: '', templateId: 'upper-a', revision: 1),
        DayDraft(id: '', templateId: 'upper-a', revision: 1, label: 'Again'),
      ],
    );
    final def = stored(encodeProgram(draft));
    final ids = [
      for (final d in (def['plan']! as Map)['children'] as List)
        (d as Map)['id'],
    ];
    expect(ids, ['upper-a', 'again']);
  });
}
