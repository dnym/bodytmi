import 'dart:convert';
import 'dart:io';

import 'package:bodytmi/bodytmi.dart';
import 'package:bodytmi_core/bodytmi_core.dart';

import 'package:test/test.dart' show Timeout;

import 'support.dart';

Future<void> _rejects(Future<Object?> Function() action, String code) async {
  try {
    await action();
  } on BodyTmiException catch (e) {
    check(e.code == code, '${e.code}: ${e.message}');
    return;
  }
  throw StateError('accepted; expected $code');
}

void assistantPackTests() {
  test(
    'assistant packs summarise each topic and name what is left out',
    () async {
      final dir = await Directory.systemTemp.createTemp('bodytmi-pack-');
      try {
        final db = '${dir.path}/p.sqlite';
        await buildDemoProfile(db, now: DateTime(2026, 12, 9, 12));
        final before = await File(db).readAsBytes();
        Future<Map<String, Object?>> pack(
          String topic, [
          Map<String, Object?> more = const {},
        ]) async =>
            (await executeCommand('assistant pack', {
                  'schemaVersion': 1,
                  'database': db,
                  'topic': topic,
                  'from': '2026-11-09',
                  'until': '2026-12-10',
                  'now': '2026-12-09T12:00:00+01:00',
                  ...more,
                }))['data']!
                as Map<String, Object?>;

        for (final topic in assistantPackTopics) {
          final data = await pack(topic);
          equal(data['policy'], 'bodytmi-assistant-pack/1');
          equal(data['format'], 'markdown');
          final text = data['content']! as String;
          equal(data['characters'], text.length);
          check(text.startsWith('# BodyTMI records: '), text.substring(0, 40));
          check(text.contains('2026-11-09 to 2026-12-09'), topic);
          check(text.contains('unknown, not zero'), topic);
          check((data['prompt']! as String).contains('unknown, not zero'));
          final sections = [
            for (final s in data['sections']! as List) s as Map,
          ];
          check(sections.length >= 3, topic);
          final left = [for (final n in data['notIncluded']! as List) n as Map];
          for (final s in sections) {
            // Only the read-only tools, and only their allowed commands.
            check(assistantToolNames.contains(s['tool']), '${s['tool']}');
            for (final c in s['commands']! as List)
              check(
                assistantReadCommands.contains((c as Map)['command']),
                '${c['command']}',
              );
            final included = text.contains('\n## ${s['title']}\n');
            check(included == (s['status'] == 'ok'), '$topic ${s['title']}');
            equal(
              left.any((n) => n['title'] == s['title']),
              s['status'] != 'ok',
            );
          }
          equal(text.contains('\n## Not included\n'), left.isNotEmpty);
          for (final n in left)
            check(text.contains('- ${n['title']}: ${n['reason']}'), topic);
        }

        // Without the exercise library the muscle section is named as left
        // out; with it, it is included.
        final without = await pack('training');
        final missing = [
          for (final n in without['notIncluded']! as List) (n as Map)['title'],
        ];
        jsonEqual(missing, ['Sets per muscle group']);
        final withLibrary = await pack('training', {
          'exerciseDataset': 'data/exercises/openexercisedb.json.gz',
        });
        jsonEqual(withLibrary['notIncluded'], <Object?>[]);
        final training = withLibrary['content']! as String;
        check(training.contains('| sessionId | workout |'), 'table');
        check(training.contains('## Sets per muscle group'));

        // Notes meant for a tool-calling service are gone; the rest stay.
        check(!training.contains('op session'), 'tool note');
        check(training.contains('- note: Newest first.'), 'kept note');
        for (final topic in assistantPackTopics) {
          final text = (await pack(topic))['content']! as String;
          check(
            !RegExp(r'series_(list|get|stats)|\bop [a-z_]+\b').hasMatch(text),
            topic,
          );
        }

        // Quantities read as one value; the body pack has the trend mass.
        final body = (await pack('body'))['content']! as String;
        check(RegExp(r'\d+(\.\d+)? kg').hasMatch(body), 'kg values');
        check(
          !RegExp(r'- value: [\d.]+\n\s*- unit: kg').hasMatch(body),
          'split',
        );

        // JSON carries the same sections as data.
        final json = await pack('sleep', {'format': 'json'});
        final content = json['content']! as Map;
        equal(content['topic'], 'sleep');
        equal(json['characters'], jsonEncode(content).length);
        jsonEqual(
          [for (final s in content['sections']! as List) (s as Map)['title']],
          ['Averages', 'Regularity', 'Each night'],
        );

        // Never cut short: over the limit is refused.
        await _rejects(
          () => pack('training', {'maxCharacters': 2000}),
          'conflict',
        );
        for (final bad in <Map<String, Object?>>[
          {'topic': 'everything'},
          {'format': 'html'},
          {'until': '2026-11-09'},
          {'from': '2025-01-01'},
          {'maxCharacters': 100},
          {'now': '2026-12-09'},
          {'extra': 1},
        ])
          await _rejects(
            () => pack('${bad['topic'] ?? 'sleep'}', {...bad}..remove('topic')),
            'validation',
          );
        // Nothing was written.
        jsonEqual(await File(db).readAsBytes(), before);
      } finally {
        await dir.delete(recursive: true);
      }
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
