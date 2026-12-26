import 'package:flutter/material.dart';

import '../../models/quest_event.dart';
import '../../state/app_state.dart';

const _tapeFields = [
  (key: 'neckCm', label: 'Neck'),
  (key: 'wristCm', label: 'Wrist'),
  (key: 'ankleCm', label: 'Ankle'),
  (key: 'shoulderCm', label: 'Shoulder girth'),
  (key: 'chestCm', label: 'Chest'),
  (key: 'waistCm', label: 'Narrowest waist'),
  (key: 'abdomenCm', label: 'Abdomen at navel'),
  (key: 'hipsCm', label: 'Fullest hips'),
  (key: 'leftUpperArmCm', label: 'LEFT upper arm'),
  (key: 'rightUpperArmCm', label: 'RIGHT upper arm'),
  (key: 'thighCm', label: 'Thigh 10cm above knee'),
  (key: 'calfCm', label: 'Calf'),
];

const _boneUnits = ['g/cm²', 'mg/cm²', 'T-score'];
const _profiles = ['neutral', 'female', 'male'];

QuestEvent? _latestMeasurement(AppState state) {
  QuestEvent? latest;
  for (final event in state.events) {
    if (event.section != QuestSection.body || event.type != 'measurement') {
      continue;
    }
    final stamp = '${event.date}${event.time}';
    if (latest == null ||
        stamp.compareTo('${latest.date}${latest.time}') >= 0) {
      latest = event;
    }
  }
  return latest;
}

