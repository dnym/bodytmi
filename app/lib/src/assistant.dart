import 'dart:convert';

import 'package:bodytmi/bodytmi.dart'
    show assistantPackTopics, withAssistantKey;
import 'package:bodytmi_core/bodytmi_core.dart';
import 'package:flutter/services.dart'
    show Clipboard, ClipboardData, PlatformException;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import 'assistant_text.dart';
import 'exercise_dataset.dart';
import 'format.dart';
import 'l10n/strings.dart';
import 'profile.dart';
import 'widgets.dart';

/// The assistant (More → Assistant): questions to an AI service the user
/// chose, answered from the records through read-only lookups. BodyTMI has
/// no model of its own; everything here goes through the `assistant`
/// commands.
Future<void> openAssistant(BuildContext context, {DateTime? clock}) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => AssistantScreen(clock: clock)),
    );

/// Where the API key is kept: outside the profile, so it is in no backup
/// or export. A key belongs to the address it was saved for and is never
/// sent anywhere else.
abstract interface class AssistantKeyStore {
  /// The key saved for [endpoint]; null when there is none for it.
  Future<String?> read(String endpoint);
  Future<void> write(String endpoint, String key);
  Future<void> delete();
}

final class KeystoreAssistantKeyStore implements AssistantKeyStore {
  const KeystoreAssistantKeyStore();

  // Never reset on error: see KeystoreDeviceKeyStore.
  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(
      resetOnError: false,
      storageNamespace: 'bodytmi-assistant-key',
    ),
  );
  static const _name = 'assistant-key';

  @override
  Future<String?> read(String endpoint) async {
    try {
      final text = await _storage.read(key: _name);
      if (text == null) return null;
      final saved = jsonDecode(text);
      return saved is Map && saved['endpoint'] == endpoint
          ? saved['key'] as String?
          : null;
    } on PlatformException {
      return null;
    } on FormatException {
      return null;
    }
  }

  @override
  Future<void> write(String endpoint, String key) => _storage.write(
    key: _name,
    value: jsonEncode({'endpoint': endpoint, 'key': key}),
  );

  @override
  Future<void> delete() => _storage.delete(key: _name);
}

/// Replaced in tests.
AssistantKeyStore assistantKeyStore = const KeystoreAssistantKeyStore();

String _host(Object? endpoint) => Uri.tryParse('$endpoint')?.host ?? '';

String _message(Object error) =>
    error is BodyTmiException ? error.message : '$error';

typedef _Overview = ({
  Map<String, Object?>? settings,
  List<Map<String, Object?>> conversations,
  List<Map<String, Object?>> suggestions,
});

final class AssistantScreen extends StatelessWidget {
  const AssistantScreen({super.key, this.clock});
  final DateTime? clock;

  static Future<_Overview> _load(ProfileClient p) async {
    final settings = await p.call<Map<String, Object?>>('assistant settings');
    final list = await p.call<Map<String, Object?>>('assistant conversations');
    final drafts = await p.call<Map<String, Object?>>('assistant drafts', {
      'status': 'pending',
    });
    return (
      suggestions: [
        for (final d in drafts['suggestions']! as List)
          d! as Map<String, Object?>,
      ],
      settings: settings['settings'] as Map<String, Object?>?,
      conversations: [
        for (final c in list['conversations']! as List)
          c! as Map<String, Object?>,
      ],
    );
  }

