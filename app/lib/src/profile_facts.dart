import 'package:bodytmi_core/bodytmi_core.dart';
import 'package:material_ui/material_ui.dart';

import 'format.dart';
import 'l10n/strings.dart';
import 'measure_reminder.dart';
import 'globe.dart';
import 'profile.dart';
import 'quick_entry.dart' show DecimalField, ProblemText;
import 'session.dart' show parseDecimal;
import 'widgets.dart';

/// Opens About you (from More).
Future<void> openProfileFacts(BuildContext context, {DateTime? clock}) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => ProfileFactsScreen(clock: clock)),
    );

final class _Facts {
  _Facts(this.revision, this.profile, this.height);
  final int revision;
  final Map<String, Object?> profile;

  /// The latest height observation (as listed), or null.
  final Map<String, Object?>? height;
}

/// Sex, birth date, height, step length and location: the facts formulas
/// such as Mifflin-St Jeor, the Navy body-fat estimate, BMI and daylight
/// use. Every fact is optional; what needs a missing one says so.
final class ProfileFactsScreen extends StatelessWidget {
  const ProfileFactsScreen({super.key, this.clock});
  final DateTime? clock;

  Future<_Facts> _load(ProfileClient p) async {
    final shown = await p.call<Map<String, Object?>?>('profile show');
    Map<String, Object?>? height;
    for (final row in await p.call<List<Object?>>('observation list', {
      'measure': 'height',
    })) {
      final r = row! as Map<String, Object?>;
      if (r['deleted'] != true) {
        height = r['observation'] as Map<String, Object?>;
      }
    }
    return _Facts(
      (shown?['revision'] as int?) ?? 0,
      (shown?['profile'] as Map<String, Object?>?) ?? {},
      height,
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(S.of(context).aboutYou)),
    body: ProfileLoader<_Facts>(
      load: _load,
      builder: (context, d) => _FactsForm(
        // A fresh form whenever the stored facts change.
        key: ValueKey(
          '${d.revision}/${d.height?['id']}/'
          '${d.height?['contentVersion']}',
        ),
        facts: d,
        today: clock ?? DateTime.now(),
      ),
    ),
  );
}

final class _FactsForm extends StatefulWidget {
  const _FactsForm({super.key, required this.facts, required this.today});
  final _Facts facts;
  final DateTime today;

  @override
  State<_FactsForm> createState() => _FactsFormState();
}

final class _FactsFormState extends State<_FactsForm> {
  Map<String, Object?> get _p => widget.facts.profile;
  late String? sex = _p['sex'] as String?;
  late String? birthDate = _p['birthDate'] as String?;
  late final height = TextEditingController(
    text: _fmt(at(widget.facts.height, ['value', 'value'])),
  );
  late final step = TextEditingController(
    text: _fmt(_stepCm(_p['stepLength'])),
  );
  late final latitude = TextEditingController(
    text: _fmt(at(_p, ['location', 'latitude'])),
  );
  late final longitude = TextEditingController(
    text: _fmt(at(_p, ['location', 'longitude'])),
  );
  late final zone = TextEditingController(
    text: '${at(_p, ['location', 'timeZone']) ?? ''}',
  );
  String? problem;
  bool busy = false;

  String _fmt(Object? v) {
    if (v == null) return '';
    final f = Fmt.of(context);
    final text = '$v';
    final decimals = text.contains('.') ? text.split('.').last.length : 0;
    return f.number(double.parse(text), digits: decimals, pad: true);
  }

  static Object? _stepCm(Object? q) {
    if (q is! Map) return null;
    final v = double.tryParse('${q['value']}');
    if (v == null) return null;
    return switch (q['unit']) {
      'cm' => q['value'],
      'm' => '${v * 100}',
      _ => null,
    };
  }

