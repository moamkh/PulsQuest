import '../../models/quest_event.dart';
import '../../state/app_state.dart';

Map<String, List<QuestEvent>> linkedRegions(AppState state) {
  final result = <String, List<QuestEvent>>{};
  void link(String region, QuestEvent event) {
    final normalized = _normalizeRegion(region);
    if (normalized == null) return;
    result.putIfAbsent(normalized, () => []).add(event);
  }

  for (final event in state.events.where(
    (event) => event.section == QuestSection.general,
  )) {
    if (event.type == 'symptom' && event.metadata['resolved'] != true) {
      link(event.metadata['region']?.toString() ?? '', event);
    }
    final results = event.metadata['results'] as List? ?? const [];
    for (final raw in results.whereType<Map>()) {
      if (raw['reviewed'] != true ||
          const {'normal', ''}.contains(raw['flag'])) {
        continue;
      }
      final analyte = raw['analyte']?.toString().toLowerCase() ?? '';
      if (analyte.contains('vitamin d') || analyte.contains('25(oh)')) {
        link('bones', event);
      }
      if (const ['alt', 'ast', 'alp', 'bilirubin'].any(analyte.contains)) {
        link('liver', event);
      }
      if (analyte.contains('creatinine') ||
          analyte.contains('egfr') ||
          analyte.contains('urea')) {
        link('kidneys', event);
      }
      if (analyte.contains('cholesterol') ||
          analyte.contains('troponin') ||
          analyte.contains('bnp')) {
        link('heart', event);
      }
      if (analyte.contains('tsh') || analyte.contains('thyroid')) {
        link('neck', event);
      }
      if (analyte.contains('glucose') || analyte.contains('hba1c')) {
        link('digestive', event);
      }
    }
  }
  for (final entry in result.entries) {
    entry.value.sort((a, b) => b.date.compareTo(a.date));
  }
  return result;
}

String regionLinkReason(String region, QuestEvent event) {
  if (event.type == 'symptom') {
    return 'You logged an unresolved ${event.metadata['region'] ?? region} symptom on ${event.date}.';
  }
  final results = event.metadata['results'] as List? ?? const [];
  final flagged = results.whereType<Map>().where(
    (result) =>
        result['reviewed'] == true &&
        !const {'normal', ''}.contains(result['flag']),
  );
  return '${event.date}: ${flagged.map((result) => '${result['analyte']} ${result['flag']} (report range ${result['referenceRange'] ?? 'not supplied'})').join(', ')}. '
      'This rule links the reviewed flag to $region for follow-up; it does not diagnose a condition.';
}

String? _normalizeRegion(String region) {
  final value = region.toLowerCase().trim();
  const supported = {
    'head',
    'brain',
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
  };
  if (supported.contains(value)) return value;
  if (value.contains('bone')) return 'bones';
  if (value.contains('joint')) return 'joints';
  if (value.contains('stomach') || value.contains('gut')) return 'digestive';
  return null;
}
