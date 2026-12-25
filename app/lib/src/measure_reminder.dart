import 'package:bodytmi_core/bodytmi_core.dart';
import 'package:material_ui/material_ui.dart';

import 'body_entry.dart' show circumferenceSites;
import 'format.dart';
import 'goals.dart' show ReminderSwitch, resave;
import 'l10n/strings.dart';
import 'measures.dart' show MeasureInput;
import 'profile.dart';
import 'quick_entry.dart';
import 'reminders.dart';
import 'widgets.dart';

/// Something a person measures and can be reminded of: a measure, with the
/// attributes that make it one item (a circumference's site).
final class MeasureItem {
  const MeasureItem({
    required this.measure,
    required this.name,
    this.attributes = const {},
    this.kind = 'quantity',
    this.unit = '',
    this.custom = false,
  });

  factory MeasureItem.weight(S s) => MeasureItem(
    measure: 'body-mass',
    attributes: const {'context': 'health'},
    name: s.weight,
    unit: 'kg',
  );
  factory MeasureItem.bodyFat(S s) =>
      MeasureItem(measure: 'body-fat', name: s.bodyFat, unit: 'percent');
  factory MeasureItem.height(S s) =>
      MeasureItem(measure: 'height', name: s.height, unit: 'cm');
  factory MeasureItem.circumference(S s, String site) => MeasureItem(
    measure: 'circumference',
    attributes: {'site': site},
    name: s.circumferenceSite(site),
    unit: 'cm',
  );

  /// An item of a measure definition (your own measures).
  factory MeasureItem.of(
    Map<String, Object?> definition, [
    Map<String, String> attributes = const {},
  ]) => MeasureItem(
    measure: '${definition['id']}',
    attributes: attributes,
    name: '${definition['name']}',
    kind: '${definition['kind']}',
    unit: '${definition['unit'] ?? ''}',
    custom: true,
  );

  final String measure;
  final Map<String, String> attributes;
  final String name;

  /// quantity, rating, boolean or text.
  final String kind;
  final String unit;
  final bool custom;

  String get key => [
    measure,
    for (final e in attributes.entries) '${e.key}=${e.value}',
  ].join(';');

  Map<String, Object?> get action => {
    'kind': 'observation',
    'measure': measure,
    if (attributes.isNotEmpty) 'attributes': attributes,
  };

  /// What its reminder is called.
  String reminderName(S s) => s.logItem(custom ? name : name.toLowerCase());

  /// Whether [routine] reminds of this item. A weigh-in routine that names
  /// no context is the weight's.
  bool remindedBy(Map<String, Object?> routine) {
    final a = routine['action'];
    if (a is! Map || a['kind'] != 'observation' || a['measure'] != measure) {
      return false;
    }
    final named = (a['attributes'] as Map?) ?? const {};
    if (named.isEmpty) return attributes.isEmpty || measure == 'body-mass';
    return named.length == attributes.length &&
        named.entries.every((e) => attributes[e.key] == e.value);
  }

  /// Every item the app can remind of: weight, body fat, circumferences,
  /// height and your own measures that are not archived.
  static Future<List<MeasureItem>> all(ProfileClient p, S s) async {
    final archived = {
      for (final id in await p.call<List<Object?>>('measure archived')) '$id',
    };
    return [
      MeasureItem.weight(s),
      MeasureItem.bodyFat(s),
      for (final site in circumferenceSites) MeasureItem.circumference(s, site),
      MeasureItem.height(s),
      for (final m in await p.call<List<Object?>>('measure list'))
        if ((m! as Map)['builtIn'] != true &&
            !archived.contains('${at(m, ['measure', 'id'])}'))
          MeasureItem.of(at(m, ['measure'])! as Map<String, Object?>),
    ];
  }

