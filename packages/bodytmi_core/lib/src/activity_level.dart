import 'errors.dart';

/// The NIDDK Body Weight Planner's physical-activity-level estimate: one of
/// four work/school levels and one of five leisure levels give a PAL from
/// 1.4 to 2.3. Names, descriptions and the lookup table are copied from the
/// planner's source (https://www.niddk.nih.gov/bwp, files
/// constants/constants.js and controllers/palDialogController.js), read
/// 2026-11-22. The planner states that typical values range from 1.4
/// (sedentary) to 2.5 (very active).
const bwpActivityPolicy = 'niddk-bwp-activity-level/1';

/// Work or school: id → (name, description).
const bwpWorkLevels = {
  'very-light': (
    'Very light',
    'Sitting at the computer most of the day, or sitting at a desk.',
  ),
  'light': (
    'Light',
    'Light industrial work, sales or office work that comprises light '
        'activities.',
  ),
  'moderate': (
    'Moderate',
    'Cleaning, kitchen staff, or delivering mail on foot or by bicycle.',
  ),
  'heavy': ('Heavy', 'Heavy industrial work, construction work or farming.'),
};

/// Leisure time: id → (name, description).
const bwpLeisureLevels = {
  'very-light': ('Very light', 'Almost no activity at all.'),
  'light': (
    'Light',
    'Walking, non-strenuous cycling or gardening approximately once a week.',
  ),
  'moderate': (
    'Moderate',
    'Regular activity at least once a week, e.g., walking, bicycling '
        '(including to work) or gardening.',
  ),
  'active': (
    'Active',
    'Regular activities more than once a week, e.g., intense walking, '
        'bicycling or sports.',
  ),
  'very-active': ('Very active', 'Strenuous activities several times a week.'),
};

/// PAL by leisure level, then work level (very light, light, moderate,
/// heavy). Decimal strings, exactly as the planner assigns them.
const _bwpTable = {
  'very-light': ['1.4', '1.5', '1.6', '1.7'],
  'light': ['1.5', '1.6', '1.7', '1.8'],
  'moderate': ['1.6', '1.7', '1.8', '1.9'],
  'active': ['1.7', '1.8', '1.9', '2.1'],
  'very-active': ['1.9', '2.0', '2.2', '2.3'],
};

/// The planner's PAL for [work] and [leisure] level ids.
String bwpActivityLevel({required String work, required String leisure}) {
  final w = bwpWorkLevels.keys.toList().indexOf(work);
  if (w < 0) invalid('work is one of ${bwpWorkLevels.keys.join(', ')}.');
  final row = _bwpTable[leisure];
  if (row == null)
    invalid('leisure is one of ${bwpLeisureLevels.keys.join(', ')}.');
  return row[w];
}

/// The estimate with its inputs, descriptions and policy, as JSON.
Map<String, Object?> describeBwpActivityLevel({
  required String work,
  required String leisure,
}) {
  final pal = bwpActivityLevel(work: work, leisure: leisure);
  return {
    'policy': bwpActivityPolicy,
    'pal': pal,
    'work': {
      'level': work,
      'name': bwpWorkLevels[work]!.$1,
      'description': bwpWorkLevels[work]!.$2,
    },
    'leisure': {
      'level': leisure,
      'name': bwpLeisureLevels[leisure]!.$1,
      'description': bwpLeisureLevels[leisure]!.$2,
    },
    'source': 'NIDDK Body Weight Planner, https://www.niddk.nih.gov/bwp',
  };
}
