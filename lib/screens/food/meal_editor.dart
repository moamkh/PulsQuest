import 'package:flutter/material.dart';

import '../../models/quest_event.dart';
import '../../state/app_state.dart';

Future<bool> showMealEditor(
  BuildContext context,
  AppState state,
  DateTime day, {
  QuestEvent? existing,
  Map<String, dynamic>? initial,
}) async {
  final title = TextEditingController(
    text: existing?.title ?? initial?['title']?.toString() ?? '',
  );
  final details = TextEditingController(
    text: existing?.details ?? initial?['details']?.toString() ?? '',
  );
  final servings = TextEditingController(
    text: '${existing?.metadata['servings'] ?? initial?['servings'] ?? 1}',
  );
  final protein = TextEditingController(
    text: '${existing?.metadata['protein'] ?? initial?['protein'] ?? ''}',
  );
  final carbs = TextEditingController(
    text: '${existing?.metadata['carbs'] ?? initial?['carbs'] ?? ''}',
  );
  final fat = TextEditingController(
    text: '${existing?.metadata['fat'] ?? initial?['fat'] ?? ''}',
  );
  final kcal = TextEditingController(
    text: '${existing?.metadata['kcal'] ?? initial?['kcal'] ?? ''}',
  );
  var planned = existing?.type == 'plannedMeal' || initial?['planned'] == true;
  var time =
      existing?.time ??
      '${DateTime.now().hour.toString().padLeft(2, '0')}:${DateTime.now().minute.toString().padLeft(2, '0')}';
  final form = GlobalKey<FormState>();
  String? requiredNumber(String? value, {bool positive = false}) {
    final parsed = double.tryParse(value ?? '');
    if (parsed == null ||
        parsed < 0 ||
        (positive && parsed <= 0) ||
        parsed > 10000) {
      return positive ? 'Enter a positive number' : 'Enter 0–10000';
    }
    return null;
  }

  final saved = await showDialog<bool>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        title: Text(existing == null ? 'Review meal' : 'Edit meal'),
        content: Form(
          key: form,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: title,
                  decoration: const InputDecoration(labelText: 'Meal name'),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'Enter a meal name'
                      : null,
                ),
                TextFormField(
                  controller: details,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Ingredients / notes',
                  ),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Meal time'),
                  subtitle: Text(time),
                  trailing: const Icon(Icons.schedule),
                  onTap: () async {
                    final parts = time.split(':');
                    final picked = await showTimePicker(
                      context: context,
                      initialTime: TimeOfDay(
                        hour: int.parse(parts[0]),
                        minute: int.parse(parts[1]),
                      ),
                    );
                    if (picked != null) {
                      setDialogState(
                        () => time =
                            '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}',
                      );
                    }
                  },
                ),
                TextFormField(
                  controller: servings,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Servings consumed / planned',
                  ),
                  validator: (value) => requiredNumber(value, positive: true),
                ),
                const SizedBox(height: 8),
                const Text(
                  'MACROS PER SERVING',
                  style: TextStyle(fontWeight: FontWeight.w900),
                ),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: protein,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Protein g',
                        ),
                        validator: requiredNumber,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextFormField(
                        controller: carbs,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Carbs g'),
                        validator: requiredNumber,
                      ),
                    ),
                  ],
                ),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: fat,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Fat g'),
                        validator: requiredNumber,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextFormField(
                        controller: kcal,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'kcal'),
                        validator: requiredNumber,
                      ),
                    ),
                  ],
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Plan only · not consumed yet'),
                  subtitle: const Text(
                    'Planned meals never count toward daily totals until checked eaten.',
                  ),
                  value: planned,
                  onChanged: (value) => setDialogState(() => planned = value),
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
            child: const Text('Save meal'),
          ),
        ],
      ),
    ),
  );
  if (saved != true) return false;
  final event = QuestEvent(
    id: existing?.id ?? state.newId('meal'),
    section: QuestSection.food,
    date: existing?.date ?? QuestEvent.isoDate(day),
    time: time,
    title: title.text.trim(),
    details: details.text.trim(),
    type: planned ? 'plannedMeal' : 'meal',
    done: !planned,
    metadata: {
      'servings': double.parse(servings.text),
      'protein': double.parse(protein.text),
      'carbs': double.parse(carbs.text),
      'fat': double.parse(fat.text),
      'kcal': double.parse(kcal.text),
      'estimateSource': initial == null ? 'manual' : 'AI estimate · reviewed',
    },
  );
  if (existing == null) {
    await state.addEvent(event);
  } else {
    await state.updateEvent(event);
  }
  return true;
}