  /// The item [routine] asks to log, or null when it is no measurement (or
  /// its measure is gone).
  static Future<MeasureItem?> ofRoutine(
    ProfileClient p,
    S s,
    Map<String, Object?> routine,
  ) async {
    if (at(routine, ['action', 'kind']) != 'observation') return null;
    for (final item in await all(p, s)) {
      if (item.remindedBy(routine)) return item;
    }
    for (final m in await p.call<List<Object?>>('measure list')) {
      final definition = at(m, ['measure'])! as Map<String, Object?>;
      if (definition['id'] == at(routine, ['action', 'measure'])) {
        return MeasureItem.of(definition, {
          ...?(at(routine, ['action', 'attributes']) as Map?)
              ?.cast<String, String>(),
        });
      }
    }
    return null;
  }
}

/// What a routine's time can follow, in the order offered. The times come
/// from `routine anchors`: logged, planned or usual sleep, and the sun.
const scheduleAnchors = ['wake', 'bedtime', 'sunrise', 'sunset'];

/// Offsets offered with one tap, in minutes after the anchor.
const _suggestedOffsets = {
  'wake': [0, 30, 60],
  'bedtime': [-90, -60, -30],
  'sunrise': [0, 30, 60],
  'sunset': [-60, -30, 0],
};

/// The days and time of a routine while they are edited.
final class ScheduleDraft {
  ScheduleDraft({Set<int>? days, int hour = 8}) {
    this.days.addAll(days ?? const {1, 2, 3, 4, 5, 6, 7});
    time = DateTime(2000, 1, 1, hour);
  }

  factory ScheduleDraft.of(Map<String, Object?> schedule) {
    final weekdays = (schedule['weekdays'] as List?)?.cast<int>().toSet();
    final d = ScheduleDraft(days: weekdays);
    d._window = schedule['windowMinutes'];
    final every = schedule['every'] as Map?;
    if (every != null) {
      d.repeat = '${every['unit']}';
      d.count.text = '${every['count']}';
      if (weekdays == null) d.days.clear();
    }
    final relative = schedule['relative'] as Map<String, Object?>?;
    final clock = schedule['at'] as String?;
    if (clock != null) {
      d.time = DateTime(
        2000,
        1,
        1,
        int.parse(clock.substring(0, 2)),
        int.parse(clock.substring(3)),
      );
    } else if (scheduleAnchors.contains(relative?['anchor'])) {
      d.relativeTo(
        '${relative!['anchor']}',
        (relative['offsetMinutes'] as int?) ?? 0,
      );
    } else {
      // Any time, or an anchor the app does not edit: kept as it is.
      d.when = 'kept';
      d._relative = relative;
    }
    return d;
  }

  /// `days` (chosen weekdays), or every N `week` or `month`.
  String repeat = 'days';
  final days = <int>{};
  final count = TextEditingController(text: '4');

  /// `clock`, one of [scheduleAnchors], or `kept`.
  String when = 'clock';

  /// Sets the time to [minutes] after [anchor] (before it when negative).
  void relativeTo(String anchor, int minutes) {
    when = anchor;
    before = minutes < 0;
    offset.text = '${minutes.abs()}';
  }

  /// Minutes after the anchor; null when what is typed is no number.
  int? get offsetMinutes {
    final n = int.tryParse(offset.text.trim());
    return n == null || n < 0 || n > 720 ? null : (before ? -n : n);
  }

  late DateTime time;
  final offset = TextEditingController(text: '30');
  bool before = false;
  Map<String, Object?>? _relative;
  Object? _window;

  bool get staysDue => repeat != 'days' || days.length == 1;

  void dispose() {
    count.dispose();
    offset.dispose();
  }

