import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../models/quest_event.dart';
import '../../services/ai_contract.dart';
import '../../state/app_state.dart';
import '../../theme.dart';
import '../../widgets/ai_consent.dart';

Future<bool> showSymptomEditor(
  BuildContext context,
  AppState state,
  AiClient ai,
  DateTime day, {
  QuestEvent? existing,
}) async {
  final title = TextEditingController(text: existing?.title ?? '');
  final details = TextEditingController(text: existing?.details ?? '');
  var region = existing?.metadata['region']?.toString() ?? 'head';
  var severity = (existing?.metadata['severity'] as num?)?.toInt() ?? 3;
  final photos = [...?existing?.imagePaths];
  final added = <String>[];
  final removed = <String>[];
  var describing = false;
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
    'skin',
    'other',
  ];
  final form = GlobalKey<FormState>();
  final saved = await showDialog<bool>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        title: Text(
          existing == null ? 'Track a symptom' : 'Check in on symptom',
        ),
        content: SizedBox(
          width: 520,
          child: Form(
            key: form,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: title,
                    decoration: const InputDecoration(labelText: 'Symptom'),
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Enter a symptom name'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: regions.contains(region) ? region : 'other',
                    decoration: const InputDecoration(labelText: 'Body region'),
                    items: regions
                        .map(
                          (item) =>
                              DropdownMenuItem(value: item, child: Text(item)),
                        )
                        .toList(),
                    onChanged: (value) => region = value ?? 'other',
                  ),
                  const SizedBox(height: 12),
                  Text('Severity: $severity / 10'),
                  Slider(
                    value: severity.toDouble(),
                    min: 1,
                    max: 10,
                    divisions: 9,
                    label: '$severity',
                    onChanged: (value) =>
                        setDialogState(() => severity = value.round()),
                  ),
                  TextFormField(
                    controller: details,
                    minLines: 3,
                    maxLines: 6,
                    decoration: const InputDecoration(
                      labelText: 'Notes, timing, triggers, and changes',
                      alignLabelWithHint: true,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () async {
                          final picked = await ImagePicker().pickImage(
                            source: ImageSource.gallery,
                            maxWidth: 2048,
                            imageQuality: 85,
                          );
                          if (picked == null) return;
                          final stored = await state.importPhoto(
                            picked.path,
                            prefix: 'symptom',
                          );
                          added.add(stored);
                          setDialogState(() => photos.add(stored));
                        },
                        icon: const Icon(Icons.add_a_photo_outlined),
                        label: const Text('Add photo'),
                      ),
                      OutlinedButton.icon(
                        onPressed: describing
                            ? null
                            : () async {
                                if (!await confirmAiAction(
                                  context,
                                  ai,
                                  action: 'symptom description',
                                  data:
                                      'Symptom name, body region, severity, current notes${photos.isEmpty ? '' : ', and the attached photo'}.',
                                )) {
                                  return;
                                }
                                setDialogState(() => describing = true);
                                try {
                                  final images = <AiImage>[];
                                  if (photos.isNotEmpty) {
                                    images.add(
                                      AiImage(
                                        await state.readPhoto(photos.last),
                                      ),
                                    );
                                  }
                                  final reply = await ai.complete(
                                    AiRequest(
                                      systemPrompt:
                                          'Help describe a symptom for a clinician. Use only supplied observations. '
                                          'Do not diagnose or speculate about causes. Mention uncertainty and urgent-care red flags briefly.',
                                      images: images,
                                      prompt:
                                          'Symptom: ${title.text}\nRegion: $region\nSeverity: $severity/10\nNotes: ${details.text}\n'
                                          'Write a concise, editable description. Do not add observations that were not supplied.',
                                    ),
                                  );
                                  details.text = reply.text;
                                  setDialogState(() {});
                                } catch (error) {
                                  if (context.mounted) {
                                    showAiError(context, error);
                                  }
                                } finally {
                                  setDialogState(() => describing = false);
                                }
                              },
                        icon: const Icon(Icons.auto_awesome_outlined),
                        label: Text(
                          describing ? 'Describing…' : 'AI description',
                        ),
                      ),
                    ],
                  ),
                  for (final photo in photos)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: SizedBox(
                        width: 48,
                        height: 48,
                        child: FutureBuilder(
                          future: state.readPhoto(photo),
                          builder: (context, snapshot) => snapshot.hasData
                              ? ClipRRect(
                                  borderRadius: BorderRadius.circular(8),
                                  child: Image.memory(
                                    snapshot.data!,
                                    fit: BoxFit.cover,
                                  ),
                                )
                              : const Icon(Icons.photo_outlined),
                        ),
                      ),
                      title: const Text('Encrypted symptom photo'),
                      trailing: IconButton(
                        tooltip: 'Remove photo',
                        onPressed: () => setDialogState(() {
                          photos.remove(photo);
                          removed.add(photo);
                        }),
                        icon: const Icon(Icons.delete_outline),
                      ),
                    ),
                  const SizedBox(height: 8),
                  const Text(
                    'Seek urgent medical care for severe, rapidly worsening, or alarming symptoms. This tracker does not diagnose.',
                    style: TextStyle(color: QuestColors.apricot, fontSize: 12),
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
            child: const Text('Save'),
          ),
        ],
      ),
    ),
  );
  if (saved != true) {
    for (final photo in added) {
      await state.deletePhoto(photo);
    }
    return false;
  }
  final checkIns = [...?existing?.metadata['checkIns'] as List?];
  if (existing != null) {
    checkIns.add({
      'date': QuestEvent.isoDate(DateTime.now()),
      'severity': severity,
      'notes': details.text.trim(),
    });
  }
  final event = QuestEvent(
    id: existing?.id ?? state.newId('symptom'),
    section: QuestSection.general,
    date: existing?.date ?? QuestEvent.isoDate(day),
    time:
        existing?.time ??
        '${DateTime.now().hour.toString().padLeft(2, '0')}:${DateTime.now().minute.toString().padLeft(2, '0')}',
    title: title.text.trim(),
    details: details.text.trim(),
    type: 'symptom',
    done: existing?.done ?? false,
    metadata: {
      ...?existing?.metadata,
      'region': region,
      'severity': severity,
      'resolved': existing?.metadata['resolved'] == true,
      'checkIns': checkIns,
    },
    imagePaths: photos,
  );
  if (existing == null) {
    await state.addEvent(event);
  } else {
    await state.updateEvent(event);
  }
  for (final photo in removed) {
    await state.deletePhoto(photo);
  }
  return true;
}
