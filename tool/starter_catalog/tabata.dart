import 'dsl.dart';

/// The high-intensity intermittent training of Tabata et al. (1996),
/// experiment 2: on a cycle ergometer, 20-second bouts at about 170% of
/// VO2max with 10 seconds of rest, to exhaustion, four days a week, plus one
/// day of 30 minutes at 70% of VO2max followed by four bouts.
Json tabata() {
  Json watts(Object n) => q(n, 'W');
  Json bike(String id, String power, int seconds_, {String? preset}) => {
    'id': id,
    'exercise': library('624'),
    'implementation': 'cycle-ergometer',
    'targets': {'duration': seconds(seconds_), 'power': choice(power)},
    'timing': {'metric': 'duration', 'confirmOnTarget': true},
    'progression': ?(preset == null ? null : presetRef(preset)),
  };
  Json warmUp() => effort('warm-up', 'warm-up', role: 'warmup');
  Json bouts(int count) =>
      repeat('bouts', count, effort('bout', 'bout'), rest: 10);
  return {
    'id': 'tabata-intermittent-training',
    'name': 'Tabata intermittent training',
    'source':
        'Tabata I, Nishimura K, Kouzaki M, Hirai Y, Ogita F, Miyachi M, '
        'Yamamoto K. "Effects of moderate-intensity endurance and '
        'high-intensity intermittent training on anaerobic capacity and '
        'VO2max." Medicine & Science in Sports & Exercise 28(10):1327–1330, '
        '1996 (experiment 2; protocol introduced by speed-skating coach '
        'Kouichi Irisawa).',
    'notes':
        'The training of the original study: six weeks, five days a week, '
        'on a cycle ergometer at 90 rpm. Four days a week: a 10-minute '
        'warm-up at about 50% of VO2max, then 20-second bouts at about 170% '
        'of VO2max with 10 seconds of rest between them, to exhaustion: the '
        'subjects aimed for seven or eight bouts, and a bout ended when '
        'cadence fell below 85 rpm. Skip the bouts you cannot do. Ten bouts '
        'are planned: completing all ten (more than nine) raises the bout '
        'power by 11 W, as in the study. One day a week: 30 minutes at 70% of '
        'VO2max, then four bouts that are not taken to exhaustion (at the bout power you set here; raise it by hand to follow the interval days). The study '
        'does not say which weekday that was. The subjects were young, '
        'physically active men tested in a laboratory; this is exhaustive '
        'work, not a beginner\'s session. Power percentages of VO2max need '
        'testing to set; without that, choose the power you can hold for '
        'seven or eight bouts.',
    'choices': [
      quantityChoice(
        'warm-up-power',
        'Warm-up power (about 50% of VO2max)',
        dimension: 'power',
        minimum: watts(1),
      ),
      quantityChoice(
        'bout-power',
        'Bout power (about 170% of VO2max)',
        dimension: 'power',
        minimum: watts(1),
        notes:
            'The study: the power that exhausted each subject in seven or '
            'eight bouts.',
      ),
      quantityChoice(
        'steady-power',
        'Steady power (about 70% of VO2max)',
        dimension: 'power',
        minimum: watts(1),
      ),
    ],
    'workouts': {
      'intermittent': {
        'name': 'Tabata intervals',
        'slots': [
          bike('warm-up', 'warm-up-power', 600),
          bike('bout', 'bout-power', 20, preset: 'bouts'),
        ],
        'plan': seq('workout', [warmUp(), bouts(10)]),
      },
      'steady': {
        'name': 'Tabata steady ride and four bouts',
        'slots': [
          bike('warm-up', 'warm-up-power', 600),
          bike('steady', 'steady-power', 1800),
          bike('bout', 'bout-power', 20),
        ],
        'plan': seq('workout', [
          warmUp(),
          effort('steady', 'steady'),
          bouts(4),
        ]),
      },
    },
    'program': {
      'name': 'Tabata intermittent training',
      'plan': {
        'id': 'weeks',
        'type': 'group',
        'label': 'Six weeks',
        'children': [
          for (var week = 1; week <= 6; week++)
            {
              'id': 'week-$week',
              'type': 'group',
              'label': 'Week $week',
              'children': [
                for (var day = 1; day <= 4; day++)
                  workoutDay(
                    'w${week}d$day',
                    'intermittent',
                    'Week $week, intervals $day',
                  ),
                workoutDay('w${week}d5', 'steady', 'Week $week, steady ride'),
              ],
            },
        ],
      },
    },
    'presets': {
      // All ten bouts held for their full 20 seconds: 11 W more.
      'bouts': {
        'name': 'Tabata bout power',
        'ruleType': 'threshold',
        'rule': {
          'metric': 'duration',
          'performance': {
            'direction': 'higher',
            'failureLimit': seconds(0),
            'advancementLimit': seconds(20),
          },
          'increments': {'power': watts(11)},
        },
      },
    },
  };
}
