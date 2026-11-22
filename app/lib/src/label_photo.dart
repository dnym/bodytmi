import 'dart:io';

import 'package:bodytmi_core/bodytmi_core.dart' show BodyTmiException;
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import 'my_foods.dart' show FoodFormScreen;
import 'profile.dart';
import 'theme.dart';
import 'widgets.dart';

/// OCR lines `{text, box: [left, top, right, bottom]}` of a photo the user
/// takes or picks, or null when cancelled. Tests replace it.
Future<List<Map<String, Object?>>?> Function(BuildContext context)
readLabelPhoto = _readWithMlKit;

/// Takes or picks a photo and reads its text on the phone with ML Kit
/// (the bundled Latin-script model; nothing is sent anywhere). A photo
/// taken for this is deleted after reading.
Future<List<Map<String, Object?>>?> _readWithMlKit(BuildContext context) async {
  final source = await showModalBottomSheet<ImageSource>(
    context: context,
    builder: (sheet) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: const Text('Take a photo'),
            subtitle: const Text('of the nutrition table, straight on'),
            onTap: () => Navigator.pop(sheet, ImageSource.camera),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text('Choose a picture'),
            subtitle: const Text('a photo or screenshot you already have'),
            onTap: () => Navigator.pop(sheet, ImageSource.gallery),
          ),
        ],
      ),
    ),
  );
  if (source == null) return null;
  final picked = await ImagePicker().pickImage(source: source);
  if (picked == null) return null;
  final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
  try {
    final text = await recognizer.processImage(
      InputImage.fromFilePath(picked.path),
    );
    return [
      for (final block in text.blocks)
        for (final line in block.lines)
          {
            'text': line.text,
            'box': [
              line.boundingBox.left,
              line.boundingBox.top,
              line.boundingBox.right,
              line.boundingBox.bottom,
            ],
          },
    ];
  } finally {
    await recognizer.close();
    if (source == ImageSource.camera) {
      try {
        await File(picked.path).delete();
      } on FileSystemException {
        // Already gone.
      }
    }
  }
}

/// Reads a nutrition label from a photo and opens the result as a draft
/// food to name, check and save.
Future<void> foodFromLabelPhoto(
  BuildContext context,
  List<Map<String, Object?>> foods,
) async {
  final profile = ProfileScope.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context);
  try {
    final lines = await readLabelPhoto(context);
    if (lines == null) return;
    final reading = await profile.pure<Map<String, Object?>>(
      'food label-read',
      {'lines': lines},
    );
    if ((reading['nutrients']! as Map).isEmpty) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'No nutrition table found. Try a sharper photo, straight on, '
            'with only the table in view.',
          ),
        ),
      );
      return;
    }
    await navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => FoodFormScreen(
          foods: foods,
          draft: {
            'kind': 'base',
            'basis': reading['basis'] ?? '100g',
            'source': {'kind': 'label'},
            'nutrients': reading['nutrients'],
            if ((reading['valueTypes']! as Map).isNotEmpty)
              'valueTypes': reading['valueTypes'],
          },
          labelReading: reading,
        ),
      ),
    );
  } on BodyTmiException catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(e.message)));
  }
}

/// What a label photo gave: a reminder to check, the consistency checks
/// and what was not found.
final class LabelReadingCard extends StatelessWidget {
  const LabelReadingCard({super.key, required this.reading});
  final Map<String, Object?> reading;

  static const _names = {
    'energy': 'energy',
    'fat': 'fat',
    'saturated-fat': 'saturated fat',
    'carbohydrate': 'carbohydrate',
    'sugars': 'sugars',
    'fibre': 'fibre',
    'protein': 'protein',
    'salt': 'salt',
  };

  static const _checks = {
    'energy-units': 'kJ and kcal agree',
    'energy-macros': 'Energy matches fat, carbohydrate and protein',
    'saturated-fat-within-fat': 'Saturated fat within fat',
    'sugars-within-carbohydrate': 'Sugars within carbohydrate',
    'total-mass': 'Amounts add up to at most 100 g',
  };

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final checks = (reading['checks']! as List).cast<Map>();
    final missing = (reading['missing']! as List).cast<String>();
    final mismatch = checks.any((k) => k['status'] != 'ok');
    return SectionCard(
      title: 'Read from a photo',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            mismatch
                ? 'Some numbers do not fit together: a digit was probably '
                      'misread. Compare every value with the label.'
                : 'Compare every value with the label before saving; '
                      'the numbers fit together.',
          ),
          if (reading['basis'] == null)
            const Muted(
              'The photo did not show "per 100 g" or "per 100 ml"; '
              'choose which below.',
            ),
          const SizedBox(height: 6),
          for (final k in checks)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    k['status'] == 'ok'
                        ? Icons.check_circle_outline
                        : Icons.warning_amber_rounded,
                    size: 18,
                    color: k['status'] == 'ok'
                        ? Theme.of(context).colorScheme.primary
                        : c.warn,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${_checks[k['check']] ?? k['check']}'),
                        if (k['status'] != 'ok') Muted('${k['detail']}'),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          if (missing.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Muted(
                'Not found: ${missing.map((m) => _names[m] ?? m).join(', ')}. '
                'Fill in what the label gives; leave the rest blank.',
              ),
            ),
        ],
      ),
    );
  }
}
