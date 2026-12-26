import 'package:flutter/material.dart';

import '../../models/quest_event.dart';
import '../../state/app_state.dart';

Future<void> showWorkoutEditor(
  BuildContext context,
  AppState state,
  DateTime day, {
  QuestEvent? existing,
}) async {
  final title = TextEditingController(
    text: existing?.title ?? 'Strength workout',
  );
  final details = TextEditingController(text: existing?.details ?? '');
  final initialTodos = existing?.metadata['todos'] as List? ?? const [];
  final exercises = TextEditingController(
    text: initialTodos.map((item) => item['label']).join('\n'),
  );
  var time = _parseTime(existing?.time ?? '18:00');
  final form = GlobalKey<FormState>();
  final saved = await showDialog<bool>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        title: Text(existing == null ? 'New workout' : 'Edit workout'),
        content: Form(
          key: form,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: title,
                  autofocus: existing == null,
                  decoration: const InputDecoration(labelText: 'Workout title'),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'Enter a title'
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: details,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'Notes'),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: exercises,
                  maxLines: 6,
                  decoration: const InputDecoration(
                    labelText: 'Exercises · one per line',
                    hintText: 'Squat · 4 sets × 8 reps\nRow · 3 sets × 10 reps',
                  ),
                ),
                const SizedBox(height: 12),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Start time'),
                  subtitle: Text(time.format(context)),
                  trailing: const Icon(Icons.schedule),
                  onTap: () async {
                    final picked = await showTimePicker(
                      context: context,
                      initialTime: time,
                    );
                    if (picked != null) setDialogState(() => time = picked);
                  },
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
            child: const Text('Save'),
          ),
        ],
      ),
    ),
  );
  if (saved != true) return;
  final labels = exercises.text
      .split('\n')
      .map((line) => line.trim())
      .where((line) => line.isNotEmpty)
      .toList();
  final todos = <Map<String, dynamic>>[];
  for (var index = 0; index < labels.length; index++) {
    final old = initialTodos
        .whereType<Map>()
        .where((item) => item['label'] == labels[index])
        .firstOrNull;
    todos.add({
      'id': old?['id'] ?? 'exercise-$index',
      'label': labels[index],
      'done': old?['done'] == true,
    });
  }
  final event = QuestEvent(
    id: existing?.id ?? state.newId('workout'),
    section: QuestSection.body,
    date: existing?.date ?? QuestEvent.isoDate(day),
    time: _timeString(time),
    title: title.text.trim(),
    details: details.text.trim(),
    type: 'workout',
    done: existing?.done ?? false,
    metadata: {...?existing?.metadata, 'todos': todos},
    imagePaths: existing?.imagePaths ?? const [],
  );
  if (existing == null) {
    await state.addEvent(event);
  } else {
    await state.updateEvent(event);
  }
}

Future<void> showCardioEditor(
  BuildContext context,
  AppState state,
  DateTime day, {
  QuestEvent? existing,
}) async {
  var activity =
      existing?.metadata['activity']?.toString() ??
      existing?.title.toLowerCase() ??
      'walking';
  final activities = [
    'walking',
    'swimming',
    'cycling',
    if (!const {'walking', 'swimming', 'cycling'}.contains(activity)) activity,
  ];
  final minutes = TextEditingController(
    text: '${existing?.metadata['minutes'] ?? 30}',
  );
  final details = TextEditingController(text: existing?.details ?? '');
  var time = _parseTime(existing?.time ?? '07:30');
  final form = GlobalKey<FormState>();
  final saved = await showDialog<bool>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        title: Text(existing == null ? 'Log cardio' : 'Edit cardio'),
        content: Form(
          key: form,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: activity,
                  decoration: const InputDecoration(labelText: 'Activity'),
                  items: activities
                      .map(
                        (item) => DropdownMenuItem(
                          value: item,
                          child: Text(
                            '${item[0].toUpperCase()}${item.substring(1)}',
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (value) => activity = value ?? 'walking',
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: minutes,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Duration (minutes)',
                  ),
                  validator: (value) {
                    final parsed = int.tryParse(value ?? '');
                    return parsed == null || parsed < 1 || parsed > 1440
                        ? 'Enter 1–1440 minutes'
                        : null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: details,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Route, pace, or notes',
                  ),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Start time'),
                  subtitle: Text(time.format(context)),
                  trailing: const Icon(Icons.schedule),
                  onTap: () async {
                    final picked = await showTimePicker(
                      context: context,
                      initialTime: time,
                    );
                    if (picked != null) setDialogState(() => time = picked);
                  },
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
            child: const Text('Save'),
          ),
        ],
      ),
    ),
  );
  if (saved != true) return;
  final event = QuestEvent(
    id: existing?.id ?? state.newId('cardio'),
    section: QuestSection.body,
    date: existing?.date ?? QuestEvent.isoDate(day),
    time: _timeString(time),
    title: '${activity[0].toUpperCase()}${activity.substring(1)}',
    details: details.text.trim(),
    type: 'cardio',
    done: existing?.done ?? false,
    metadata: {
      ...?existing?.metadata,
      'activity': activity,
      'minutes': int.parse(minutes.text),
    },
    imagePaths: existing?.imagePaths ?? const [],
  );
  if (existing == null) {
    await state.addEvent(event);
  } else {
    await state.updateEvent(event);
  }
}

TimeOfDay _parseTime(String value) {
  final parts = value.split(':');
  return TimeOfDay(
    hour: int.tryParse(parts.first) ?? 12,
    minute: parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0,
  );
}

String _timeString(TimeOfDay value) =>
    '${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';
