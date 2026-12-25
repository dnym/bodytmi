import 'dart:convert';

import 'language.dart';

import 'dart:io';

import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flutter/painting.dart' show Color;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:bodytmi_core/bodytmi_core.dart' show timeZone;
import 'package:timezone/timezone.dart' as tz;

import 'format.dart';
import 'profile.dart';

/// Shows reminders at given instants; tests use a fake.
abstract interface class Notifier {
  /// Asks to post notifications; true when allowed.
  Future<bool> permit();
  Future<void> cancelAll();

  /// [payload] comes back through [tappedReminder] when it is tapped.
  Future<void> schedule(
    int id,
    DateTime at,
    String title,
    String body, {
    String? payload,
  });
}

/// A day timer's notification: at a change, naming what starts and (with
/// [until]) counting down to its end. [sound] is a built-in bell or none.
typedef Chime = ({
  DateTime at,
  String title,
  String body,
  String sound,
  DateTime? until,
});

/// Sets day timer notifications at exact times; tests use a fake.
abstract interface class Chimer {
  /// Replaces every chime set before. One that is not in the future shows
  /// at once.
  Future<void> replaceChimes(List<Chime> chimes);
}

/// The payload of a day timer notification.
const dayTimerPayload = '{"dayTimer":true}';

/// The payload of a tapped reminder, until the app has opened it.
final tappedReminder = ValueNotifier<String?>(null);

/// The payload of a reminder for due measurements, and back.
String measurementsPayload(Iterable<String> routineIds) =>
    jsonEncode({'measurements': routineIds.toList()});
List<String> measurementsOf(String payload) {
  try {
    final j = jsonDecode(payload);
    return [
      if (j case {'measurements': final List<Object?> ids})
        for (final id in ids) '$id',
    ];
  } on FormatException {
    return const [];
  }
}

