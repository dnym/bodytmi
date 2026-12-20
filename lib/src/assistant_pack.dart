import 'dart:convert';

import 'package:bodytmi_core/bodytmi_core.dart';

import 'assistant_tools.dart';

const assistantPackPolicy = 'bodytmi-assistant-pack/1';

/// Default and bounds of a whole pack's size in characters.
const assistantPackDefaultCharacters = 40000;
const assistantPackMaximumCharacters = 400000;

/// The longest range a pack covers.
const assistantPackMaximumDays = 366;

typedef _Section = ({
  String title,
  String tool,
  Map<String, Object?> arguments,
});

/// The topics a pack can cover, in the order they are offered.
const assistantPackTopics = [
  'overview',
  'body',
  'food',
  'sleep',
  'training',
  'plans',
];

const _topicTitles = {
  'overview': 'Overview',
  'body': 'Body',
  'food': 'Food and drink',
  'sleep': 'Sleep',
  'training': 'Training',
  'plans': 'Plans and goals',
};

const _prompts = {
  'overview':
      'Below is a summary of my own health and training records. What '
      'stands out, what changed against the period before, and what would '
      'be worth looking at more closely?',
  'body':
      'Below are my body measurements. How are my weight and body '
      'composition developing, and is the rate of change reasonable?',
  'food':
      'Below is a summary of what I ate. How does it compare with the '
      'reference values and my plan targets, and what are the most useful '
      'changes?',
  'sleep':
      'Below is a summary of my sleep. How regular and sufficient is it, '
      'and what would be most worth changing?',
  'training':
      'Below is a summary of my strength training. Am I progressing, is '
      'the work spread sensibly over muscle groups, and what would you '
      'adjust?',
  'plans':
      'Below are my current plans, goals, routines and trials. Are they '
      'consistent with each other, and how am I doing against them?',
};

const _promptRules =
    'Use only the numbers given below and say which dates they cover. A '
    'value that is missing is unknown, not zero; say so instead of '
    'guessing. You cannot look anything else up.';

List<_Section> _sections(
  String topic,
  String from,
  String until,
  String today,
) {
  final range = <String, Object?>{'from': from, 'until': until};
  _Section s(String title, String tool, Map<String, Object?> arguments) =>
      (title: title, tool: tool, arguments: arguments);
  return switch (topic) {
    'overview' => [
      s('What the profile holds', 'inventory', const {}),
      s('The period against the one before', 'digest', {
        'op': 'period',
        ...range,
      }),
      s('Largest changes', 'digest', {'op': 'changes', ...range}),
      s('Goals', 'plans', const {'op': 'goals'}),
    ],
    'body' => [
      s('Current body report', 'body', const {'op': 'report'}),
      s('Body mass in the period', 'series_stats', {
        'op': 'summary',
        'name': 'measure:body-mass;context=health',
        ...range,
      }),
      s('Body mass trend', 'series_stats', {
        'op': 'trend',
        'name': 'measure:body-mass;context=health',
        ...range,
      }),
      s('Fat mass and fat-free mass', 'body', {'op': 'composition', ...range}),
      s('Estimated maintenance energy', 'body', const {'op': 'energy'}),
    ],
    'food' => [
      s('Average intake against NNR 2023', 'food', {
        'op': 'reference',
        ...range,
      }),
      s('Foods giving most energy', 'food', {
        'op': 'contributors',
        'nutrient': 'energy',
        ...range,
      }),
      s('Foods giving most protein', 'food', {
        'op': 'contributors',
        'nutrient': 'protein',
        ...range,
      }),
      s('Meal timing', 'food', {'op': 'timing', ...range}),
      s('Diet plan and coming targets', 'plans', {'op': 'diet', 'date': today}),
    ],
    'sleep' => [
      s('Averages', 'sleep', {'op': 'stats', ...range}),
      s('Regularity', 'sleep', {'op': 'regularity', ...range}),
      s('Each night', 'sleep', {'op': 'nights', ...range}),
    ],
    'training' => [
      s('Programs', 'training', const {'op': 'programs'}),
      s('Workouts in the period', 'training', {'op': 'sessions', ...range}),
      s('Progression per exercise', 'training', const {'op': 'progression'}),
      s('Best sets', 'training', const {'op': 'records'}),
      s('Sets per muscle group', 'training', {'op': 'muscle_sets', ...range}),
    ],
    _ => [
      s('Goals', 'plans', const {'op': 'goals'}),
      s('Diet plan and coming targets', 'plans', {'op': 'diet', 'date': today}),
      s('Routines', 'plans', const {'op': 'routines'}),
      s('Routines due today', 'plans', {'op': 'today', 'date': today}),
      s('Trials', 'plans', const {'op': 'trials'}),
    ],
  };
}