  @override
  void dispose() {
    for (final c in [height, step, latitude, longitude, zone]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickBirthDate() async {
    final initial = birthDate == null
        ? DateTime(widget.today.year - 35, 1, 1)
        : DateTime.parse(birthDate!);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(1900),
      lastDate: widget.today,
      initialEntryMode: DatePickerEntryMode.input,
      helpText: S.of(context).birthDate,
    );
    if (picked != null) setState(() => birthDate = isoDate(picked));
  }

  Future<void> _save() async {
    final locale = Fmt.of(context).locale;
    String? decimal(TextEditingController c) {
      final t = c.text.trim();
      return t.isEmpty ? null : parseDecimal(locale, t);
    }

    final h = decimal(height), s = decimal(step);
    final lat = decimal(latitude), lon = decimal(longitude);
    final tz = zone.text.trim();
    if ((height.text.trim().isNotEmpty && h == null) ||
        (step.text.trim().isNotEmpty && s == null)) {
      setState(() => problem = S.of(context).heightStepNumbers);
      return;
    }
    final anyPlace = lat != null || lon != null || tz.isNotEmpty;
    if (anyPlace && (lat == null || lon == null || tz.isEmpty)) {
      setState(() => problem = S.of(context).locationNeedsAll);
      return;
    }
    final profile = ProfileScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final saved = S.of(context).saved;
    setState(() {
      busy = true;
      problem = null;
    });
    try {
      await profile.write('profile set', {
        'profile': {
          'sex': ?sex,
          'birthDate': ?birthDate,
          if (s != null) 'stepLength': {'value': s, 'unit': 'cm'},
          if (anyPlace)
            'location': {'latitude': lat, 'longitude': lon, 'timeZone': tz},
        },
        'expectedRevision': widget.facts.revision,
      });
      final before = widget.facts.height;
      final beforeCm = before == null
          ? null
          : double.tryParse('${at(before, ['value', 'value'])}');
      if (h != null &&
          (beforeCm != double.parse(h) ||
              at(before, ['value', 'unit']) != 'cm')) {
        final id = 'height-${isoDate(widget.today)}';
        final observation = <String, Object?>{
          'id': id,
          'measure': 'height',
          'date': isoDate(widget.today),
          'value': {'value': h, 'unit': 'cm'},
        };
        if (before?['id'] == id) {
          await profile.write('observation update', {
            'observation': observation,
            'expectedVersion': before!['contentVersion'],
          });
        } else {
          await profile.write('observation record', {
            'observation': observation,
          });
        }
      }
      messenger.showSnackBar(SnackBar(content: Text(saved)));
    } on BodyTmiException catch (e) {
      if (mounted) setState(() => problem = e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = Fmt.of(context);
    final age = birthDate == null
        ? null
        : Profile.fromJson({'birthDate': birthDate})
              .ageOn(isoDate(widget.today));
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
      children: [
        Muted(S.of(context).aboutYouNote),
        SectionCard(
          title: S.of(context).sex,
          child: SegmentedButton<String>(
            segments: [
              ButtonSegment(value: 'female', label: Text(S.of(context).female)),
              ButtonSegment(value: 'male', label: Text(S.of(context).male)),
              ButtonSegment(value: '', label: Text(S.of(context).notGiven)),
            ],
            selected: {sex ?? ''},
            showSelectedIcon: false,
            onSelectionChanged: (v) =>
                setState(() => sex = v.single.isEmpty ? null : v.single),
          ),
        ),
        SectionCard(
          title: S.of(context).birthDate,
          trailing: birthDate == null
              ? null
              : TextButton(
                  onPressed: () => setState(() => birthDate = null),
                  child: Text(S.of(context).clear),
                ),
          child: OutlinedButton(
            onPressed: _pickBirthDate,
            child: Text(
              birthDate == null
                  ? S.of(context).chooseBirthDate
                  : '${f.fullDate(DateTime.parse(birthDate!))}'
                        '${age == null ? '' : S.of(context).ageYears(age)}',
            ),
          ),
        ),
        SectionCard(
          title: S.of(context).body,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Remindable(
                item: MeasureItem.height(S.of(context)),
                now: widget.today,
                child: DecimalField(
                  controller: height,
                  label: S.of(context).height,
                  suffix: 'cm',
                ),
              ),
              if (widget.facts.height?['date'] case final String d)
                Muted(
                  S.of(context).heightRecorded(f.fullDate(DateTime.parse(d))),
                ),
              const SizedBox(height: 8),
              DecimalField(
                controller: step,
                label: S.of(context).stepLengthOptional,
                suffix: 'cm',
              ),
            ],
          ),
        ),
        SectionCard(
          title: S.of(context).location,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Muted(S.of(context).locationHint),
              const SizedBox(height: 8),
              LocationFields(
                latitude: latitude,
                longitude: longitude,
                zone: zone,
              ),
            ],
          ),
        ),
        if (problem != null) ProblemText(problem!),
        const SizedBox(height: 8),
        FilledButton(
          onPressed: busy ? null : _save,
          child: Text(S.of(context).save),
        ),
      ],
    );
  }
}