/// Local notifications scheduled on the phone (no push service). Times are
/// absolute instants, computed again whenever the app opens or a routine
/// changes, so time zone and daylight-saving changes need no zone rules
/// here. Secure lock screens hide the content (private visibility).
final class LocalNotifier implements Notifier, Chimer {
  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  Future<void> _init() async {
    if (_ready) return;
    // The app's one time zone database; loading the package's smaller one
    // here would replace it and lose names such as Europe/Stockholm.
    timeZone('UTC');
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@drawable/ic_notification'),
      ),
      onDidReceiveNotificationResponse: (r) => tappedReminder.value = r.payload,
    );
    _ready = true;
  }

  /// Starts forwarding taps, with the one that started the app, if any.
  Future<void> listen() async {
    await _init();
    final launch = await _plugin.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp ?? false) {
      tappedReminder.value = launch!.notificationResponse?.payload;
    }
  }

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  @override
  Future<bool> permit() async {
    await _init();
    return await _android?.requestNotificationsPermission() ?? false;
  }

  @override
  Future<void> cancelAll() async {
    await _init();
    await _cancel((id) => id < _firstChime);
  }

  /// Chimes use their own numbers, so refreshing the reminders leaves a
  /// running day timer alone, and the other way round.
  static const _firstChime = 100000;

  /// Android allows about 500 alarms; the rest are set when the app is
  /// next open.
  static const _mostChimes = 200;

  Future<void> _cancel(bool Function(int id) mine) async {
    final ids = {
      for (final p in await _plugin.pendingNotificationRequests()) p.id,
      for (final a in await _plugin.getActiveNotifications()) ?a.id,
    };
    for (final id in ids) {
      if (mine(id)) await _plugin.cancel(id: id);
    }
  }

  @override
  Future<void> replaceChimes(List<Chime> chimes) async {
    if (!Platform.isAndroid) return;
    await _init();
    await _cancel((id) => id >= _firstChime);
    final exact = await _android?.canScheduleExactNotifications() ?? false;
    final now = DateTime.now();
    for (final (i, c) in chimes.take(_mostChimes).indexed) {
      final details = _chimeDetails(c, now);
      if (!c.at.isAfter(now)) {
        await _plugin.show(
          id: _firstChime + i,
          title: c.title,
          body: c.body,
          payload: dayTimerPayload,
          notificationDetails: details,
        );
        continue;
      }
      await _plugin.zonedSchedule(
        id: _firstChime + i,
        title: c.title,
        body: c.body,
        payload: dayTimerPayload,
        scheduledDate: tz.TZDateTime.from(c.at.toUtc(), tz.UTC),
        notificationDetails: details,
        androidScheduleMode: exact
            ? AndroidScheduleMode.exactAllowWhileIdle
            : AndroidScheduleMode.inexactAllowWhileIdle,
      );
    }
  }

  static NotificationDetails _chimeDetails(Chime c, DateTime now) {
    final s = currentStrings();
    final silent = c.sound == 'none';
    final shownAt = c.at.isAfter(now) ? c.at : now;
    return NotificationDetails(
      android: AndroidNotificationDetails(
        // Android fixes a channel's sound once made: one channel per bell.
        'day-timer-${c.sound}',
        silent
            ? s.dayTimerSilentChannel
            : s.dayTimerChannel(s.soundName(c.sound)),
        icon: '@drawable/ic_notification',
        color: const Color(0xFF2F7D5B),
        visibility: NotificationVisibility.private,
        importance: silent ? Importance.low : Importance.high,
        priority: silent ? Priority.low : Priority.high,
        playSound: !silent,
        enableVibration: !silent,
        sound: silent ? null : RawResourceAndroidNotificationSound(c.sound),
        when: c.until?.millisecondsSinceEpoch,
        usesChronometer: c.until != null,
        chronometerCountDown: c.until != null,
        // Each gives way to the next one.
        timeoutAfter: c.until?.difference(shownAt).inMilliseconds,
      ),
    );
  }

  @override
  Future<void> schedule(
    int id,
    DateTime at,
    String title,
    String body, {
    String? payload,
  }) async {
    await _init();
    await _plugin.zonedSchedule(
      id: id,
      title: title,
      body: body,
      payload: payload,
      scheduledDate: tz.TZDateTime.from(at.toUtc(), tz.UTC),
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          'routines',
          currentStrings().reminderChannel,
          channelDescription: currentStrings().reminderChannelDescription,
          // The white status-bar glyph, tinted with the app's accent.
          icon: '@drawable/ic_notification',
          color: const Color(0xFF2F7D5B),
          // Secure lock screens hide the routine name.
          visibility: NotificationVisibility.private,
        ),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    );
  }
}

/// The notifier the app uses; tests replace it.
Notifier notifier = LocalNotifier();

/// Sets day timer chimes; tests replace it.
Chimer chimer = LocalNotifier();

/// Whether reminders are on for this profile (a small file beside it, so
/// the setting stays on this phone).
final class ReminderSettings {
  static File _file(String profilePath) => File('$profilePath.reminders.json');

  // Synchronous: a few bytes, read before the switch can show its state.
  static Future<bool> enabled(String profilePath) async {
    try {
      final j = jsonDecode(_file(profilePath).readAsStringSync());
      return j is Map && j['enabled'] == true;
    } on Object {
      return false;
    }
  }

  static Future<void> setEnabled(String profilePath, bool on) async =>
      _file(profilePath).writeAsStringSync(
        jsonEncode({'schemaVersion': 1, 'enabled': on}),
        flush: true,
      );
}

/// Schedules a reminder for each routine due in the next [days] days that
/// is not done yet and still ahead, at its due time from `today show` (a
/// clock time, or relative to sleep or the sun), and for routines
/// next due later than that, their next date. Measurements due at
/// the same time share one reminder. Clears all reminders when they are
/// off. Returns how many were scheduled within [days].
Future<int> rescheduleReminders(
  ProfileClient profile, {
  DateTime? now,
  int days = 7,
  Notifier? using,
}) {
  // One at a time: two runs together could leave each other's reminders.
  final run = _lastRun.then(
    (_) => _reschedule(profile, now ?? DateTime.now(), days, using ?? notifier),
  );
  _lastRun = run.then((_) {}, onError: (_) {});
  return run;
}