final _toolTalk = RegExp(
  r'\bop [a-z_]+\b|\bseries_(list|get|stats)\b|\bthe [a-z_]+ tool\b|\btools?\b',
);

/// [text] without the sentences that tell a tool-calling service what to
/// call next: the reader of a pack cannot look anything up.
String _forReader(String text) => text
    .split(RegExp(r'(?<=[.!?])\s+'))
    .where((sentence) => !_toolTalk.hasMatch(sentence))
    .join(' ');

/// [value] with its notes rewritten by [_forReader]; emptied notes go.
Object? _withoutToolTalk(Object? value) {
  if (value is List) return [for (final v in value) _withoutToolTalk(v)];
  if (value is! Map) return value;
  final out = <String, Object?>{};
  for (final e in value.entries) {
    final v = e.value;
    if (e.key == 'note' && v is String) {
      final kept = _forReader(v);
      if (kept.isNotEmpty) out['note'] = kept;
    } else {
      out['${e.key}'] = _withoutToolTalk(v);
    }
  }
  return out;
}

bool _plain(Object? v) => v == null || v is String || v is num || v is bool;

/// A `{value, unit}` pair reads as one value.
bool _quantity(Object? v) =>
    v is Map &&
    v.length == 2 &&
    v.containsKey('value') &&
    v.containsKey('unit') &&
    _plain(v['value']) &&
    v['unit'] is String;

bool _scalar(Object? v) => _plain(v) || _quantity(v);

String _text(Object? v) => switch (v) {
  null => 'unknown',
  Map() => v['value'] == null ? 'unknown' : '${v['value']} ${v['unit']}',
  true => 'yes',
  false => 'no',
  _ => '$v'.replaceAll('\n', ' '),
};

/// [map] with nested maps as dotted keys; null when it holds a list.
Map<String, Object?>? _flat(Map<Object?, Object?> map, [String prefix = '']) {
  final out = <String, Object?>{};
  for (final e in map.entries) {
    final v = e.value;
    if (_scalar(v)) {
      out['$prefix${e.key}'] = v;
    } else if (v is Map) {
      final inner = _flat(v, '$prefix${e.key}.');
      if (inner == null) return null;
      out.addAll(inner);
    } else {
      return null;
    }
  }
  return out;
}

/// Markdown for one JSON value: scalars as `key: value` list items, lists
/// of plain records as tables, anything else as nested lists.
void _render(StringBuffer out, Object? value, String indent) {
  if (value is Map) {
    if (value.isEmpty) out.writeln('$indent- (nothing)');
    for (final e in value.entries) {
      final v = e.value;
      if (_scalar(v)) {
        out.writeln('$indent- ${e.key}: ${_text(v)}');
      } else if ((v is List && v.isEmpty) || (v is Map && v.isEmpty)) {
        out.writeln('$indent- ${e.key}: none');
      } else {
        out.writeln('$indent- ${e.key}:');
        _render(out, v, '$indent  ');
      }
    }
    return;
  }
  if (value is! List) {
    out.writeln('$indent- ${_text(value)}');
    return;
  }
  if (value.every(_scalar)) {
    out.writeln('$indent- ${value.map(_text).join(', ')}');
    return;
  }
  final rows = [for (final v in value) v is Map ? _flat(v) : null];
  if (rows.length > 1 && rows.every((r) => r != null && r.isNotEmpty)) {
    final columns = <String>[];
    for (final r in rows) {
      for (final k in r!.keys) {
        if (!columns.contains(k)) columns.add(k);
      }
    }
    String cell(Object? v) => _text(v).replaceAll('|', '/');
    out.writeln('$indent| ${columns.join(' | ')} |');
    out.writeln('$indent|${columns.map((_) => '---').join('|')}|');
    for (final r in rows) {
      out.writeln(
        '$indent| ${columns.map((c) => r!.containsKey(c) ? cell(r[c]) : '').join(' | ')} |',
      );
    }
    return;
  }
  for (final (i, v) in value.indexed) {
    if (_scalar(v)) {
      out.writeln('$indent- ${_text(v)}');
    } else {
      out.writeln('$indent- ${i + 1}:');
      _render(out, v, '$indent  ');
    }
  }
}