/// Latitude, longitude and an IANA time zone picked from the embedded
/// zone database (type to search, e.g. "stockholm").
final class LocationFields extends StatefulWidget {
  const LocationFields({
    super.key,
    required this.latitude,
    required this.longitude,
    required this.zone,
  });
  final TextEditingController latitude, longitude, zone;

  @override
  State<LocationFields> createState() => _LocationFieldsState();
}

final class _LocationFieldsState extends State<LocationFields> {
  static final _zones = timeZoneNames();
  final _focus = FocusNode();

  Future<void> _pick() async {
    final f = Fmt.of(context);
    double? read(TextEditingController c) {
      final v = parseDecimal(f.locale, c.text.trim());
      return v == null ? null : double.tryParse(v);
    }

    final lat = read(widget.latitude), lon = read(widget.longitude);
    final picked = await pickOnGlobe(
      context,
      lat: lat != null && lon != null ? lat : null,
      lon: lat != null && lon != null ? lon : null,
    );
    if (picked == null || !mounted) return;
    // Four decimals are about 10 m, finer than the globe can be read.
    widget.latitude.text = f.number(picked.lat, digits: 4, pad: true);
    widget.longitude.text = f.number(picked.lon, digits: 4, pad: true);
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (c, label) in [
        (widget.latitude, S.of(context).latitude),
        (widget.longitude, S.of(context).longitude),
      ])
        TextField(
          controller: c,
          keyboardType: const TextInputType.numberWithOptions(
            decimal: true,
            signed: true,
          ),
          decoration: InputDecoration(labelText: label),
        ),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: _pick,
          icon: const Icon(Icons.public),
          label: Text(S.of(context).pickOnGlobe),
        ),
      ),
      RawAutocomplete<String>(
        textEditingController: widget.zone,
        focusNode: _focus,
        optionsBuilder: (value) {
          final q = value.text.trim().toLowerCase().replaceAll(' ', '_');
          if (q.isEmpty) return const [];
          return _zones.where((z) => z.toLowerCase().contains(q)).take(20);
        },
        fieldViewBuilder: (context, controller, focus, submit) => TextField(
          controller: controller,
          focusNode: focus,
          decoration: InputDecoration(
            labelText: S.of(context).timeZone,
            hintText: S.of(context).timeZoneHint,
          ),
        ),
        optionsViewBuilder: (context, select, options) => Align(
          alignment: Alignment.topLeft,
          child: Material(
            elevation: 4,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 240, maxWidth: 320),
              child: ListView(
                padding: EdgeInsets.zero,
                shrinkWrap: true,
                children: [
                  for (final o in options)
                    ListTile(
                      dense: true,
                      title: Text(o),
                      onTap: () => select(o),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    ],
  );
}
