import '../../models/quest_event.dart';
import '../../services/ai_contract.dart';

class PlanItem {
  PlanItem({
    required this.weekday,
    required this.type,
    required this.title,
    this.details = '',
    this.minutes = 30,
    this.todos = const [],
  });

  int weekday;
  String type;
  String title;
  String details;
  int minutes;
  List<Map<String, dynamic>> todos;
}

List<List<PlanItem>> offlineTrainingPlan() => [
  [
    PlanItem(
      weekday: 1,
      type: 'workout',
      title: 'Lower body strength',
      details: 'Controlled technique; adjust load to your ability.',
      todos: [
        {
          'id': 'squat',
          'label': 'Goblet squat · 3 sets × 8 reps',
          'done': false,
        },
        {
          'id': 'lunge',
          'label': 'Split squat · 3 sets × 8 reps / side',
          'done': false,
        },
        {
          'id': 'bridge',
          'label': 'Glute bridge · 3 sets × 12 reps',
          'done': false,
        },
      ],
    ),
    PlanItem(
      weekday: 2,
      type: 'cardio',
      title: 'Walking',
      minutes: 30,
      details: 'Comfortable conversational pace',
    ),
    PlanItem(
      weekday: 3,
      type: 'workout',
      title: 'Upper body strength',
      details: 'Rest between sets as needed.',
      todos: [
        {
          'id': 'pushup',
          'label': 'Push-up variation · 3 sets × 6 reps',
          'done': false,
        },
        {
          'id': 'row',
          'label': 'One-arm row · 3 sets × 10 reps / side',
          'done': false,
        },
        {
          'id': 'press',
          'label': 'Shoulder press · 3 sets × 10 reps',
          'done': false,
        },
      ],
    ),
    PlanItem(
      weekday: 4,
      type: 'cardio',
      title: 'Cycling',
      minutes: 25,
      details: 'Easy to moderate effort',
    ),
    PlanItem(
      weekday: 5,
      type: 'workout',
      title: 'Full body strength',
      details: 'Use pain-free ranges of motion.',
      todos: [
        {
          'id': 'hinge',
          'label': 'Romanian deadlift · 3 sets × 8 reps',
          'done': false,
        },
        {
          'id': 'pulldown',
          'label': 'Lat pulldown · 3 sets × 10 reps',
          'done': false,
        },
        {'id': 'plank', 'label': 'Plank · 3 sets × 20 seconds', 'done': false},
      ],
    ),
    PlanItem(
      weekday: 6,
      type: 'cardio',
      title: 'Swimming',
      minutes: 20,
      details: 'Easy laps with rest as needed',
    ),
  ],
];

List<List<PlanItem>> parseCoachPlan(String source) {
  final root = parseAiObject(source);
  final rawWeeks = root['weeks'];
  if (rawWeeks is! List || rawWeeks.isEmpty) {
    throw const FormatException('The plan needs a non-empty weeks list.');
  }
  return rawWeeks.map((rawWeek) {
    final days = rawWeek is Map ? rawWeek['days'] : null;
    if (days is! List) {
      throw const FormatException('Each week needs a days list.');
    }
    return days.map((raw) {
      if (raw is! Map) throw const FormatException('Invalid plan day.');
      final weekday = int.tryParse('${raw['weekday']}') ?? 0;
      if (weekday < 1 || weekday > 7) {
        throw const FormatException('Weekdays must be 1–7.');
      }
      final title = raw['title']?.toString().trim() ?? '';
      if (title.isEmpty) {
        throw const FormatException('Every plan item needs a title.');
      }
      final rawType = raw['type']?.toString();
      if (!const {'workout', 'cardio'}.contains(rawType)) {
        throw const FormatException('Plan type must be workout or cardio.');
      }
      final type = rawType!;
      final todos = <Map<String, dynamic>>[];
      if (raw['todos'] is List) {
        for (var index = 0; index < (raw['todos'] as List).length; index++) {
          final item = raw['todos'][index];
          final label = item is Map
              ? item['label']?.toString()
              : item.toString();
          if (label != null && label.trim().isNotEmpty) {
            todos.add({
              'id': 'todo-$index',
              'label': label.trim(),
              'done': false,
            });
          }
        }
      }
      return PlanItem(
        weekday: weekday,
        type: type,
        title: title,
        details: raw['details']?.toString() ?? '',
        minutes: (int.tryParse('${raw['minutes']}') ?? 30).clamp(1, 1440),
        todos: todos,
      );
    }).toList();
  }).toList();
}

List<QuestEvent> generateScheduledEvents({
  required List<List<PlanItem>> weeks,
  required DateTime startDate,
  required int repeatWeeks,
  required String Function(String prefix) idGenerator,
}) {
  if (weeks.isEmpty || repeatWeeks < 1 || repeatWeeks > 104) {
    throw ArgumentError('Plan needs content and between 1 and 104 weeks.');
  }
  final start = civilDate(startDate);
  final events = <QuestEvent>[];
  for (var week = 0; week < repeatWeeks; week++) {
    final template = weeks[week % weeks.length];
    for (var index = 0; index < template.length; index++) {
      final item = template[index];
      final weekdayOffset = (item.weekday - start.weekday + 7) % 7;
      final day = addCivilDays(start, week * 7 + weekdayOffset);
      final date = QuestEvent.isoDate(day);
      events.add(
        QuestEvent(
          id: idGenerator('plan'),
          section: QuestSection.body,
          date: date,
          time: item.type == 'cardio' ? '07:30' : '18:00',
          title: item.title,
          details: item.details,
          type: item.type,
          metadata: {
            'planKey':
                '$date-${item.type}-${item.title.toLowerCase()}-$week-$index',
            'week': week + 1,
            'minutes': item.minutes,
            'activity': item.type == 'cardio' ? item.title.toLowerCase() : null,
            'todos': item.todos
                .map((todo) => {...todo, 'done': false})
                .toList(),
          },
        ),
      );
    }
  }
  return events;
}