Future<void> showMeasurementEditor(BuildContext context, AppState state) async {
  final latest = _latestMeasurement(state);
  String stored(String key) =>
      (latest?.metadata[key] as num?)?.toString() ?? '';
  final height = TextEditingController(text: stored('heightCm'));
  final weight = TextEditingController(text: stored('weightKg'));
  final fat = TextEditingController(text: stored('fatPercent'));
  final muscle = TextEditingController(text: stored('muscleMassKg'));
  final bone = TextEditingController(text: stored('boneDensity'));
  final notes = TextEditingController(text: latest?.details ?? '');
  final tape = {
    for (final field in _tapeFields)
      field.key: TextEditingController(text: stored(field.key)),
  };
  var boneUnit = latest?.metadata['boneDensityUnit']?.toString() ?? 'g/cm²';
  if (!_boneUnits.contains(boneUnit)) boneUnit = 'g/cm²';
  var profile = latest?.metadata['avatarProfile']?.toString() ?? 'neutral';
  if (!_profiles.contains(profile)) profile = 'neutral';
  final form = GlobalKey<FormState>();
  String? optionalNumber(String? value, {double min = 0, double max = 10000}) {
    if (value == null || value.trim().isEmpty) return null;
    final number = double.tryParse(value);
    return number == null || !number.isFinite || number < min || number > max
        ? 'Use a finite number from $min to $max'
        : null;
  }

  String? tapeNumber(String? value) {
    if (value == null || value.trim().isEmpty) return null;
    final number = double.tryParse(value);
    return number == null || !number.isFinite || number <= 0
        ? 'Enter a positive finite number (cm)'
        : null;
  }

  final saved = await showDialog<bool>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        title: const Text('Measured body progress'),
        content: Form(
          key: form,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Enter measurements only. AI estimates are stored separately.',
                ),
                TextFormField(
                  controller: height,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Height (cm)'),
                  validator: (value) {
                    final number = double.tryParse(value ?? '');
                    return number == null ||
                            !number.isFinite ||
                            number < 50 ||
                            number > 300
                        ? 'Enter 50–300 cm'
                        : null;
                  },
                ),
                TextFormField(
                  controller: weight,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Weight (kg)'),
                  validator: (value) {
                    final number = double.tryParse(value ?? '');
                    return number == null ||
                            !number.isFinite ||
                            number < 10 ||
                            number > 1000
                        ? 'Enter 10–1000 kg'
                        : null;
                  },
                ),
                const SizedBox(height: 12),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: SegmentedButton<String>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(
                        value: 'neutral',
                        label: Text('Measurements only'),
                      ),
                      ButtonSegment(value: 'female', label: Text('Female')),
                      ButtonSegment(value: 'male', label: Text('Male')),
                    ],
                    selected: {profile},
                    onSelectionChanged: (selection) =>
                        setDialogState(() => profile = selection.first),
                  ),
                ),
                ExpansionTile(
                  title: const Text('Tape measurements (cm) · optional'),
                  tilePadding: EdgeInsets.zero,
                  children: [
                    for (final field in _tapeFields)
                      TextFormField(
                        controller: tape[field.key],
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(labelText: field.label),
                        validator: tapeNumber,
                      ),
                  ],
                ),
                TextFormField(
                  controller: fat,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Measured body fat (%) · optional',
                  ),
                  validator: (value) => optionalNumber(value, max: 100),
                ),
                TextFormField(
                  controller: muscle,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Measured muscle mass (kg) · optional',
                  ),
                  validator: optionalNumber,
                ),
                TextFormField(
                  controller: bone,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Measured bone density · optional',
                  ),
                  validator: (value) => optionalNumber(
                    value,
                    min: boneUnit == 'T-score' ? -20 : 0,
                    max: boneUnit == 'T-score' ? 20 : 100,
                  ),
                ),
                DropdownButtonFormField<String>(
                  initialValue: boneUnit,
                  decoration: const InputDecoration(
                    labelText: 'Bone density unit',
                  ),
                  items: _boneUnits
                      .map(
                        (unit) =>
                            DropdownMenuItem(value: unit, child: Text(unit)),
                      )
                      .toList(),
                  onChanged: (value) =>
                      setDialogState(() => boneUnit = value ?? 'g/cm²'),
                ),
                TextFormField(
                  controller: notes,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Measurement method / notes',
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (form.currentState!.validate()) Navigator.pop(context, true);
            },
            child: const Text('Save measurement'),
          ),
        ],
      ),
    ),
  );
  final entered = (
    height: height.text.trim(),
    weight: weight.text.trim(),
    fat: fat.text.trim(),
    muscle: muscle.text.trim(),
    bone: bone.text.trim(),
    notes: notes.text.trim(),
    boneUnit: boneUnit,
    profile: profile,
    tape: {
      for (final field in _tapeFields) field.key: tape[field.key]!.text.trim(),
    },
  );
  if (saved != true) return;
  const managedKeys = {
    'heightCm',
    'weightKg',
    'fatPercent',
    'muscleMassKg',
    'boneDensity',
    'boneDensityUnit',
    'avatarProfile',
    'source',
    'neckCm',
    'wristCm',
    'ankleCm',
    'shoulderCm',
    'chestCm',
    'waistCm',
    'abdomenCm',
    'hipsCm',
    'leftUpperArmCm',
    'rightUpperArmCm',
    'thighCm',
    'calfCm',
  };
  await state.addEvent(
    QuestEvent(
      id: state.newId('measurement'),
      section: QuestSection.body,
      date: QuestEvent.isoDate(DateTime.now()),
      time: _nowTime(),
      title: 'Body measurements',
      details: entered.notes,
      type: 'measurement',
      metadata: {
        if (latest != null)
          for (final entry in latest.metadata.entries)
            if (!managedKeys.contains(entry.key)) entry.key: entry.value,
        'heightCm': double.parse(entered.height),
        'weightKg': double.parse(entered.weight),
        if (entered.fat.isNotEmpty) 'fatPercent': double.parse(entered.fat),
        if (entered.muscle.isNotEmpty)
          'muscleMassKg': double.parse(entered.muscle),
        if (entered.bone.isNotEmpty) 'boneDensity': double.parse(entered.bone),
        if (entered.bone.isNotEmpty) 'boneDensityUnit': entered.boneUnit,
        'avatarProfile': entered.profile,
        'source': 'measured',
        for (final field in _tapeFields)
          if (entered.tape[field.key]!.isNotEmpty)
            field.key: double.parse(entered.tape[field.key]!),
      },
    ),
  );
}