  /// The routine schedule, or what is wrong with it.
  ({Map<String, Object?>? schedule, String? problem}) read(S s) {
    final n = int.tryParse(count.text.trim());
    if (repeat != 'days' && (n == null || n < 1 || n > 52)) {
      return (schedule: null, problem: s.enterInterval);
    }
    if (repeat == 'days' && days.isEmpty) {
      return (schedule: null, problem: s.chooseADay);
    }
    final minutes = offsetMinutes;
    final anchored = scheduleAnchors.contains(when);
    if (anchored && minutes == null) {
      return (schedule: null, problem: s.minutesWholeNumber);
    }
    String two(int v) => v.toString().padLeft(2, '0');
    return (
      schedule: {
        if (days.isNotEmpty && days.length < 7)
          'weekdays': days.toList()..sort(),
        if (repeat != 'days') 'every': {'count': n, 'unit': repeat},
        if (when == 'clock') 'at': '${two(time.hour)}:${two(time.minute)}',
        if (anchored) 'relative': {'anchor': when, 'offsetMinutes': minutes},
        if (when == 'kept') 'relative': ?_relative,
        'windowMinutes': ?_window,
      },
      problem: null,
    );
  }
}

/// A schedule in words: "Sundays · 08:00", "Every 4 weeks, Sunday · 30 min
/// after waking".
String scheduleText(S s, Map<String, Object?> schedule) {
  final days = ((schedule['weekdays'] as List?) ?? const []).cast<int>();
  final every = schedule['every'] as Map?;
  final names = days.length == 1
      ? s.weekdays[days.single - 1]
      : [for (final d in days) s.weekdayShort(d)].join(', ');
  final relative = schedule['relative'] as Map?;
  return [
    if (every != null)
      [
        s.everyInterval(every['count'] as int, '${every['unit']}'),
        if (names.isNotEmpty) names,
      ].join(', ')
    else if (days.isEmpty || days.length == 7)
      s.everyDay
    else if (days.length == 1)
      s.everyWeekday(days.single)
    else
      names,
    if (schedule['at'] != null) '${schedule['at']}',
    if (scheduleAnchors.contains(relative?['anchor']))
      s.relativeTime(
        '${relative!['anchor']}',
        (relative['offsetMinutes'] as int?) ?? 0,
      ),
  ].join(' · ');
}

/// Edits a [ScheduleDraft]: which days or how often, and when.
final class ScheduleFields extends StatefulWidget {
  const ScheduleFields({
    super.key,
    required this.draft,
    required this.onChanged,
    required this.date,
  });
  final ScheduleDraft draft;
  final VoidCallback onChanged;

  /// The day whose sleep and sun times are shown.
  final DateTime date;

  @override
  State<ScheduleFields> createState() => _ScheduleFieldsState();
}

final class _ScheduleFieldsState extends State<ScheduleFields> {
  Map<String, Map<String, Object?>>? anchors;
  bool _asked = false;