Future<void> _lastRun = Future.value();

Future<int> _reschedule(
  ProfileClient profile,
  DateTime clock,
  int days,
  Notifier n,
) async {
  if (!await ReminderSettings.enabled(profile.path)) {
    await n.cancelAll();
    return 0;
  }
  final s = currentStrings();
  final planned =
      <({DateTime at, String title, String body, String? payload})>[];
  Future<void> plan(DateTime date, [Set<String>? only]) async {
    final today = await profile.call<Map<String, Object?>>('today show', {
      'date': isoDate(date),
    });
    final measurements = <DateTime, List<(String, String)>>{};
    for (final r in (today['routines'] as List?) ?? const []) {
      final row = r as Map;
      final id = '${at(row, ['routine', 'id'])}';
      if (row['status'] != 'not-logged') continue;
      if (only != null && !only.contains(id)) continue;
      final due = at(row, ['due', 'clock']);
      if (due is! String || due.length != 5) continue;
      // A bedtime past midnight belongs to the evening before.
      final when = _on(date, due, at(row, ['due', 'dayOffset']) as int? ?? 0);
      if (!when.isAfter(clock)) continue;
      final name = '${at(row, ['routine', 'name']) ?? s.routine}';
      if (at(row, ['routine', 'action', 'kind']) == 'observation') {
        (measurements[when] ??= []).add((id, name));
      } else {
        planned.add((
          at: when,
          title: name,
          body: s.reminderDue(due),
          payload: null,
        ));
      }
    }
    for (final MapEntry(key: time, value: items) in measurements.entries) {
      planned.add((
        at: time,
        title: items.length == 1 ? items.single.$2 : s.dueMeasurements,
        body: items.length == 1
            ? s.reminderDue(_clockText(time))
            : items.map((i) => i.$2).join(', '),
        payload: measurementsPayload(items.map((i) => i.$1)),
      ));
    }
  }

  // From yesterday: its bedtime reminder may come after midnight.
  for (var d = -1; d < days; d++) {
    await plan(DateTime(clock.year, clock.month, clock.day + d));
  }
  final soon = planned.length;
  // Every few weeks or months: the next one is set now, so it comes even
  // when the app is not opened before then.
  final horizon = isoDate(DateTime(clock.year, clock.month, clock.day + days));
  final later = <String, Set<String>>{};
  final next = await profile.call<Map<String, Object?>>('routine next', {
    'date': isoDate(clock),
  });
  for (final r in next['routines']! as List) {
    final date = (r as Map)['next'];
    if (date is String && date.compareTo(horizon) >= 0) {
      (later[date] ??= {}).add('${r['routineId']}');
    }
  }
  for (final MapEntry(key: date, value: ids) in later.entries) {
    await plan(DateTime.parse(date), ids);
  }
  // Read first, replace after: a profile that locks meanwhile keeps the
  // reminders it had.
  await n.cancelAll();
  for (final (id, p) in planned.indexed) {
    await n.schedule(id, p.at, p.title, p.body, payload: p.payload);
  }
  return soon;
}

DateTime _on(DateTime date, String clock, int dayOffset) => DateTime(
  date.year,
  date.month,
  date.day + dayOffset,
  int.parse(clock.substring(0, 2)),
  int.parse(clock.substring(3)),
);

String _clockText(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}:'
    '${t.minute.toString().padLeft(2, '0')}';

/// Whether [command] can make a routine due, done or skipped.
bool movesReminders(String? command) => const {
  'mass',
  'observation',
  'routine',
  'activity',
  'practice',
  'sleep',
  'profile',
}.contains(command?.split(' ').first);

/// [rescheduleReminders] for app start and routine changes: Android only,
/// and quiet on failure.
Future<void> refreshRemindersQuietly(ProfileClient profile) async {
  if (!Platform.isAndroid) return;
  try {
    await rescheduleReminders(profile);
  } on Object {
    // The Routines screen reports problems when reminders are switched on.
  }
}
