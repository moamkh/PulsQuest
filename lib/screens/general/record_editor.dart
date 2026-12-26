import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/quest_event.dart';
import '../../state/app_state.dart';
import '../../theme.dart';

class LabResultDraft {
  LabResultDraft([Map<dynamic, dynamic>? source]) {
    analyte.text = source?['analyte']?.toString() ?? '';
    value.text = source?['value']?.toString() ?? '';
    units.text = source?['units']?.toString() ?? '';
    range.text = source?['referenceRange']?.toString() ?? '';
    flag = source?['flag']?.toString() ?? '';
    reviewed = source?['reviewed'] == true;
  }
  final analyte = TextEditingController();
  final value = TextEditingController();
  final units = TextEditingController();
  final range = TextEditingController();
  String flag = '';
  bool reviewed = false;

  Map<String, dynamic> toJson() => {
    'analyte': analyte.text.trim(),
    'value': value.text.trim(),
    'units': units.text.trim(),
    'referenceRange': range.text.trim(),
    'flag': flag,
    'reviewed': reviewed,
  };

  void dispose() {
    analyte.dispose();
    value.dispose();
    units.dispose();
    range.dispose();
  }
}

Future<bool> showRecordEditor(
  BuildContext context,
  AppState state,
  DateTime day, {
  QuestEvent? existing,
  Map<String, dynamic>? initial,
  List<String> importedPhotos = const [],
}) async {
  final title = TextEditingController(
    text: existing?.title ?? initial?['title']?.toString() ?? '',
  );
  final details = TextEditingController(text: existing?.details ?? '');
  var testType =
      existing?.metadata['testType']?.toString() ??
      initial?['testType']?.toString() ??
      'blood';
  const types = [
    'blood',
    'stool',
    'urine',
    'ultrasound',
    'other',
    'doctor visit',
    'note',
  ];
  if (!types.contains(testType)) testType = 'other';
  var date = existing?.localDate ?? DateTime(day.year, day.month, day.day);
  var time = existing?.time ?? '12:00';
  final sourceResults =
      existing?.metadata['results'] as List? ??
      initial?['results'] as List? ??
      const [];
  final results = sourceResults
      .map((item) => LabResultDraft(item as Map))
      .toList();
  final photos = [...?existing?.imagePaths, ...importedPhotos];
  final form = GlobalKey<FormState>();
  final saved = await showDialog<bool>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        title: Text(
          existing == null ? 'New health record' : 'Review & edit record',
        ),
        content: SizedBox(
          width: 560,
          child: Form(
            key: form,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: testType,
                    decoration: const InputDecoration(labelText: 'Record type'),
                    items: types
                        .map(
                          (type) =>
                              DropdownMenuItem(value: type, child: Text(type)),
                        )
                        .toList(),
                    onChanged: (value) => testType = value ?? 'other',
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: title,
                    decoration: const InputDecoration(labelText: 'Title'),
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Enter a title'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: details,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Dated notes / report details',
                    ),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: TextButton.icon(
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: context,
                              initialDate: date,
                              firstDate: DateTime(1900),
                              lastDate: DateTime(2200),
                            );
                            if (picked != null) {
                              setDialogState(() => date = picked);
                            }
                          },
                          icon: const Icon(Icons.today_outlined),
                          label: Text(DateFormat.yMd().format(date)),
                        ),
                      ),
                      Expanded(
                        child: TextButton.icon(
                          onPressed: () async {
                            final current = TimeOfDay(
                              hour: int.parse(time.split(':')[0]),
                              minute: int.parse(time.split(':')[1]),
                            );
                            final picked = await showTimePicker(
                              context: context,
                              initialTime: current,
                            );
                            if (picked != null) {
                              setDialogState(
                                () => time =
                                    '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}',
                              );
                            }
                          },
                          icon: const Icon(Icons.schedule),
                          label: Text(time),
                        ),
                      ),
                    ],
                  ),
                  if (photos.isNotEmpty)
                    SizedBox(
                      height: 92,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: photos
                            .map(
                              (photo) => InkWell(
                                onTap: () async {
                                  final bytes = await state.readPhoto(photo);
                                  if (!context.mounted) return;
                                  await showDialog<void>(
                                    context: context,
                                    builder: (context) => AlertDialog(
                                      title: const Text('Encrypted lab photo'),
                                      content: Image.memory(bytes),
                                      actions: [
                                        TextButton(
                                          onPressed: () =>
                                              Navigator.pop(context),
                                          child: const Text('Close'),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                                child: Padding(
                                  padding: const EdgeInsets.all(4),
                                  child: FutureBuilder(
                                    future: state.readPhoto(photo),
                                    builder: (context, snapshot) =>
                                        snapshot.hasData
                                        ? Image.memory(
                                            snapshot.data!,
                                            width: 80,
                                            height: 80,
                                            fit: BoxFit.cover,
                                          )
                                        : const SizedBox(
                                            width: 80,
                                            child: Center(
                                              child:
                                                  CircularProgressIndicator(),
                                            ),
                                          ),
                                  ),
                                ),
                              ),
                            )
                            .toList(),
                      ),
                    ),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'STRUCTURED RESULTS',
                          style: TextStyle(fontWeight: FontWeight.w900),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Add result',
                        onPressed: () =>
                            setDialogState(() => results.add(LabResultDraft())),
                        icon: const Icon(Icons.add_circle_outline),
                      ),
                    ],
                  ),
                  if (results.isEmpty &&
                      !const {'doctor visit', 'note'}.contains(testType))
                    const Text(
                      'Add each result separately so values, units, and report ranges stay comparable.',
                      style: TextStyle(color: QuestColors.muted),
                    ),
                  for (var index = 0; index < results.length; index++)
                    Container(
                      margin: const EdgeInsets.only(top: 12),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: QuestColors.raised,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Text(
                                'Result ${index + 1}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              const Spacer(),
                              IconButton(
                                tooltip: 'Remove result ${index + 1}',
                                onPressed: () => setDialogState(
                                  () => results.removeAt(index),
                                ),
                                icon: const Icon(Icons.remove_circle_outline),
                              ),
                            ],
                          ),
                          TextFormField(
                            controller: results[index].analyte,
                            decoration: const InputDecoration(
                              labelText: 'Analyte / finding',
                            ),
                            validator: (value) =>
                                value == null || value.trim().isEmpty
                                ? 'Enter an analyte or remove this result'
                                : null,
                          ),
                          Row(
                            children: [
                              Expanded(
                                child: TextFormField(
                                  controller: results[index].value,
                                  decoration: const InputDecoration(
                                    labelText: 'Value',
                                  ),
                                  validator: (value) =>
                                      value == null || value.trim().isEmpty
                                      ? 'Enter a value'
                                      : null,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: TextFormField(
                                  controller: results[index].units,
                                  decoration: const InputDecoration(
                                    labelText: 'Units',
                                  ),
                                ),
                              ),
                            ],
                          ),
                          TextFormField(
                            controller: results[index].range,
                            decoration: const InputDecoration(
                              labelText: 'Report reference range',
                            ),
                          ),
                          DropdownButtonFormField<String>(
                            initialValue: results[index].flag,
                            decoration: const InputDecoration(
                              labelText: 'Report flag / your review',
                            ),
                            items:
                                const [
                                      '',
                                      'normal',
                                      'high',
                                      'low',
                                      'abnormal',
                                      'borderline',
                                    ]
                                    .map(
                                      (flag) => DropdownMenuItem(
                                        value: flag,
                                        child: Text(
                                          flag.isEmpty ? 'Not marked' : flag,
                                        ),
                                      ),
                                    )
                                    .toList(),
                            onChanged: (value) =>
                                results[index].flag = value ?? '',
                          ),
                          CheckboxListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text(
                              'I reviewed this flag against the report',
                            ),
                            value: results[index].reviewed,
                            onChanged: (value) => setDialogState(
                              () => results[index].reviewed = value ?? false,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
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
            child: const Text('Reviewed · save'),
          ),
        ],
      ),
    ),
  );
  if (saved != true) return false;
  final event = QuestEvent(
    id: existing?.id ?? state.newId('record'),
    section: QuestSection.general,
    date: QuestEvent.isoDate(date),
    time: time,
    title: title.text.trim(),
    details: details.text.trim(),
    type: const {'doctor visit', 'note'}.contains(testType)
        ? testType.replaceAll(' ', '')
        : 'lab',
    done: existing?.done ?? false,
    metadata: {
      ...?existing?.metadata,
      'testType': testType,
      'results': results.map((result) => result.toJson()).toList(),
    },
    imagePaths: existing == null
        ? importedPhotos
        : [...existing.imagePaths, ...importedPhotos],
  );
  if (existing == null) {
    await state.addEvent(event);
  } else {
    await state.updateEvent(event);
  }
  return true;
}