  Future<void> _open(BuildContext context, [String? id]) =>
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ConversationScreen(conversationId: id, clock: clock),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final f = Fmt.of(context);
    return ProfileLoader<_Overview>(
      load: _load,
      builder: (context, data) {
        final configured = data.settings != null;
        return Scaffold(
          appBar: AppBar(
            title: Text(s.assistantTitle),
            actions: [
              IconButton(
                key: const ValueKey('assistant-settings'),
                tooltip: s.assistantSettingsTitle,
                icon: const Icon(Icons.settings_outlined),
                onPressed: () => openAssistantSettings(context),
              ),
              if (data.conversations.isNotEmpty)
                PopupMenuButton<void>(
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      key: const ValueKey('delete-all-conversations'),
                      onTap: () async {
                        final profile = ProfileScope.of(context);
                        if (!await confirmDeleteForGood(
                          context,
                          title: s.deleteAllConversations,
                          body: s.deleteConversationBody,
                        )) {
                          return;
                        }
                        await profile.write<Object?>('assistant delete-all', {
                          'confirm': true,
                        });
                      },
                      child: Text(s.deleteAllConversations),
                    ),
                  ],
                ),
            ],
          ),
          floatingActionButton: configured
              ? FloatingActionButton.extended(
                  key: const ValueKey('new-conversation'),
                  onPressed: () => _open(context),
                  icon: const Icon(Icons.add_comment_outlined),
                  label: Text(s.newConversation),
                )
              : null,
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
            children: [
              Card(
                margin: const EdgeInsets.only(bottom: 12),
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  key: const ValueKey('share-pack'),
                  leading: const Icon(Icons.ios_share),
                  title: Text(s.sharePackTitle),
                  subtitle: Text(s.sharePackHint),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => SharePackScreen(clock: clock),
                    ),
                  ),
                ),
              ),
              if (!configured) ...[
                Text(s.assistantIntro),
                const SizedBox(height: 16),
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton(
                    key: const ValueKey('assistant-setup'),
                    onPressed: () => openAssistantSettings(context),
                    child: Text(s.assistantSetUp),
                  ),
                ),
              ] else if (data.conversations.isEmpty)
                EmptyNote(s.assistantNoConversations),
              if (data.suggestions.isNotEmpty) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
                  child: SectionLabel(s.suggestionsTitle),
                ),
                for (final d in data.suggestions) _Suggestion(d, clock: clock),
                const SizedBox(height: 8),
              ],
              for (final c in data.conversations)
                Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  clipBehavior: Clip.antiAlias,
                  child: ListTile(
                    title: Text(
                      '${c['title']}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      '${f.shortDate('${c['updatedAt']}'.substring(0, 10))}'
                      ' · ${c['model']}',
                    ),
                    trailing: c['lastStatus'] == 'failed'
                        ? Icon(
                            Icons.error_outline,
                            color: Theme.of(context).colorScheme.error,
                          )
                        : const Icon(Icons.chevron_right),
                    onTap: () => _open(context, '${c['id']}'),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

Future<void> openAssistantSettings(BuildContext context) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const AssistantSettingsScreen()),
    );

final class AssistantSettingsScreen extends StatefulWidget {
  const AssistantSettingsScreen({super.key});

  @override
  State<AssistantSettingsScreen> createState() => _SettingsState();
}

