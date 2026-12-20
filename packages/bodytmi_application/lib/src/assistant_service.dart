import 'dart:convert';

import 'package:bodytmi_core/bodytmi_core.dart';

import 'training_repository.dart';

const assistantSettingsKind = 'assistant-settings';
const assistantConversationKind = 'assistant-conversation';

/// The stored size limit of one conversation, in characters of its JSON.
const assistantMaxConversationCharacters = 4 * 1024 * 1024;

(String, int) decodeAssistantSettings(Map<String, Object?> s) =>
    ('settings', AssistantSettingsRevision.fromJson(s).number);

(String, int) decodeAssistantConversation(Map<String, Object?> s) =>
    (AssistantConversation.fromJson(s).id, 1);

/// Settings and stored conversations of the AI assistant (D25). Nothing
/// here talks to a service; the API key is never stored.
final class AssistantService {
  const AssistantService(this.repository);
  final TrainingRepository repository;

  Future<AssistantSettingsRevision?> settingsRevision() async {
    final rows = await repository.dietRecords(kind: assistantSettingsKind);
    AssistantSettingsRevision? latest;
    for (final r in rows) {
      final s = AssistantSettingsRevision.fromJson(r.snapshot);
      if (s.number > (latest?.number ?? 0)) latest = s;
    }
    return latest;
  }

  Future<AssistantSettingsRevision> configure(
    Object? settings,
    int expectedRevision,
  ) => repository.transaction(() async {
    final before = await settingsRevision();
    if ((before?.number ?? 0) != expectedRevision)
      throw const BodyTmiException('conflict', 'Assistant settings changed.');
    final next = AssistantSettingsRevision.publish(settings, previous: before);
    await repository.saveDietRecord(
      DietRecord(assistantSettingsKind, 'settings', next.number, next.toJson()),
    );
    return next;
  });

  Future<List<AssistantConversation>> conversations() async =>
      [
        for (final r in await repository.dietRecords(
          kind: assistantConversationKind,
        ))
          AssistantConversation.fromJson(r.snapshot),
      ]..sort((a, b) {
        final t = parseInstant(
          b.updatedAt,
          'updatedAt',
        ).compareTo(parseInstant(a.updatedAt, 'updatedAt'));
        return t != 0 ? t : a.id.compareTo(b.id);
      });

  Future<AssistantConversation?> find(String id) async {
    for (final r in await repository.dietRecords(
      kind: assistantConversationKind,
    )) {
      if (r.id == id) return AssistantConversation.fromJson(r.snapshot);
    }
    return null;
  }

  Future<AssistantConversation> conversation(String id) async =>
      await find(id) ??
      (throw BodyTmiException('not_found', 'No conversation $id.'));

  /// Saves [next], which holds one more turn than the stored conversation
  /// ([expectedVersion], 0 for a new one).
  Future<void> save(AssistantConversation next, int expectedVersion) =>
      repository.transaction(() async {
        final before = await find(next.id);
        if ((before?.version ?? 0) != expectedVersion ||
            next.version != expectedVersion + 1)
          throw BodyTmiException(
            'conflict',
            'Conversation ${next.id} changed or exists.',
          );
        if (jsonEncode(next.toJson()).length >
            assistantMaxConversationCharacters)
          throw const BodyTmiException(
            'conflict',
            'The conversation is full; start a new one.',
          );
        await repository.saveDietRecord(
          DietRecord(assistantConversationKind, next.id, 1, next.toJson()),
        );
      });

  Future<void> delete(String id, int expectedVersion) =>
      repository.transaction(() async {
        final before = await conversation(id);
        if (before.version != expectedVersion)
          throw BodyTmiException('conflict', 'Conversation $id changed.');
        await repository.deleteDietRecord(assistantConversationKind, id);
      });

  /// Deletes every conversation; returns how many.
  Future<int> deleteAll() => repository.transaction(() async {
    final all = await conversations();
    for (final c in all) {
      await repository.deleteDietRecord(assistantConversationKind, c.id);
    }
    return all.length;
  });
}
