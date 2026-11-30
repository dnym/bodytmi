import 'dsl.dart';

/// Couch to 5K: nine weeks, three sessions a week, of timed run/walk
/// intervals ending with a 30-minute run.
Json couchTo5k() {
  Json duration(int s) =>
      s >= 180 && s % 60 == 0 ? minutes(s ~/ 60) : seconds(s);
  var n = 0;
  Json part(String kind, int s) =>
      effort('${kind}-${++n}', kind, targets: {'duration': duration(s)});
  // A session: alternating run/walk durations, starting with a run, or a
  // repeated run/walk pattern.
  Json session(String name, List<int> parts, {int times = 1}) {
    n = 0;
    final children = [
      for (var i = 0; i < parts.length; i++)
        part(i.isEven ? 'run' : 'walk', parts[i]),
    ];
    return {
      'name': name,
      'slots': [
        {
          'id': 'run',
          'exercise': library('319'),
          'implementation': 'outdoor',
          'targets': {'duration': duration(parts.first)},
          'timing': {'metric': 'duration', 'confirmOnTarget': true},
        },
        if (parts.length > 1)
          {
            'id': 'walk',
            'exercise': library('1104'),
            'implementation': 'outdoor',
            'targets': {'duration': duration(parts[1])},
            'timing': {'metric': 'duration', 'confirmOnTarget': true},
          },
      ],
      'plan': times == 1
          ? (children.length == 1 ? children.single : seq('workout', children))
          : repeat('workout', times, seq('intervals', children)),
    };
  }

  final workouts = {
    'w1': session('C25K week 1', [60, 90], times: 8),
    'w2': session('C25K week 2', [90, 120], times: 6),
    'w3': session('C25K week 3', [90, 90, 180, 180], times: 2),
    'w4': session('C25K week 4', [180, 90, 300, 150, 180, 90, 300]),
    'w5d1': session('C25K week 5 day 1', [300, 180, 300, 180, 300]),
    'w5d2': session('C25K week 5 day 2', [480, 300, 480]),
    'w5d3': session('C25K week 5 day 3', [1200]),
    'w6d1': session('C25K week 6 day 1', [300, 180, 480, 180, 300]),
    'w6d2': session('C25K week 6 day 2', [600, 180, 600]),
    'w6d3': session('C25K week 6 day 3', [1500]),
    'w7': session('C25K week 7', [1500]),
    'w8': session('C25K week 8', [1680]),
    'w9': session('C25K week 9', [1800]),
  };
  String workoutFor(int week, int day) => switch (week) {
    5 || 6 => 'w${week}d$day',
    _ => 'w$week',
  };
  return {
    'id': 'couch-to-5k',
    'name': 'Couch to 5K',
    'source':
        'Couch to 5K (C25K), first published by Josh Clark in 1996; '
        'schedule as given by Runmore, "Couch to 5K" (runmoreapp.com).',
    'notes':
        'Nine weeks of three sessions a week that take you from walking to '
        'running 30 minutes without stopping. Sessions alternate running and '
        'walking; the running parts grow and the walking parts shrink. Leave '
        'a rest day between sessions. Pace does not matter at first: the aim '
        'is time spent running. The intervals end by themselves when their '
        'time is up. Start the run without looping: it ends after week 9. If '
        'a week felt too hard, or you missed sessions, repeat it (jump the '
        'run back to that week\'s first day).',
    'workouts': workouts,
    'program': {
      'name': 'Couch to 5K',
      'plan': {
        'id': 'weeks',
        'type': 'group',
        'label': 'Nine weeks',
        'children': [
          for (var week = 1; week <= 9; week++)
            {
              'id': 'week-$week',
              'type': 'group',
              'label': 'Week $week',
              'children': [
                for (var day = 1; day <= 3; day++)
                  workoutDay(
                    'w${week}d$day',
                    workoutFor(week, day),
                    'Week $week, day $day',
                  ),
              ],
            },
        ],
      },
    },
  };
}