final class _SettingsState extends State<AssistantSettingsScreen> {
  final _endpoint = TextEditingController();
  final _model = TextEditingController();
  final _key = TextEditingController();
  int? _revision;
  bool _context = false;
  bool _drafts = false;
  Map<String, Object?> _other = const {};
  String? _savedFor;
  bool _keySaved = false;
  String? _error;
  bool _saving = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_revision == null) _load();
  }

  Future<void> _load() async {
    _revision = 0;
    final data = await ProfileScope.of(context)
        .call<Map<String, Object?>>('assistant settings');
    final settings = data['settings'] as Map<String, Object?>?;
    final endpoint = settings?['endpoint'] as String?;
    final saved =
        endpoint != null && await assistantKeyStore.read(endpoint) != null;
    if (!mounted) return;
    setState(() {
      _revision = data['revision']! as int;
      _endpoint.text = endpoint ?? '';
      _model.text = '${settings?['model'] ?? ''}';
      _context = settings?['mode'] == 'context';
      _drafts = settings?['drafts'] == true;
      // Limits set through the CLI are kept.
      _other = {
        for (final e in (settings ?? const <String, Object?>{}).entries)
          if (const {
            'maxRounds',
            'maxCharacters',
            'timeoutSeconds',
          }.contains(e.key))
            e.key: e.value,
      };
      _savedFor = endpoint;
      _keySaved = saved;
    });
  }

  @override
  void dispose() {
    _endpoint.dispose();
    _model.dispose();
    _key.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final profile = ProfileScope.of(context);
    final navigator = Navigator.of(context);
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final result = await profile.write<Map<String, Object?>>(
        'assistant configure',
        {
          'settings': <String, Object?>{
            ..._other,
            'endpoint': _endpoint.text.trim(),
            'model': _model.text.trim(),
            if (_context) 'mode': 'context',
            if (_drafts && !_context) 'drafts': true,
          },
          'expectedRevision': _revision,
        },
      );
      final endpoint = '${(result['settings']! as Map)['endpoint']}';
      final key = _key.text.trim();
      if (key.isNotEmpty) {
        await assistantKeyStore.write(endpoint, key);
      } else if (_keySaved && endpoint != _savedFor) {
        // A key is only ever sent to the address it was saved for.
        await assistantKeyStore.delete();
      }
      navigator.pop();
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = _message(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final plain = _endpoint.text.trim().toLowerCase().startsWith('http://');
    final sameAddress = _endpoint.text.trim() == _savedFor;
    return Scaffold(
      appBar: AppBar(title: Text(s.assistantSettingsTitle)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(s.assistantIntro),
          const SizedBox(height: 16),
          TextField(
            key: const ValueKey('assistant-endpoint'),
            controller: _endpoint,
            keyboardType: TextInputType.url,
            autocorrect: false,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              border: const OutlineInputBorder(),
              labelText: s.assistantEndpoint,
              helperText: s.assistantEndpointHelp,
              helperMaxLines: 3,
            ),
          ),
          if (plain) ...[
            const SizedBox(height: 8),
            Muted(s.assistantHttpWarning),
          ],
          const SizedBox(height: 16),
          TextField(
            key: const ValueKey('assistant-model'),
            controller: _model,
            autocorrect: false,
            decoration: InputDecoration(
              border: const OutlineInputBorder(),
              labelText: s.assistantModel,
              helperText: s.assistantModelHelp,
              helperMaxLines: 2,
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            key: const ValueKey('assistant-key'),
            controller: _key,
            obscureText: true,
            autocorrect: false,
            enableSuggestions: false,
            decoration: InputDecoration(
              border: const OutlineInputBorder(),
              labelText: s.assistantKey,
              helperText: _keySaved && sameAddress
                  ? s.assistantKeySaved
                  : s.assistantKeyHelp,
              helperMaxLines: 3,
            ),
          ),
          if (_keySaved)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                key: const ValueKey('assistant-remove-key'),
                onPressed: () async {
                  await assistantKeyStore.delete();
                  if (mounted) setState(() => _keySaved = false);
                },
                child: Text(s.assistantRemoveKey),
              ),
            ),
          SwitchListTile(
            key: const ValueKey('assistant-context-mode'),
            contentPadding: EdgeInsets.zero,
            title: Text(s.assistantContextMode),
            subtitle: Text(s.assistantContextModeHint),
            value: _context,
            onChanged: (v) => setState(() => _context = v),
          ),
          SwitchListTile(
            key: const ValueKey('assistant-drafts'),
            contentPadding: EdgeInsets.zero,
            title: Text(s.assistantDrafts),
            subtitle: Text(s.assistantDraftsHint),
            value: _drafts && !_context,
            onChanged: _context ? null : (v) => setState(() => _drafts = v),
          ),
          const SizedBox(height: 8),
          SectionCard(
            title: s.assistantWhatIsSent,
            child: Text(s.assistantWhatIsSentBody),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
          const SizedBox(height: 16),
          FilledButton(
            key: const ValueKey('assistant-save'),
            onPressed: _saving || _revision == null ? null : _save,
            child: Text(s.save),
          ),
        ],
      ),
    );
  }
}

/// One conversation: the questions, what was looked up and sent for each,
/// and the service's answers.
final class ConversationScreen extends StatefulWidget {
  const ConversationScreen({super.key, this.conversationId, this.clock});

  /// Null starts a new conversation.
  final String? conversationId;
  final DateTime? clock;

  @override
  State<ConversationScreen> createState() => _ConversationState();
}

final class _ConversationState extends State<ConversationScreen> {
  late final String _id =
      widget.conversationId ?? 'chat-${DateTime.now().microsecondsSinceEpoch}';
  final _input = TextEditingController();
  final _scroll = ScrollController();
  Map<String, Object?>? _conversation;
  bool _loaded = false;
  String? _pending, _waitingFor, _error;

  /// Context mode: the summaries sent with the next question.
  bool _contextMode = false;
  late Set<String> _topics = {
    if (widget.conversationId == null) assistantPackTopics.first,
  };
  int _days = 30;

  Future<void> _loadMode() async {
    final data = await ProfileScope.of(context)
        .call<Map<String, Object?>>('assistant settings');
    final mode = (data['settings'] as Map?)?['mode'];
    if (mounted) setState(() => _contextMode = mode == 'context');
  }

