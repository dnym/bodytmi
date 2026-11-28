import 'package:material_ui/material_ui.dart';

import 'format.dart';
import 'l10n/strings.dart';
import 'profile.dart';

/// Display names for exercises, implementations and equipment: the
/// catalog's label for the app's language, else its root name, else the
/// identifier made readable. Workouts keep identifiers; only display
/// changes.
final class CatalogNames {
  const CatalogNames._(this._entries);

  /// No catalog: every name is the readable identifier.
  static const empty = CatalogNames._({});

  /// kind → id → latest catalog entry.
  final Map<String, Map<String, Map<String, Object?>>> _entries;

  static Future<CatalogNames> load(ProfileClient p) async {
    final entries = <String, Map<String, Map<String, Object?>>>{};
    for (final kind in const ['exercise', 'implementation', 'equipment']) {
      final latest = <String, (int, Map<String, Object?>)>{};
      for (final row in await p.call<List<Object?>>('$kind list')) {
        final entry = at(row, [kind]);
        final revision = at(row, ['revision']);
        if (entry is! Map<String, Object?> || revision is! int) continue;
        final id = '${entry['id']}';
        if ((latest[id]?.$1 ?? 0) < revision) latest[id] = (revision, entry);
      }
      entries[kind] = {for (final e in latest.entries) e.key: e.value.$2};
    }
    return CatalogNames._(entries);
  }

  String _name(BuildContext context, String kind, String id) {
    final entry = _entries[kind]?[id];
    return entry == null ? prettyId(id) : localName(context, entry);
  }

  String exercise(BuildContext context, String id) =>
      _name(context, 'exercise', id);
  String implementation(BuildContext context, String id) =>
      _name(context, 'implementation', id);
  String equipment(BuildContext context, String id) =>
      _name(context, 'equipment', id);

  /// Every catalog identifier, of any kind.
  Iterable<String> get ids => {for (final k in _entries.values) ...k.keys};

  /// The name of [id] whichever kind it is (equipment first, as blueprint
  /// choices mostly pick equipment).
  String any(BuildContext context, String id) {
    for (final kind in const ['equipment', 'exercise', 'implementation']) {
      if (_entries[kind]?.containsKey(id) == true) {
        return _name(context, kind, id);
      }
    }
    return id;
  }
}

/// A catalog or measure entry's name for the app's language: its label
/// (`labels.<lang>.name`), else its root name, else its id made readable.
String localName(BuildContext context, Map<Object?, Object?> entry) {
  final language = Localizations.localeOf(context).languageCode;
  final labels = (entry['labels'] as Map?) ?? const {};
  for (final MapEntry(:key, :value) in labels.entries) {
    final tag = '$key'.toLowerCase();
    if ((tag == language || tag.startsWith('$language-')) &&
        value is Map &&
        value['name'] is String) {
      return value['name'] as String;
    }
  }
  return entry['name'] as String? ?? prettyId('${entry['id'] ?? ''}');
}