  ScheduleDraft get draft => widget.draft;
  VoidCallback get onChanged => widget.onChanged;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_asked) return;
    _asked = true;
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await ProfileScope.of(context).call<Map<String, Object?>>(
        'routine anchors',
        {'date': isoDate(widget.date)},
      );
      if (!mounted) return;
      setState(
        () => anchors = {
          for (final a in r['anchors']! as List)
            '${(a as Map)['anchor']}': a.cast<String, Object?>(),
        },
      );
    } on BodyTmiException {
      // No suggestions; a clock time can still be set.
    }
  }

  /// That day's time [minutes] after [anchor], or null when unknown.
  String? _clock(String anchor, int minutes) {
    final clock = anchors?[anchor]?['clock'] as String?;
    if (clock == null) return null;
    final m =
        (int.parse(clock.substring(0, 2)) * 60 +
            int.parse(clock.substring(3)) +
            minutes) %
        1440;
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(m ~/ 60)}:${two(m % 60)}';
  }

  List<Widget> _anchorFields(S s) {
    final when = draft.when;
    final minutes = draft.offsetMinutes;
    final clock = minutes == null ? null : _clock(when, minutes);
    return [
      Wrap(
        spacing: 6,
        children: [
          for (final m in _suggestedOffsets[when]!)
            ChoiceChip(
              key: ValueKey('offset-$m'),
              label: Text(
                [s.relativeTime(when, m), ?_clock(when, m)].join(' · '),
              ),
              selected: minutes == m,
              onSelected: (_) {
                draft.relativeTo(when, m);
                onChanged();
              },
            ),
        ],
      ),
      const SizedBox(height: 10),
      Row(
        children: [
          Expanded(
            child: TextField(
              key: const ValueKey('anchor-minutes'),
              controller: draft.offset,
              keyboardType: TextInputType.number,
              onChanged: (_) => onChanged(),
              decoration: InputDecoration(
                labelText: s.minutesLabel,
                suffixText: 'min',
                border: const OutlineInputBorder(),
              ),
            ),
          ),
          const SizedBox(width: 8),
          SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(value: true, label: Text(s.beforeAnchor)),
              ButtonSegment(value: false, label: Text(s.afterAnchor)),
            ],
            selected: {draft.before},
            onSelectionChanged: (v) {
              draft.before = v.single;
              onChanged();
            },
          ),
        ],
      ),
      const SizedBox(height: 6),
      if (anchors != null)
        Muted(
          clock == null
              ? s.anchorMissing(when)
              : s.anchorSource(
                  clock,
                  when,
                  '${anchors![when]!['clock']}',
                  '${anchors![when]!['basis']}',
                ),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final interval = draft.repeat != 'days';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          children: [
            for (final (key, label) in [
              ('days', s.onDays),
              ('week', s.everyNWeeks),
              ('month', s.everyNMonths),
            ])
              ChoiceChip(
                key: ValueKey('repeat-$key'),
                label: Text(label),
                selected: draft.repeat == key,
                onSelected: (_) {
                  draft.repeat = key;
                  // An interval has one weekday, or none.
                  if (key != 'days' && draft.days.length > 1) {
                    draft.days.clear();
                  }
                  onChanged();
                },
              ),
          ],
        ),
        const SizedBox(height: 10),
        if (interval)
          CountField(
            key: const ValueKey('interval'),
            controller: draft.count,
            label: draft.repeat == 'week' ? s.weeksBetween : s.monthsBetween,
            helper: s.intervalHelp,
          ),
        Wrap(
          spacing: 6,
          children: [
            for (var d = 1; d <= 7; d++)
              FilterChip(
                key: ValueKey('weekday-$d'),
                showCheckmark: false,
                visualDensity: VisualDensity.compact,
                label: Text(s.weekdayShort(d)),
                selected: draft.days.contains(d),
                onSelected: (on) {
                  if (interval) draft.days.clear();
                  on ? draft.days.add(d) : draft.days.remove(d);
                  onChanged();
                },
              ),
          ],
        ),
        if (interval) Muted(s.intervalDayHelp),
        const SizedBox(height: 10),
        Wrap(
          spacing: 6,
          children: [
            for (final w in ['clock', ...scheduleAnchors])
              ChoiceChip(
                key: ValueKey('when-$w'),
                label: Text(
                  w == 'clock'
                      ? s.atAClockTime
                      : [s.anchorName(w), ?_clock(w, 0)].join(' '),
                ),
                selected: draft.when == w,
                onSelected: (_) {
                  if (w == 'clock') {
                    draft.when = w;
                  } else if (draft.when != w) {
                    draft.relativeTo(w, _suggestedOffsets[w]![1]);
                  }
                  onChanged();
                },
              ),
          ],
        ),
        const SizedBox(height: 6),
        if (scheduleAnchors.contains(draft.when))
          ..._anchorFields(s)
        else if (draft.when == 'clock')
          TimeRow(
            label: s.dueAt,
            value: draft.time,
            onChanged: (t) {
              draft.time = t;
              onChanged();
            },
          ),
      ],
    );
  }
}

/// Sets, changes or ends the reminder of [item], or changes the days and
/// time of any [routine].
final class ReminderSheet extends StatefulWidget {
  const ReminderSheet({
    super.key,
    this.item,
    this.practice,
    this.routine,
    required this.now,
  }) : assert(item != null || practice != null || routine != null);
  final MeasureItem? item;

  /// A practice to be reminded of, as its ID and shown name.
  final (String, String)? practice;

  /// The routine behind the reminder; an ended one starts again.
  final Map<String, Object?>? routine;
  final DateTime now;

  @override
  State<ReminderSheet> createState() => _ReminderSheetState();
}