  Future<void> _chooseContext() async {
    final s = S.of(context);
    await showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, redraw) => AlertDialog(
          title: Text(s.contextChooseTitle),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                children: [
                  for (final t in assistantPackTopics)
                    FilterChip(
                      key: ValueKey('context-topic-$t'),
                      label: Text(s.packTopic(t)),
                      selected: _topics.contains(t),
                      onSelected: (on) =>
                          redraw(() => on ? _topics.add(t) : _topics.remove(t)),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                children: [
                  for (final d in const [7, 30, 90])
                    ChoiceChip(
                      key: ValueKey('context-days-$d'),
                      label: Text(s.packLastDays(d)),
                      selected: _days == d,
                      onSelected: (_) => redraw(() => _days = d),
                    ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              key: const ValueKey('context-done'),
              onPressed: () => Navigator.pop(context),
              child: Text(s.close),
            ),
          ],
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_loaded) {
      _loaded = true;
      _loadMode();
      if (widget.conversationId != null) _reload();
    }
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    final c = await ProfileScope.of(context)
        .call<Map<String, Object?>>('assistant show', {'conversationId': _id});
    if (!mounted) return;
    setState(() => _conversation = c);
    _toEnd();
  }

  void _toEnd() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
  });

  List<Map<String, Object?>> get _turns => [
    for (final t in (_conversation?['turns'] as List?) ?? const [])
      t! as Map<String, Object?>,
  ];

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _pending != null) return;
    final s = S.of(context);
    final profile = ProfileScope.of(context);
    setState(() => _error = null);
    try {
      final data = await profile.call<Map<String, Object?>>(
        'assistant settings',
      );
      final settings = data['settings'] as Map<String, Object?>?;
      if (settings == null) {
        if (mounted) await openAssistantSettings(context);
        return;
      }
      final endpoint = '${settings['endpoint']}';
      final contextMode = settings['mode'] == 'context';
      if (mounted && contextMode != _contextMode) {
        setState(() => _contextMode = contextMode);
      }
      // Sending somewhere this conversation has not been sent before needs
      // a yes, with the place named.
      final known = _turns.lastOrNull?['endpoint'] == endpoint;
      if (!known) {
        if (!mounted) return;
        final yes = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(s.assistantSendTitle),
            content: Text(
              contextMode
                  ? s.assistantSendBodyContext(endpoint)
                  : s.assistantSendBody(endpoint),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(s.cancel),
              ),
              FilledButton(
                key: const ValueKey('send-confirm'),
                onPressed: () => Navigator.pop(context, true),
                child: Text(s.send),
              ),
            ],
          ),
        );
        if (yes != true || !mounted) return;
      }
      setState(() {
        _pending = text;
        _waitingFor = '${settings['model']}';
        _input.clear();
      });
      _toEnd();
      final key = await assistantKeyStore.read(endpoint);
      final clock = widget.clock ?? DateTime.now();
      final today = DateTime(clock.year, clock.month, clock.day);
      String? dataset;
      try {
        dataset = await exerciseDataset();
      } catch (_) {
        // Without the library file one lookup is unavailable; the rest work.
      }
      await withAssistantKey(
        key,
        () => profile.write<Map<String, Object?>>('assistant ask', {
          'conversationId': _id,
          'expectedVersion': _conversation?['version'] ?? 0,
          'message': text,
          'now': isoInstant(widget.clock ?? DateTime.now()),
          if (!known) 'confirmSend': true,
          'exerciseDataset': ?dataset,
          if (contextMode)
            'context': <String, Object?>{
              'topics': [
                for (final t in assistantPackTopics)
                  if (_topics.contains(t)) t,
              ],
              'from': isoDate(today.subtract(Duration(days: _days - 1))),
              'until': isoDate(today.add(const Duration(days: 1))),
            },
        }),
      );
      if (!mounted) return;
      setState(() {
        _pending = null;
        // Sent once; it stays in the conversation for later questions.
        _topics = {};
      });
      await _reload();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        if (_pending != null) _input.text = _pending!;
        _pending = null;
        _error = _message(e);
      });
    }
  }

  Future<void> _delete() async {
    final s = S.of(context);
    final profile = ProfileScope.of(context);
    final navigator = Navigator.of(context);
    if (!await confirmDeleteForGood(
      context,
      title: s.deleteConversation,
      body: s.deleteConversationBody,
    )) {
      return;
    }
    await profile.write<Object?>('assistant delete', {
      'conversationId': _id,
      'expectedVersion': _conversation!['version'],
      'confirm': true,
    });
    navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          '${_conversation?['title'] ?? s.newConversation}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (_conversation != null && _pending == null)
            IconButton(
              key: const ValueKey('delete-conversation'),
              tooltip: s.deleteConversation,
              icon: const Icon(Icons.delete_outline),
              onPressed: _delete,
            ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              controller: _scroll,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              children: [
                for (final turn in _turns) _Turn(turn),
                if (_pending != null) ...[
                  _Question(_pending!),
                  const SizedBox(height: 12),
                  const LinearProgressIndicator(),
                  const SizedBox(height: 8),
                  Muted(s.assistantWaiting(_waitingFor ?? '')),
                ],
              ],
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(_error!, style: TextStyle(color: scheme.error)),
            ),
          if (_contextMode)
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: TextButton.icon(
                  key: const ValueKey('context-choose'),
                  icon: const Icon(Icons.attach_file, size: 18),
                  onPressed: _pending == null ? _chooseContext : null,
                  label: Text(
                    _topics.isEmpty
                        ? s.contextNone
                        : s.contextLine(
                            [
                              for (final t in assistantPackTopics)
                                if (_topics.contains(t)) s.packTopic(t),
                            ].join(', '),
                            _days,
                          ),
                  ),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 8, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: TextField(
                    key: const ValueKey('assistant-message'),
                    controller: _input,
                    minLines: 1,
                    maxLines: 5,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(
                      border: const OutlineInputBorder(),
                      hintText: s.assistantAsk,
                    ),
                  ),
                ),
                IconButton(
                  key: const ValueKey('assistant-send'),
                  tooltip: s.send,
                  icon: const Icon(Icons.send),
                  onPressed: _pending == null ? _send : null,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

final class _Question extends StatelessWidget {
  const _Question(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Align(
      alignment: Alignment.centerRight,
      child: Container(
        margin: const EdgeInsets.only(left: 48),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: scheme.primaryContainer,
          borderRadius: BorderRadius.circular(14),
        ),
        child: SelectableText(
          text,
          style: TextStyle(color: scheme.onPrimaryContainer),
        ),
      ),
    );
  }
}

final class _Turn extends StatelessWidget {
  const _Turn(this.turn);
  final Map<String, Object?> turn;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final f = Fmt.of(context);
    final scheme = Theme.of(context).colorScheme;
    final messages = [
      for (final m in turn['messages']! as List) m! as Map<String, Object?>,
    ];
    final calls = <String, Map<String, Object?>>{
      for (final m in messages)
        for (final c in (m['toolCalls'] as List?) ?? const [])
          '${(c! as Map)['id']}': c as Map<String, Object?>,
    };
    final results = [
      for (final m in messages)
        if (m['role'] == 'tool' || m['role'] == 'context') m,
    ];
    final summaries = results.any((m) => m['role'] == 'context');
    final failed = turn['status'] == 'failed';
    final answer = failed ? null : '${messages.last['content']}';
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Question('${messages.first['content']}'),
          if (results.isNotEmpty)
            Theme(
              data: Theme.of(context)
                  .copyWith(dividerColor: const Color(0x00000000)),
              child: ExpansionTile(
                key: ValueKey('lookups-${turn['at']}'),
                tilePadding: EdgeInsets.zero,
                childrenPadding: EdgeInsets.zero,
                dense: true,
                title: Muted(
                  summaries
                      ? s.assistantSummariesSent(results.length)
                      : s.assistantLookups(results.length),
                ),
                children: [
                  for (final r in results)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: r['role'] == 'context'
                          ? Text(
                              s.assistantSummaryOf(
                                s.packTopic('${r['topic']}'),
                                '${r['from']}',
                                addDays('${r['until']}', -1),
                              ),
                            )
                          : Text(
                              '${r['name']} '
                              '${calls['${r['toolCallId']}']?['arguments'] ?? ''}',
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 12,
                              ),
                            ),
                      subtitle: Text(
                        r['status'] != 'error'
                            ? s.assistantCharacters(
                                f.number(r['characters'], digits: 0),
                              )
                            : s.assistantLookupError,
                      ),
                      trailing: const Icon(Icons.chevron_right, size: 18),
                      onTap: () => showDialog<void>(
                        context: context,
                        builder: (context) => AlertDialog(
                          title: Text(s.assistantSentContent),
                          content: SingleChildScrollView(
                            child: SelectableText(
                              '${r['content']}',
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 12,
                              ),
                            ),
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(context),
                              child: Text(s.close),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            )
          else
            const SizedBox(height: 12),
          if (failed)
            Text(
              '${s.assistantFailed}: '
              '${(turn['error'] as Map?)?['message'] ?? ''}',
              style: TextStyle(color: scheme.error),
            )
          else ...[
            Muted(s.assistantFrom('${turn['model']}', _host(turn['endpoint']))),
            const SizedBox(height: 6),
            SelectionArea(child: AssistantText(answer!)),
            if (turn['limitReached'] == true) ...[
              const SizedBox(height: 6),
              Muted(s.assistantLimitReached),
            ],
          ],
        ],
      ),
    );
  }
}

