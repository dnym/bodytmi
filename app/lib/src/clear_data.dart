import 'package:bodytmi_core/bodytmi_core.dart';
import 'package:material_ui/material_ui.dart';

import 'format.dart';
import 'l10n/strings.dart';
import 'profile.dart';
import 'reminders.dart';
import 'removal.dart';
import 'widgets.dart';

/// Opens Clear data (from More).
Future<void> openClearData(BuildContext context, {DateTime? clock}) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => ClearDataScreen(clock: clock)),
    );

/// More → Clear data: tick whole areas (what was logged, optionally only
/// before a date, and what was set up), review what would go and what
/// cannot, then delete for good after a backup. Uses `clear areas`,
/// `clear preview` and `clear apply`.
final class ClearDataScreen extends StatefulWidget {
  const ClearDataScreen({super.key, this.clock});
  final DateTime? clock;

  @override
  State<ClearDataScreen> createState() => _ClearDataScreenState();
}

final class _ClearDataScreenState extends State<ClearDataScreen> {
  List<Map<String, Object?>>? areas;
  final ticked = <String>{};
  String? before;
  bool keepEaten = true;
  bool busy = false;
  int _load = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (areas == null && _load == 0) _reload();
  }

  Future<void> _reload() async {
    final load = ++_load;
    final profile = ProfileScope.of(context);
    try {
      final data = await profile.call<Map<String, Object?>>('clear areas', {
        'before': ?before,
      });
      if (!mounted || load != _load) return;
      setState(() {
        areas = [for (final a in data['areas']! as List) (a as Map).cast()];
        ticked.removeWhere((id) => _total(id) == 0);
      });
    } on BodyTmiException catch (e) {
      if (mounted) _show(e.message);
    }
  }

  int _total(String id) =>
      (areas?.where((a) => a['area'] == id).firstOrNull?['total'] as int?) ?? 0;

  void _show(String message) =>
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));

  Future<void> _pickDate() async {
    final today = widget.clock ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: before == null ? today : DateTime.parse(before!),
      firstDate: DateTime(2000),
      lastDate: today.add(const Duration(days: 1)),
      helpText: S.of(context).clearOnlyBefore,
    );
    if (picked == null || !mounted) return;
    setState(() => before = isoDate(picked));
    await _reload();
  }

  bool get _asksKeepEaten =>
      ticked.contains('foods') &&
      (!ticked.contains('food-diary') || before != null);

  Future<void> _review() async {
    final profile = ProfileScope.of(context);
    final s = S.of(context);
    setState(() => busy = true);
    try {
      final fields = <String, Object?>{
        'before': ?before,
        if (_asksKeepEaten && keepEaten) 'keepEaten': true,
      };
      final preview = await profile.call<Map<String, Object?>>(
        'clear preview',
        {...fields, 'areas': ticked.toList()},
      );
      if (!mounted) return;
      final views = [
        for (final a in preview['areas']! as List)
          (a as Map).cast<String, Object?>(),
      ];
      final clearable = [
        for (final a in views)
          if (!a.containsKey('blocked') && (a['total']! as int) > 0)
            a['area']! as String,
      ];
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (_) => _ReviewDialog(views: views, canDelete: clearable),
      );
      if (confirmed != true || clearable.isEmpty || !mounted) return;
      await backupBeforeDelete(profile);
      final done = await profile.write<Map<String, Object?>>('clear apply', {
        ...fields,
        'areas': clearable,
        'confirm': true,
      });
      if (clearable.contains('goals')) await refreshRemindersQuietly(profile);
      if (!mounted) return;
      _show(s.clearDone(done['total']! as int));
      setState(ticked.clear);
      await _reload();
    } on BodyTmiException catch (e) {
      if (mounted) _show(e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget _area(Map<String, Object?> a) {
    final s = S.of(context);
    final id = a['area']! as String;
    final total = a['total']! as int;
    final hint = s.clearAreaHint(id);
    return CheckboxListTile(
      key: ValueKey('clear-$id'),
      contentPadding: EdgeInsets.zero,
      controlAffinity: ListTileControlAffinity.leading,
      value: ticked.contains(id),
      onChanged: total == 0 || busy
          ? null
          : (v) =>
                setState(() => v == true ? ticked.add(id) : ticked.remove(id)),
      title: Text(s.clearArea(id)),
      subtitle: Text(
        hint.isEmpty ? s.clearItems(total) : '${s.clearItems(total)} · $hint',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final f = Fmt.of(context);
    final list = areas;
    return Scaffold(
      appBar: AppBar(title: Text(s.clearData)),
      body: list == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Muted(s.clearDataNote),
                const SizedBox(height: 12),
                SectionCard(
                  title: s.clearLogged,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ListTile(
                        key: const ValueKey('clear-before'),
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.event_outlined),
                        title: Text(s.clearOnlyBefore),
                        subtitle: Text(
                          before == null
                              ? s.clearEverything
                              : s.clearBefore(f.shortDateYear(before!)),
                        ),
                        trailing: before == null
                            ? null
                            : IconButton(
                                tooltip: s.clear,
                                icon: const Icon(Icons.close),
                                onPressed: busy
                                    ? null
                                    : () {
                                        setState(() => before = null);
                                        _reload();
                                      },
                              ),
                        onTap: busy ? null : _pickDate,
                      ),
                      const Divider(),
                      for (final a in list)
                        if (a['kind'] == 'records') _area(a),
                    ],
                  ),
                ),
                SectionCard(
                  title: s.clearSetUp,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Muted(s.clearSetUpNote),
                      for (final a in list)
                        if (a['kind'] == 'setup') ...[
                          _area(a),
                          if (a['area'] == 'foods' && _asksKeepEaten)
                            Padding(
                              padding: const EdgeInsets.only(left: 32),
                              child: SwitchListTile(
                                key: const ValueKey('clear-keep-eaten'),
                                contentPadding: EdgeInsets.zero,
                                value: keepEaten,
                                onChanged: busy
                                    ? null
                                    : (v) => setState(() => keepEaten = v),
                                title: Text(s.clearKeepEaten),
                              ),
                            ),
                        ],
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                FilledButton.icon(
                  key: const ValueKey('clear-review'),
                  style: FilledButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.error,
                    foregroundColor: Theme.of(context).colorScheme.onError,
                  ),
                  onPressed: ticked.isEmpty || busy ? null : _review,
                  icon: const Icon(Icons.delete_sweep_outlined),
                  label: Text(s.clearReview),
                ),
                if (busy)
                  const Padding(
                    padding: EdgeInsets.only(top: 12),
                    child: LinearProgressIndicator(),
                  ),
              ],
            ),
    );
  }
}