final class _ReminderSheetState extends State<ReminderSheet> {
  late final draft = widget.routine == null && widget.item == null
      ? _practiceDraft(widget.practice!.$1)
      : widget.routine == null
      // Weight is best taken daily; the rest on Sundays.
      ? ScheduleDraft(
          days: widget.item!.measure == 'body-mass' ? null : const {7},
        )
      : ScheduleDraft.of(widget.routine!['schedule']! as Map<String, Object?>);

  /// Deep rest is suggested an hour before bed; anything else at a time.
  static ScheduleDraft _practiceDraft(String id) {
    final d = ScheduleDraft();
    if (id == 'deep-rest') d.relativeTo('bedtime', -60);
    return d;
  }

  String? problem;
  bool busy = false;
  bool? notifying;

  String get _today => isoDate(widget.now);
  bool get _active =>
      widget.routine != null && !routineEnded(widget.routine!, _today);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (notifying == null) {
      ReminderSettings.enabled(ProfileScope.of(context).path).then((v) {
        if (mounted) setState(() => notifying = v);
      });
    }
  }

  @override
  void dispose() {
    draft.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final s = S.of(context);
    final (:schedule, problem: wrong) = draft.read(s);
    if (schedule == null) {
      setState(() => problem = wrong);
      return;
    }
    final profile = ProfileScope.of(context);
    final navigator = Navigator.of(context);
    final before = widget.routine;
    setState(() {
      busy = true;
      problem = null;
    });
    try {
      await profile.write<Object?>('routine save', {
        'routine': <String, Object?>{
          if (before == null) ...{
            'id':
                'routine-${stamp(DateTime.now())}-'
                '${widget.item?.measure ?? widget.practice!.$1}',
            'name': widget.item?.reminderName(s) ?? widget.practice!.$2,
            'action':
                widget.item?.action ??
                {'kind': 'practice', 'practiceId': widget.practice!.$1},
          } else
            for (final e in before.entries)
              if (e.key != 'version' && e.key != 'until') e.key: e.value,
          'schedule': schedule,
          'from': _active ? before!['from'] : _today,
        },
        'expectedVersion': before?['version'] ?? 0,
      });
      navigator.pop();
    } on BodyTmiException catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          problem = e.message;
        });
      }
    }
  }

  Future<void> _end() async {
    final navigator = Navigator.of(context);
    final from = '${widget.routine!['from']}';
    await resave(context, 'routine', widget.routine!, {
      'until': from.compareTo(_today) > 0 ? from : _today,
    });
    navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return EntrySheet(
      title:
          widget.item?.name ??
          widget.practice?.$2 ??
          '${widget.routine!['name']}',
      action: s.save,
      onAction: busy ? null : _save,
      children: [
        if (widget.item != null) ...[
          Muted(s.remindMeToMeasure),
          const SizedBox(height: 8),
        ],
        ScheduleFields(
          draft: draft,
          date: widget.now,
          onChanged: () => setState(() {}),
        ),
        if (widget.item != null)
          Muted(draft.staysDue ? s.staysDueNote : s.lapsesNote),
        if (notifying == false) const ReminderSwitch(),
        if (_active && (widget.item != null || widget.practice != null))
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: busy ? null : _end,
              child: Text(s.stopReminding),
            ),
          ),
        if (problem != null) ProblemText(problem!),
      ],
    );
  }
}

/// Whether [routine] ended by [today].
bool routineEnded(Map<String, Object?> routine, String today) =>
    routine['until'] != null && '${routine['until']}'.compareTo(today) <= 0;

/// [child] (a field for [item]) with a bell that sets its reminder; the
/// schedule and the next date show below once there is one.
final class Remindable extends StatefulWidget {
  const Remindable({
    super.key,
    required this.item,
    required this.now,
    this.child,
  });
  final MeasureItem item;
  final DateTime now;

  /// Null for the bell alone (an app bar, a card's corner).
  final Widget? child;

  @override
  State<Remindable> createState() => _RemindableState();
}