Future<void> showPainEditor(BuildContext context, AppState state) async {
  var region = 'joints';
  var category = 'joint';
  var severity = 3;
  final notes = TextEditingController();
  const regions = [
    'head',
    'neck',
    'chest',
    'heart',
    'lungs',
    'abdomen',
    'liver',
    'digestive',
    'kidneys',
    'bones',
    'joints',
    'left arm',
    'right arm',
    'left leg',
    'right leg',
  ];
  final saved = await showDialog<bool>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        title: const Text('Regional pain log'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: region,
                decoration: const InputDecoration(labelText: 'Region'),
                items: regions
                    .map(
                      (item) =>
                          DropdownMenuItem(value: item, child: Text(item)),
                    )
                    .toList(),
                onChanged: (value) => region = value ?? 'joints',
              ),
              DropdownButtonFormField<String>(
                initialValue: category,
                decoration: const InputDecoration(
                  labelText: 'Sensation category',
                ),
                items: const ['muscle', 'bone', 'joint']
                    .map(
                      (item) =>
                          DropdownMenuItem(value: item, child: Text(item)),
                    )
                    .toList(),
                onChanged: (value) => category = value ?? 'joint',
              ),
              const SizedBox(height: 16),
              Text('Severity $severity / 10'),
              Slider(
                value: severity.toDouble(),
                min: 1,
                max: 10,
                divisions: 9,
                onChanged: (value) =>
                    setDialogState(() => severity = value.round()),
              ),
              TextField(
                controller: notes,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'Notes'),
              ),
              const SizedBox(height: 8),
              const Text(
                'Severe, traumatic, or worsening pain needs qualified medical assessment.',
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Save pain log'),
          ),
        ],
      ),
    ),
  );
  if (saved != true) return;
  await state.addEvent(
    QuestEvent(
      id: state.newId('pain'),
      section: QuestSection.body,
      date: QuestEvent.isoDate(DateTime.now()),
      time: _nowTime(),
      title: '$region $category pain',
      details: notes.text.trim(),
      type: 'pain',
      metadata: {'region': region, 'category': category, 'severity': severity},
    ),
  );
}

Future<void> saveAiEstimate(
  BuildContext context,
  AppState state,
  Map<String, dynamic> initial,
  double heightCm,
  double weightKg,
) async {
  double value(String key) => (initial[key] as num?)?.toDouble() ?? 0;
  final fatMin = TextEditingController(text: '${value('fatMin')}');
  final fatMax = TextEditingController(text: '${value('fatMax')}');
  final muscleMin = TextEditingController(text: '${value('muscleMin')}');
  final muscleMax = TextEditingController(text: '${value('muscleMax')}');
  final uncertainty = TextEditingController(
    text:
        initial['uncertainty']?.toString() ??
        'Rough visual estimate only; not a measurement.',
  );
  final form = GlobalKey<FormState>();
  String? validate(String? text) {
    final number = double.tryParse(text ?? '');
    return number == null || number < 0 || number > 200 ? 'Enter 0–200' : null;
  }

  final saved = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Review rough AI estimate'),
      content: Form(
        key: form,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'AI ESTIMATE · NOT MEASURED. Edit or cancel. Bone density is never estimated.',
              ),
              TextFormField(
                controller: fatMin,
                decoration: const InputDecoration(
                  labelText: 'Fat range minimum (%)',
                ),
                validator: validate,
              ),
              TextFormField(
                controller: fatMax,
                decoration: const InputDecoration(
                  labelText: 'Fat range maximum (%)',
                ),
                validator: validate,
              ),
              TextFormField(
                controller: muscleMin,
                decoration: const InputDecoration(
                  labelText: 'Muscle range minimum (kg)',
                ),
                validator: validate,
              ),
              TextFormField(
                controller: muscleMax,
                decoration: const InputDecoration(
                  labelText: 'Muscle range maximum (kg)',
                ),
                validator: validate,
              ),
              TextFormField(
                controller: uncertainty,
                maxLines: 4,
                decoration: const InputDecoration(labelText: 'Uncertainty'),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            if (form.currentState!.validate()) Navigator.pop(context, true);
          },
          child: const Text('Save as estimate'),
        ),
      ],
    ),
  );
  if (saved != true) return;
  await state.addEvent(
    QuestEvent(
      id: state.newId('estimate'),
      section: QuestSection.body,
      date: QuestEvent.isoDate(DateTime.now()),
      time: _nowTime(),
      title: 'AI visual estimate',
      details: uncertainty.text.trim(),
      type: 'estimate',
      metadata: {
        'source': 'AI estimate · not measured',
        'heightCm': heightCm,
        'weightKg': weightKg,
        'fatMin': double.parse(fatMin.text),
        'fatMax': double.parse(fatMax.text),
        'muscleMin': double.parse(muscleMin.text),
        'muscleMax': double.parse(muscleMax.text),
        'uncertainty': uncertainty.text.trim(),
      },
    ),
  );
}

String _nowTime() =>
    '${DateTime.now().hour.toString().padLeft(2, '0')}:${DateTime.now().minute.toString().padLeft(2, '0')}';
