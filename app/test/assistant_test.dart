import 'dart:convert';
import 'dart:io';

import 'package:bodytmi/bodytmi.dart';
import 'package:bodytmi_app/src/app.dart';
import 'package:bodytmi_app/src/assistant.dart';
import 'package:bodytmi_app/src/assistant_text.dart';
import 'package:bodytmi_app/src/profile.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'gym_start_test.dart' show pumped;
import 'lock_test.dart' show FakeKeyStore, waitFor;

final class _Keys implements AssistantKeyStore {
  String? endpoint, key;
  @override
  Future<String?> read(String e) async => e == endpoint ? key : null;
  @override
  Future<void> write(String e, String k) async {
    endpoint = e;
    key = k;
  }

  @override
  Future<void> delete() async => endpoint = key = null;
}

Map<String, Object?> _reply(Map<String, Object?> message) => {
  'choices': [
    {'message': message},
  ],
};

void main() {
  final clock = DateTime(2026, 12, 9, 12);

  testWidgets('an answer in simple Markdown is laid out', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: AssistantText(
            '## Weight\n\nDown **0.5 kg** per week.\n\n'
            '| Week | Mean |\n|---|---|\n| 1 | 85.0 kg |\n\n'
            '- first point\n1. numbered',
          ),
        ),
      ),
    );
    expect(find.text('Weight'), findsOneWidget);
    expect(find.textContaining('Down 0.5 kg per week.'), findsOneWidget);
    expect(find.byType(Table), findsOneWidget);
    expect(find.text('85.0 kg'), findsOneWidget);
    expect(find.text('first point'), findsOneWidget);
    expect(find.text('1.'), findsOneWidget);
    expect(find.textContaining('**'), findsNothing);
  });

  testWidgets('a summary is made, shown and shared only on request', (
    tester,
  ) async {
    late Directory dir;
    late ProfileClient profile;
    final shared = <(String, String)>[];
    shareText = (text, subject) async => shared.add((text, subject));
    Future<void> settle() async {
      for (var i = 0; i < 12; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 40)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('bodytmi-pack-');
      await buildDemoProfile('${dir.path}/p.sqlite', now: clock);
      profile = await ProfileClient.open(
        '${dir.path}/p.sqlite',
        keyStore: FakeKeyStore(),
      );
    });
    try {
      await tester.binding.setSurfaceSize(const Size(420, 2400));
      await tester.pumpWidget(BodyTmiApp(profile: profile, clock: clock));
      await settle();
      openAssistant(tester.element(find.byType(Scaffold).first), clock: clock);
      // Offered without any service set up.
      await waitFor(tester, find.byKey(const ValueKey('share-pack')));
      await settle();
      await tester.tap(find.byKey(const ValueKey('share-pack')));
      await waitFor(tester, find.byKey(const ValueKey('pack-create')));
      await settle();
      await tester.tap(find.byKey(const ValueKey('pack-topic-sleep')));
      await tester.tap(find.byKey(const ValueKey('pack-days-7')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('pack-create')));
      await waitFor(tester, find.byKey(const ValueKey('pack-share')));
      expect(find.textContaining('takes this text out of BodyTMI'), findsOne);
      final shown = tester
          .widget<SelectableText>(find.byKey(const ValueKey('pack-text')))
          .data!;
      expect(shown, startsWith('Below is a summary of my sleep.'));
      expect(shown, contains('# BodyTMI records: Sleep, 2026-12-03 to'));
      expect(shown, contains('## Averages'));
      expect(shared, isEmpty);
      await tester.tap(find.byKey(const ValueKey('pack-share')));
      await settle();
      expect(shared.single.$1, shown);
      expect(shared.single.$2, startsWith('BodyTMI records: Sleep'));

      // Without the question the text starts at the summary.
      await tester.tap(find.byKey(const ValueKey('pack-question')));
      await tester.pump();
      expect(
        tester
            .widget<SelectableText>(find.byKey(const ValueKey('pack-text')))
            .data,
        startsWith('# BodyTMI records: Sleep'),
      );
      await settle();
    } finally {
      await tester.runAsync(() => profile.close());
      await tester.runAsync(() => dir.delete(recursive: true));
    }
  });

  testWidgets('a model without tools gets a chosen summary', (tester) async {
    late Directory dir;
    late ProfileClient profile;
    final sent = <Map>[];
    final replies = <String>[];
    assistantKeyStore = _Keys();
    assistantTransport = (uri, headers, body, timeout) async {
      sent.add(jsonDecode(body) as Map);
      return (200, jsonEncode(_reply({'content': replies.removeAt(0)})));
    };
    Future<void> settle() async {
      for (var i = 0; i < 12; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 40)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('bodytmi-context-');
      await buildDemoProfile('${dir.path}/p.sqlite', now: clock);
      profile = await ProfileClient.open(
        '${dir.path}/p.sqlite',
        keyStore: FakeKeyStore(),
      );
    });
    try {
      await tester.binding.setSurfaceSize(const Size(420, 2000));
      await tester.pumpWidget(BodyTmiApp(profile: profile, clock: clock));
      await settle();
      openAssistant(tester.element(find.byType(Scaffold).first), clock: clock);
      await waitFor(tester, find.byKey(const ValueKey('assistant-setup')));
      await tester.tap(find.byKey(const ValueKey('assistant-setup')));
      await waitFor(tester, find.byKey(const ValueKey('assistant-endpoint')));
      await settle();
      await tester.enterText(
        find.byKey(const ValueKey('assistant-endpoint')),
        'https://example.org/v1',
      );
      await tester.enterText(
        find.byKey(const ValueKey('assistant-model')),
        'plain-model',
      );
      await tester.tap(find.byKey(const ValueKey('assistant-context-mode')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('assistant-save')));
      await waitFor(tester, find.byKey(const ValueKey('new-conversation')));
      await settle();

      await tester.tap(find.byKey(const ValueKey('new-conversation')));
      await waitFor(tester, find.byKey(const ValueKey('context-choose')));
      await settle();
      expect(
        find.text('With this question: Overview, last 30 days'),
        findsOneWidget,
      );
      // Choose sleep for a week instead.
      await tester.tap(find.byKey(const ValueKey('context-choose')));
      await settle();
      await tester.tap(find.byKey(const ValueKey('context-topic-overview')));
      await tester.tap(find.byKey(const ValueKey('context-topic-sleep')));
      await tester.tap(find.byKey(const ValueKey('context-days-7')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('context-done')));
      await settle();
      expect(
        find.text('With this question: Sleep, last 7 days'),
        findsOneWidget,
      );
      await tester.enterText(
        find.byKey(const ValueKey('assistant-message')),
        'How do I sleep?',
      );
      replies.add('About seven hours.');
      await tester.tap(find.byKey(const ValueKey('assistant-send')));
      await waitFor(tester, find.byKey(const ValueKey('send-confirm')));
      expect(find.textContaining('summaries of your records'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('send-confirm')));
      await waitFor(tester, find.text('About seven hours.'));
      await settle();
      expect(sent.single.containsKey('tools'), isFalse);
      final question =
          '${((sent.single['messages'] as List).last as Map)['content']}';
      expect(
        question,
        startsWith('# BodyTMI records: Sleep, 2026-12-03 to 2026-12-09'),
      );
      expect(question, endsWith('My question: How do I sleep?'));

      // The log shows the summary that went out.
      await tester.tap(find.text('1 summary sent to the service'));
      await settle();
      await tester.tap(find.text('Summary: Sleep, 2026-12-03 to 2026-12-09'));
      await waitFor(tester, find.text('Sent to the service'));
      expect(find.textContaining('# BodyTMI records: Sleep'), findsOneWidget);
      await tester.tap(find.text('Close'));
      await settle();

      // The next question sends no new summary unless one is chosen.
      expect(find.text('No summary with this question'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('assistant-message')),
        'Enough?',
      );
      replies.add('Probably.');
      await tester.tap(find.byKey(const ValueKey('assistant-send')));
      await waitFor(tester, find.text('Probably.'));
      await settle();
      expect(
        ((sent.last['messages'] as List).last as Map)['content'],
        'Enough?',
      );
    } finally {
      assistantTransport = null;
      await tester.runAsync(() => profile.close());
      await tester.runAsync(() => dir.delete(recursive: true));
    }
  });

  testWidgets('a suggestion is offered only when allowed and waits', (
    tester,
  ) async {
    late Directory dir;
    late ProfileClient profile;
    final sent = <Map>[];
    final replies = <Map<String, Object?>>[];
    assistantKeyStore = _Keys();
    assistantTransport = (uri, headers, body, timeout) async {
      sent.add(jsonDecode(body) as Map);
      return (200, jsonEncode(_reply(replies.removeAt(0))));
    };
    Future<void> settle() async {
      for (var i = 0; i < 12; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 40)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Future<int> goals() async {
      final list = await pumped(
        tester,
        profile.call<Map<String, Object?>>('goal list'),
      );
      return (list['goals']! as List).length;
    }

    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('bodytmi-suggest-');
      await buildDemoProfile('${dir.path}/p.sqlite', now: clock);
      profile = await ProfileClient.open(
        '${dir.path}/p.sqlite',
        keyStore: FakeKeyStore(),
      );
    });
    try {
      await tester.binding.setSurfaceSize(const Size(420, 2000));
      await tester.pumpWidget(BodyTmiApp(profile: profile, clock: clock));
      await settle();
      final before = await goals();
      openAssistant(tester.element(find.byType(Scaffold).first), clock: clock);
      await waitFor(tester, find.byKey(const ValueKey('assistant-setup')));
      await tester.tap(find.byKey(const ValueKey('assistant-setup')));
      await waitFor(tester, find.byKey(const ValueKey('assistant-endpoint')));
      await settle();
      await tester.enterText(
        find.byKey(const ValueKey('assistant-endpoint')),
        'https://example.org/v1',
      );
      await tester.enterText(
        find.byKey(const ValueKey('assistant-model')),
        'helper',
      );
      // Off unless turned on.
      expect(
        tester
            .widget<SwitchListTile>(
              find.byKey(const ValueKey('assistant-drafts')),
            )
            .value,
        isFalse,
      );
      await tester.tap(find.byKey(const ValueKey('assistant-drafts')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('assistant-save')));
      await waitFor(tester, find.byKey(const ValueKey('new-conversation')));
      await settle();

      await tester.tap(find.byKey(const ValueKey('new-conversation')));
      await waitFor(tester, find.byKey(const ValueKey('assistant-message')));
      await settle();
      await tester.enterText(
        find.byKey(const ValueKey('assistant-message')),
        'Suggest a step goal',
      );
      replies.add({
        'content': null,
        'tool_calls': [
          {
            'id': 'call-1',
            'type': 'function',
            'function': {
              'name': 'suggest',
              'arguments': jsonEncode({
                'op': 'goal',
                'name': 'Walk more',
                'series': 'measure:steps',
                'relation': 'atLeast',
                'value': 9000,
                'reason': 'You average about 8000 steps.',
              }),
            },
          },
        ],
      });
      replies.add({'content': 'I suggested a goal; accept it if you like.'});
      await tester.tap(find.byKey(const ValueKey('assistant-send')));
      await waitFor(tester, find.byKey(const ValueKey('send-confirm')));
      await tester.tap(find.byKey(const ValueKey('send-confirm')));
      await waitFor(tester, find.textContaining('I suggested a goal'));
      await settle();
      expect(jsonEncode(sent.first['tools']), contains('"suggest"'));
      // Nothing was set.
      expect(await goals(), before);

      await tester.tap(find.byType(BackButton));
      await waitFor(tester, find.text('Suggested goal'));
      await settle();
      expect(find.text('Walk more'), findsOneWidget);
      expect(find.text('measure:steps: at least 9000 (mean)'), findsOneWidget);
      expect(find.text('You average about 8000 steps.'), findsOneWidget);
      expect(
        find.text('Suggested by helper at example.org, not by BodyTMI'),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Accept'));
      await waitFor(tester, find.textContaining('Added.'));
      await settle();
      expect(find.text('Suggested goal'), findsNothing);
      expect(await goals(), before + 1);
    } finally {
      assistantTransport = null;
      await tester.runAsync(() => profile.close());
      await tester.runAsync(() => dir.delete(recursive: true));
    }
  });

  testWidgets('set up the assistant, ask, see what was sent, delete', (
    tester,
  ) async {
    late Directory dir;
    late ProfileClient profile;
    final keys = _Keys();
    final sent = <({Uri uri, Map<String, String> headers, Map body})>[];
    final replies = <(int, Object)>[];
    assistantKeyStore = keys;
    assistantTransport = (uri, headers, body, timeout) async {
      sent.add((uri: uri, headers: headers, body: jsonDecode(body) as Map));
      final (status, reply) = replies.removeAt(0);
      return (status, reply is String ? reply : jsonEncode(reply));
    };
    Future<void> settle() async {
      for (var i = 0; i < 12; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 40)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('bodytmi-assistant-');
      await buildDemoProfile('${dir.path}/p.sqlite', now: clock);
      profile = await ProfileClient.open(
        '${dir.path}/p.sqlite',
        keyStore: FakeKeyStore(),
      );
    });
    try {
      await tester.binding.setSurfaceSize(const Size(420, 2000));
      await tester.pumpWidget(BodyTmiApp(profile: profile, clock: clock));
      await settle();
      openAssistant(tester.element(find.byType(Scaffold).first), clock: clock);
      await waitFor(tester, find.byKey(const ValueKey('assistant-setup')));
      expect(find.byKey(const ValueKey('new-conversation')), findsNothing);

      // Set up: address, model and a key that stays outside the profile.
      await tester.tap(find.byKey(const ValueKey('assistant-setup')));
      await waitFor(tester, find.byKey(const ValueKey('assistant-endpoint')));
      await settle();
      await tester.enterText(
        find.byKey(const ValueKey('assistant-endpoint')),
        'http://192.168.1.20:8080/v1/',
      );
      await tester.pump();
      expect(find.textContaining('not encrypted'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('assistant-model')),
        'test-model',
      );
      await tester.enterText(
        find.byKey(const ValueKey('assistant-key')),
        'sekret',
      );
      await tester.tap(find.byKey(const ValueKey('assistant-save')));
      await waitFor(tester, find.byKey(const ValueKey('new-conversation')));
      await settle();
      expect(keys.endpoint, 'http://192.168.1.20:8080/v1');
      expect(keys.key, 'sekret');

      // A question: nothing goes out before the place is confirmed.
      await tester.tap(find.byKey(const ValueKey('new-conversation')));
      await waitFor(tester, find.byKey(const ValueKey('assistant-message')));
      await settle();
      await tester.enterText(
        find.byKey(const ValueKey('assistant-message')),
        'How is my weight going?',
      );
      replies.add((
        200,
        _reply({
          'content': null,
          'tool_calls': [
            {
              'id': 'call-1',
              'type': 'function',
              'function': {'name': 'inventory', 'arguments': '{}'},
            },
          ],
        }),
      ));
      replies.add((
        200,
        _reply({'content': '## Weight\n\nDown **0.5 kg** per week.'}),
      ));
      await tester.tap(find.byKey(const ValueKey('assistant-send')));
      await waitFor(tester, find.byKey(const ValueKey('send-confirm')));
      expect(find.textContaining('http://192.168.1.20:8080/v1'), findsWidgets);
      expect(sent, isEmpty);
      await tester.tap(find.byKey(const ValueKey('send-confirm')));
      await waitFor(tester, find.text('Weight'));
      await settle();
      expect(sent.length, 2);
      expect(sent.first.uri.path, '/v1/chat/completions');
      expect(sent.first.headers['authorization'], 'Bearer sekret');
      expect(
        '${((sent.first.body['messages'] as List).first as Map)['content']}',
        contains('Today is 2026-12-09'),
      );
      expect(find.text('How is my weight going?'), findsWidgets);
      expect(
        find.text('From test-model at 192.168.1.20, not from BodyTMI'),
        findsOneWidget,
      );
      expect(find.textContaining('Down 0.5 kg per week.'), findsOneWidget);

      // The log of what was sent.
      await tester.tap(find.text('1 lookup sent to the service'));
      await settle();
      await tester.tap(find.textContaining('inventory'));
      await waitFor(tester, find.text('Sent to the service'));
      expect(find.textContaining('bodytmi-inventory/1'), findsOneWidget);
      await tester.tap(find.text('Close'));
      await settle();

      // A follow-up needs no new confirmation; a failure is shown and kept.
      await tester.enterText(
        find.byKey(const ValueKey('assistant-message')),
        'And sleep?',
      );
      replies.add((500, 'model crashed'));
      await tester.tap(find.byKey(const ValueKey('assistant-send')));
      await waitFor(tester, find.textContaining('The service did not answer'));
      expect(find.byKey(const ValueKey('send-confirm')), findsNothing);
      expect(find.textContaining('model crashed'), findsOneWidget);
      expect(sent.length, 3);

      // Stored in the profile, without the key.
      final shown = await tester.runAsync(
        () => profile.call<Map<String, Object?>>('assistant conversations'),
      );
      final list = shown!['conversations']! as List;
      expect(list.length, 1);
      expect((list.single as Map)['turns'], 2);
      final export = await tester.runAsync(() => profile.exportArchive());
      final text = utf8.decode(export!.bytes);
      expect(text, contains('How is my weight going?'));
      expect(text, isNot(contains('sekret')));

      // Delete the conversation.
      await tester.tap(find.byKey(const ValueKey('delete-conversation')));
      await settle();
      await tester.tap(find.widgetWithText(FilledButton, 'Delete for good'));
      await waitFor(tester, find.text('No conversations yet.'));

      // Another address drops the key saved for the old one.
      await tester.tap(find.byKey(const ValueKey('assistant-settings')));
      await waitFor(tester, find.byKey(const ValueKey('assistant-endpoint')));
      await settle();
      expect(find.textContaining('A key is saved'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('assistant-endpoint')),
        'https://example.org/v1',
      );
      await tester.pump();
      expect(find.textContaining('not encrypted'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('assistant-save')));
      await waitFor(tester, find.text('No conversations yet.'));
      expect(keys.key, isNull);
      await settle();
    } finally {
      assistantTransport = null;
      await tester.runAsync(() => profile.close());
      await tester.runAsync(() => dir.delete(recursive: true));
    }
  });
}