final class _RemindableState extends State<Remindable> {
  int? _revision;
  Map<String, Object?>? routine;
  String? next;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final profile = ProfileScope.of(context);
    if (_revision == profile.revision) return;
    _revision = profile.revision;
    _load(profile, profile.revision);
  }

  Future<void> _load(ProfileClient p, int revision) async {
    final today = isoDate(widget.now);
    try {
      final mine = [
        for (final r in await p.call<List<Object?>>('routine list'))
          if (widget.item.remindedBy(r! as Map<String, Object?>))
            r as Map<String, Object?>,
      ];
      final active = mine.where((r) => !routineEnded(r, today)).firstOrNull;
      final found = active ?? mine.firstOrNull;
      String? date;
      if (active != null) {
        final all = await p.call<Map<String, Object?>>('routine next', {
          'date': today,
        });
        for (final r in all['routines']! as List) {
          if ((r as Map)['routineId'] == active['id']) {
            date = r['next'] as String?;
          }
        }
      }
      if (!mounted || revision != _revision) return;
      setState(() {
        routine = found;
        next = date;
      });
    } on BodyTmiException {
      // The bell stays as it was; opening it reports problems.
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = Fmt.of(context);
    final s = f.s;
    final r = routine;
    final on = r != null && !routineEnded(r, isoDate(widget.now));
    final text = on
        ? scheduleText(s, r['schedule']! as Map<String, Object?>)
        : null;
    final bell = IconButton(
      key: ValueKey('remind-${widget.item.key}'),
      tooltip: text ?? s.remindMe(widget.item.name),
      icon: Icon(
        on ? Icons.notifications_active : Icons.notifications_none,
        color: on ? Theme.of(context).colorScheme.primary : null,
      ),
      onPressed: () => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (_) =>
            ReminderSheet(item: widget.item, routine: r, now: widget.now),
      ),
    );
    final child = widget.child;
    if (child == null) return bell;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: child),
            Padding(padding: const EdgeInsets.only(top: 4), child: bell),
          ],
        ),
        if (text != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Muted(
              [
                text,
                if (next != null)
                  next == isoDate(widget.now)
                      ? s.dueNow
                      : s.nextOn(f.shortDate(next!)),
              ].join(' · '),
            ),
          ),
      ],
    );
  }
}

/// Opens one sheet for the measurements [routineIds] ask for (from a
/// notification, Today or Routines). Ones already logged, skipped or gone
/// are left out; nothing opens when none is left.
Future<void> showDueMeasurements(
  BuildContext context,
  Iterable<String> routineIds, {
  DateTime? clock,
}) async {
  final profile = ProfileScope.of(context);
  final s = S.of(context);
  final now = clock ?? DateTime.now();
  final today = await profile.call<Map<String, Object?>>('today show', {
    'date': isoDate(now),
  });
  final items = <(String, MeasureItem)>[];
  for (final r in today['routines']! as List) {
    final id = '${at(r, ['routine', 'id'])}';
    if (!routineIds.contains(id) || (r as Map)['status'] != 'not-logged') {
      continue;
    }
    final item = await MeasureItem.ofRoutine(
      profile,
      s,
      r['routine']! as Map<String, Object?>,
    );
    if (item != null) items.add((id, item));
  }
  if (items.isEmpty || !context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => DueMeasurementsSheet(items: items, now: now),
  );
}

/// Logs one or more due measurements at one time; each can be left empty
/// (it stays due) or skipped.
final class DueMeasurementsSheet extends StatefulWidget {
  const DueMeasurementsSheet({
    super.key,
    required this.items,
    required this.now,
  });

  /// Routine ID and what it asks for.
  final List<(String, MeasureItem)> items;
  final DateTime now;

  @override
  State<DueMeasurementsSheet> createState() => _DueMeasurementsSheetState();
}

final class _DueMeasurementsSheetState extends State<DueMeasurementsSheet> {
  late DateTime time = widget.now;
  late final open = [
    for (final (id, item) in widget.items)
      (id: id, item: item, input: MeasureInput(item.kind, item.unit)),
  ];
  late final _inputs = [for (final o in open) o.input];
  String? problem;
  bool busy = false;