/// A one-shot summary of one [topic] over [from] (inclusive) to [until]
/// (exclusive), for handing to an AI service that cannot look anything up:
/// the results of fixed read-only assistant tool calls as Markdown or JSON,
/// with a suggested prompt. A section whose lookup fails or is too large is
/// left out and named under `notIncluded`, never cut short.
Future<Map<String, Object?>> assistantPack({
  required String database,
  required String topic,
  required String from,
  required String until,
  required String now,
  String format = 'markdown',
  int maxCharacters = assistantPackDefaultCharacters,
  String? exerciseDataset,
}) async {
  if (!assistantPackTopics.contains(topic))
    invalid('topic is one of ${assistantPackTopics.join(', ')}.');
  if (format != 'markdown' && format != 'json')
    invalid('format is markdown or json.');
  if (maxCharacters < assistantMinimumCharacters ||
      maxCharacters > assistantPackMaximumCharacters)
    invalid(
      'maxCharacters is an integer '
      '$assistantMinimumCharacters–$assistantPackMaximumCharacters.',
    );
  checkDate(from, 'from');
  checkDate(until, 'until');
  final days = DateTime.parse(
    '${until}T00:00:00Z',
  ).difference(DateTime.parse('${from}T00:00:00Z')).inDays;
  if (days < 1) invalid('until is after from.');
  if (days > assistantPackMaximumDays)
    invalid('A pack covers at most $assistantPackMaximumDays days.');
  parseInstant(now, 'now');
  final today = now.substring(0, 10);
  final last = addDays(until, -1);

  final included = <({_Section section, Object? result})>[];
  final log = <Map<String, Object?>>[];
  final notIncluded = <Map<String, Object?>>[];
  for (final section in _sections(topic, from, until, today)) {
    final call = await callAssistantTool(
      database: database,
      tool: section.tool,
      arguments: section.arguments,
      now: now,
      maxCharacters: maxCharacters < assistantDefaultCharacters
          ? maxCharacters
          : assistantDefaultCharacters,
      exerciseDataset: exerciseDataset,
    );
    log.add({
      'title': section.title,
      'tool': section.tool,
      'arguments': section.arguments,
      'status': call['status'],
      'characters': call['characters'],
      'commands': call['commands'],
    });
    if (call['status'] == 'ok') {
      included.add((
        section: section,
        result: _withoutToolTalk(call['result']),
      ));
    } else {
      final error = (call['result']! as Map)['error']! as Map;
      notIncluded.add({
        'title': section.title,
        'code': error['code'],
        'reason': _forReader('${error['message']}'),
      });
    }
  }

  final title =
      'BodyTMI records: ${_topicTitles[topic]}, '
      '${days == 1 ? from : '$from to $last'}';
  const notes = [
    'These are one person\'s own records, exported from the app BodyTMI.',
    'A value given as unknown, or a day without a record, is unknown, not '
        'zero.',
    'Reference values and categories are from the sources named beside '
        'them.',
  ];
  final Object content;
  final int characters;
  if (format == 'json') {
    content = <String, Object?>{
      'title': title,
      'topic': topic,
      'from': from,
      'until': until,
      'generatedAt': now,
      'notes': notes,
      'sections': [
        for (final s in included) {'title': s.section.title, 'data': s.result},
      ],
      'notIncluded': notIncluded,
    };
    characters = jsonEncode(content).length;
  } else {
    final out = StringBuffer()
      ..writeln('# $title')
      ..writeln()
      ..writeln(
        'Period: $from up to and including $last ($days '
        '${days == 1 ? 'day' : 'days'}). Written $today.',
      );
    for (final n in notes) {
      out.writeln('- $n');
    }
    for (final s in included) {
      out
        ..writeln()
        ..writeln('## ${s.section.title}')
        ..writeln();
      _render(out, s.result, '');
    }
    if (notIncluded.isNotEmpty) {
      out
        ..writeln()
        ..writeln('## Not included')
        ..writeln();
      for (final n in notIncluded) {
        out.writeln('- ${n['title']}: ${n['reason']}');
      }
    }
    final text = out.toString();
    content = text;
    characters = text.length;
  }
  if (characters > maxCharacters)
    throw BodyTmiException(
      'conflict',
      'The pack is $characters characters, over the limit of '
          '$maxCharacters. Choose a shorter period or raise maxCharacters.',
    );
  return {
    'policy': assistantPackPolicy,
    'topic': topic,
    'from': from,
    'until': until,
    'format': format,
    'title': title,
    'prompt': '${_prompts[topic]} $_promptRules',
    'content': content,
    'characters': characters,
    'sections': log,
    'notIncluded': notIncluded,
  };
}
