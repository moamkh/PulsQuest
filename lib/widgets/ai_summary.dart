import 'dart:convert';

import 'package:flutter/material.dart';

import '../models/quest_event.dart';
import '../services/ai_contract.dart';
import '../services/ai_service.dart';
import 'ai_consent.dart';

Map<String, dynamic> summaryRecord(QuestEvent event) {
  const allowed = {
    'testType',
    'results',
    'region',
    'severity',
    'resolved',
    'resolvedAt',
    'checkIns',
    'week',
    'minutes',
    'activity',
    'todos',
    'heightCm',
    'weightKg',
    'fatPercent',
    'muscleMassKg',
    'boneDensity',
    'boneDensityUnit',
    'fatMin',
    'fatMax',
    'muscleMin',
    'muscleMax',
    'uncertainty',
    'category',
    'servings',
    'protein',
    'carbs',
    'fat',
    'kcal',
    'estimateSource',
    'angle',
  };
  final metadata = <String, dynamic>{
    for (final entry in event.metadata.entries)
      if (allowed.contains(entry.key)) entry.key: entry.value,
  };
  if (metadata['results'] is List) {
    metadata['results'] = (metadata['results'] as List)
        .whereType<Map>()
        .map(
          (result) => {
            for (final key in [
              'analyte',
              'value',
              'units',
              'referenceRange',
              'flag',
              'reviewed',
            ])
              if (result.containsKey(key)) key: result[key],
          },
        )
        .toList();
  }
  if (metadata['todos'] is List) {
    metadata['todos'] = (metadata['todos'] as List)
        .whereType<Map>()
        .map((todo) => {'label': todo['label'], 'done': todo['done']})
        .toList();
  }
  if (metadata['checkIns'] is List) {
    metadata['checkIns'] = (metadata['checkIns'] as List)
        .whereType<Map>()
        .map(
          (checkIn) => {
            for (final key in ['date', 'severity', 'notes'])
              if (checkIn.containsKey(key)) key: checkIn[key],
          },
        )
        .toList();
  }
  return {
    'date': event.date,
    'time': event.time,
    'title': event.title,
    'details': event.details,
    'type': event.type,
    'done': event.done,
    'metadata': metadata,
  };
}

Future<void> showSectionSummary(
  BuildContext context,
  AiClient ai,
  QuestSection section,
  List<QuestEvent> events,
) async {
  final webSearch = ai is AiService && ai.webSearch;
  final dataDescription =
      '${section.name} entry dates, times, titles, details, completion status, and structured metadata. No photos or provider token.';
  if (!await confirmAiAction(
    context,
    ai,
    action: '${section.name} summary',
    data: '$dataDescription${webSearch ? ' Web search is enabled.' : ''}',
    webSearch: webSearch,
  )) {
    return;
  }
  if (!context.mounted) return;
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const PopScope(
      canPop: false,
      child: Center(child: CircularProgressIndicator()),
    ),
  );
  try {
    final records = events.map(summaryRecord).toList();
    final reply = await ai.complete(
      AiRequest(
        systemPrompt: healthSummarySystemPrompt,
        useWebSearch: true,
        prompt:
            'Summarize patterns and record-keeping follow-ups for this ${section.name} timeline. '
            'Compare dates and the supplied report ranges where present. Do not diagnose. '
            'Records JSON:\n${jsonEncode(records)}',
      ),
    );
    if (!context.mounted) return;
    Navigator.of(context, rootNavigator: true).pop();
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          '${section.name[0].toUpperCase()}${section.name.substring(1)} summary',
        ),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              SelectableText(reply.text),
              if (reply.sources.isNotEmpty) ...[
                const SizedBox(height: 18),
                const Text(
                  'Sources returned by provider',
                  style: TextStyle(fontWeight: FontWeight.w900),
                ),
                for (final source in reply.sources)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: SelectableText('${source.title}\n${source.url}'),
                  ),
              ],
            ],
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  } catch (error) {
    if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
    if (context.mounted) showAiError(context, error);
  }
}