  @override
  void dispose() {
    for (final i in _inputs) {
      i.dispose();
    }
    super.dispose();
  }

  Map<String, Object?> _observation(MeasureItem item, Object value) => {
    'id':
        '${[item.measure, ...item.attributes.values].join('-')}-${stamp(time)}'
        '-${DateTime.now().microsecondsSinceEpoch}',
    'measure': item.measure,
    // Height is a fact of the day, as in About you.
    if (item.measure == 'height')
      'date': isoDate(time)
    else
      'observedAt': isoInstant(time),
    'value': value,
    if (item.measure == 'body-fat' && item.attributes.isEmpty)
      'attributes': {'method': 'bio-impedance'}
    else if (item.attributes.isNotEmpty)
      'attributes': item.attributes,
  };

  Future<void> _save() async {
    final f = Fmt.of(context);
    final s = f.s;
    final values = [for (final o in open) o.input.read(f.locale)];
    if (values.any((v) => v.invalid)) {
      setState(() => problem = s.valueNotNumber);
      return;
    }
    if (values.every((v) => v.value == null)) {
      setState(() => problem = s.valueMissing);
      return;
    }
    final profile = ProfileScope.of(context);
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      busy = true;
      problem = null;
    });
    // One command per value: a value saved before a failure stays saved
    // and leaves the sheet, so saving again never repeats it.
    final saved = <String>{};
    try {
      for (final (i, o) in open.indexed) {
        final value = values[i].value;
        if (value == null) continue;
        await (o.item.measure == 'body-mass'
            ? profile.write<Object?>('mass record', {
                'measurement': {
                  'id': 'mass-${stamp(time)}',
                  'context': o.item.attributes['context'] ?? 'health',
                  'observedAt': isoInstant(time),
                  'mass': value,
                },
              })
            : profile.write<Object?>('observation record', {
                'observation': _observation(o.item, value),
              }));
        saved.add(o.id);
      }
      navigator.pop();
      messenger.showSnackBar(SnackBar(content: Text(s.valueSaved)));
    } on BodyTmiException catch (e) {
      if (!mounted) return;
      setState(() {
        busy = false;
        problem = e.message;
        open.removeWhere((o) => saved.contains(o.id));
      });
    }
  }

  Future<void> _skip(String id) async {
    final profile = ProfileScope.of(context);
    final navigator = Navigator.of(context);
    setState(() => busy = true);
    try {
      await skipRoutine(profile, id, widget.now);
      if (!mounted) return;
      setState(() {
        busy = false;
        open.removeWhere((o) => o.id == id);
      });
      if (open.isEmpty) navigator.pop();
    } on BodyTmiException catch (e) {
      if (!mounted) return;
      setState(() {
        busy = false;
        problem = e.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return EntrySheet(
      title: widget.items.length == 1
          ? widget.items.single.$2.reminderName(s)
          : s.dueMeasurements,
      action: s.save,
      onAction: busy ? null : _save,
      children: [
        TimeRow(
          label: s.time,
          value: time,
          onChanged: (t) => setState(() => time = t),
        ),
        const SizedBox(height: 8),
        for (final (i, o) in open.indexed) ...[
          o.input.field(
            key: ValueKey('due-${o.item.key}'),
            label: o.item.name,
            autofocus: i == 0,
            onChanged: () => setState(() {}),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              key: ValueKey('skip-${o.item.key}'),
              onPressed: busy ? null : () => _skip(o.id),
              child: Text(s.skipThisTime),
            ),
          ),
        ],
        if (problem != null) ProblemText(problem!),
      ],
    );
  }
}

/// Skips a due routine today: neutral, and an interval counts from today.
Future<void> skipRoutine(ProfileClient profile, String id, DateTime now) =>
    profile.write<Object?>('routine skip', {
      'routineId': id,
      'date': isoDate(now),
      'at': isoInstant(now),
    });