/// Hands text to another app through the system share menu. Replaced in
/// tests.
Future<void> Function(String text, String subject) shareText =
    (text, subject) async {
      await SharePlus.instance.share(ShareParams(text: text, subject: subject));
    };

/// A one-shot summary of one topic to paste into any AI service: made on
/// the phone, shown in full, and leaving only when copied or shared.
final class SharePackScreen extends StatefulWidget {
  const SharePackScreen({super.key, this.clock});
  final DateTime? clock;

  @override
  State<SharePackScreen> createState() => _SharePackState();
}

final class _SharePackState extends State<SharePackScreen> {
  String _topic = assistantPackTopics.first;
  int _days = 30;
  bool _question = true;
  bool _busy = false;
  String? _error;
  Map<String, Object?>? _pack;

  Future<void> _create() async {
    final s = S.of(context);
    final profile = ProfileScope.of(context);
    final now = widget.clock ?? DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    setState(() {
      _busy = true;
      _error = null;
      _pack = null;
    });
    try {
      String? dataset;
      try {
        dataset = await exerciseDataset();
      } catch (_) {
        // The pack then names the muscle section as not included.
      }
      final pack = await profile.call<Map<String, Object?>>('assistant pack', {
        'topic': _topic,
        'from': isoDate(today.subtract(Duration(days: _days - 1))),
        'until': isoDate(today.add(const Duration(days: 1))),
        'now': isoInstant(now),
        'exerciseDataset': ?dataset,
      });
      if (mounted) setState(() => _pack = pack);
    } on BodyTmiException catch (e) {
      if (mounted) {
        setState(
          () => _error = e.code == 'conflict' ? s.packTooLarge : e.message,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _text(S s) {
    final pack = _pack!;
    if (!_question) return '${pack['content']}';
    return [
      '${pack['prompt']}',
      if (s.packAnswerLanguage.isNotEmpty) s.packAnswerLanguage,
      '',
      '${pack['content']}',
    ].join('\n');
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final f = Fmt.of(context);
    final pack = _pack;
    return Scaffold(
      appBar: AppBar(title: Text(s.sharePackTitle)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(s.sharePackHint),
          const SizedBox(height: 16),
          SectionLabel(s.packTopicLabel),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final t in assistantPackTopics)
                ChoiceChip(
                  key: ValueKey('pack-topic-$t'),
                  label: Text(s.packTopic(t)),
                  selected: _topic == t,
                  onSelected: (_) => setState(() {
                    _topic = t;
                    _pack = null;
                  }),
                ),
            ],
          ),
          const SizedBox(height: 16),
          SectionLabel(s.packPeriod),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final d in const [7, 30, 90])
                ChoiceChip(
                  key: ValueKey('pack-days-$d'),
                  label: Text(s.packLastDays(d)),
                  selected: _days == d,
                  onSelected: (_) => setState(() {
                    _days = d;
                    _pack = null;
                  }),
                ),
            ],
          ),
          SwitchListTile(
            key: const ValueKey('pack-question'),
            contentPadding: EdgeInsets.zero,
            title: Text(s.packIncludeQuestion),
            value: _question,
            onChanged: (v) => setState(() => _question = v),
          ),
          FilledButton(
            key: const ValueKey('pack-create'),
            onPressed: _busy ? null : _create,
            child: Text(s.packCreate),
          ),
          if (_busy) ...[
            const SizedBox(height: 12),
            const LinearProgressIndicator(),
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
          if (pack != null) ...[
            const SizedBox(height: 20),
            Text(s.packNotice),
            const SizedBox(height: 8),
            Muted(s.packCharacters(f.number(_text(s).length, digits: 0))),
            if ((pack['notIncluded']! as List).isNotEmpty)
              Muted(s.packNotIncluded((pack['notIncluded']! as List).length)),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    key: const ValueKey('pack-copy'),
                    icon: const Icon(Icons.copy),
                    label: Text(s.copy),
                    onPressed: () async {
                      final messenger = ScaffoldMessenger.of(context);
                      await Clipboard.setData(ClipboardData(text: _text(s)));
                      messenger.showSnackBar(
                        SnackBar(content: Text(s.copiedText)),
                      );
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.icon(
                    key: const ValueKey('pack-share'),
                    icon: const Icon(Icons.ios_share),
                    label: Text(s.shareAction),
                    onPressed: () => shareText(_text(s), '${pack['title']}'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: SelectableText(
                  _text(s),
                  key: const ValueKey('pack-text'),
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// One waiting suggestion from a service: what it would create, why, who
/// suggested it, and the person's answer.
final class _Suggestion extends StatefulWidget {
  const _Suggestion(this.draft, {this.clock});
  final Map<String, Object?> draft;
  final DateTime? clock;

  @override
  State<_Suggestion> createState() => _SuggestionState();
}

final class _SuggestionState extends State<_Suggestion> {
  bool _busy = false;
  String? _error;

  Future<void> _answer(bool accept) async {
    final s = S.of(context);
    final profile = ProfileScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await profile.write<Map<String, Object?>>(
        accept ? 'assistant draft-accept' : 'assistant draft-decline',
        {
          'draftId': widget.draft['id'],
          'expectedVersion': widget.draft['version'],
          'at': isoInstant(widget.clock ?? DateTime.now()),
        },
      );
      if (accept) {
        messenger.showSnackBar(SnackBar(content: Text(s.suggestionAccepted)));
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = _message(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final draft = widget.draft;
    final record = draft['record']! as Map;
    final goal = draft['kind'] == 'goal';
    final series = (draft['series']! as List).join(', ');
    final origin = draft['origin'] as Map?;
    final List<String> lines;
    if (goal) {
      final t = record['target']! as Map;
      final target = switch (t['relation']) {
        'atLeast' => s.targetAtLeast('${t['value']}'),
        'atMost' => s.targetAtMost('${t['value']}'),
        _ => s.targetWithin('${t['minimum']}', '${t['maximum']}'),
      };
      lines = [
        '$series: $target (${record['aggregate'] ?? 'mean'})',
        [
          s.suggestionFromDate('${record['from']}'),
          if (record['until'] != null)
            s.suggestionToDate(addDays('${record['until']}', -1)),
        ].join(' '),
      ];
    } else {
      final b = record['baseline']! as Map, t = record['trial']! as Map;
      lines = [
        '${(record['action']! as Map)['description']}',
        s.suggestionBaseline('${b['from']}', addDays('${b['until']}', -1)),
        s.suggestionTrialPeriod('${t['from']}', addDays('${t['until']}', -1)),
        series,
      ];
    }
    return Card(
      key: ValueKey('suggestion-${draft['id']}'),
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Muted(goal ? s.suggestionGoal : s.suggestionTrial),
            const SizedBox(height: 2),
            Text(
              '${goal ? record['name'] : record['question']}',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
            for (final l in lines) Text(l),
            if (draft['reason'] != null) ...[
              const SizedBox(height: 6),
              Text(
                '${draft['reason']}',
                style: const TextStyle(fontStyle: FontStyle.italic),
              ),
            ],
            if (origin != null) ...[
              const SizedBox(height: 6),
              Muted(
                s.suggestionFrom(
                  '${origin['model']}',
                  _host(origin['endpoint']),
                ),
              ),
            ],
            if (_error != null)
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  key: ValueKey('decline-${draft['id']}'),
                  onPressed: _busy ? null : () => _answer(false),
                  child: Text(s.suggestionDecline),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  key: ValueKey('accept-${draft['id']}'),
                  onPressed: _busy ? null : () => _answer(true),
                  child: Text(s.suggestionAccept),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