final class _ReviewDialog extends StatelessWidget {
  const _ReviewDialog({required this.views, required this.canDelete});
  final List<Map<String, Object?>> views;
  final List<String> canDelete;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final error = Theme.of(context).colorScheme.error;
    final total = views.fold<int>(0, (n, a) => n + ((a['total'] as int?) ?? 0));
    Iterable<String> kept(Map<String, Object?> a) sync* {
      for (final k in (a['kept'] as List?) ?? const []) {
        final m = k as Map;
        if (m['runId'] != null) {
          yield s.clearKept('run', m['sessions']! as int);
        } else if (m['equipment'] != null) {
          yield s.clearKept('equipment', m['equipment']! as int);
        } else if (m['keptAsQuickEntries'] != null) {
          yield s.clearKept('entries', m['keptAsQuickEntries']! as int);
        }
      }
    }

    return AlertDialog(
      title: Text(s.clearReviewTitle),
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(canDelete.isEmpty ? s.clearNothing : s.clearReviewBody(total)),
            for (final a in views) ...[
              const SizedBox(height: 12),
              Text(
                s.clearArea(a['area']! as String),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              if (a['blocked'] case final String reason)
                Text(s.clearCannot(reason), style: TextStyle(color: error))
              else ...[
                Text(s.clearItems(a['total']! as int)),
                for (final line in kept(a)) Muted(line),
              ],
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(s.cancel),
        ),
        FilledButton(
          key: const ValueKey('clear-confirm'),
          style: FilledButton.styleFrom(
            backgroundColor: error,
            foregroundColor: Theme.of(context).colorScheme.onError,
          ),
          onPressed: canDelete.isEmpty
              ? null
              : () => Navigator.pop(context, true),
          child: Text(s.deleteForGood),
        ),
      ],
    );
  }
}
