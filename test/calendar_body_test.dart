import 'package:flutter_test/flutter_test.dart';
import 'package:gymtracker/screens/body/body_schedule.dart';
import 'package:gymtracker/services/local_store.dart';
import 'package:gymtracker/state/app_state.dart';
import 'package:gymtracker/widgets/quest_calendar.dart';

void main() {
  test(
    'calendar handles leap February and non-leap February with Monday weeks',
    () {
      final leap = monthCalendarDays(DateTime(2024, 2));
      expect(leap, hasLength(42));
      expect(leap.first.weekday, 1);
      expect(
        leap.any((day) => day.year == 2024 && day.month == 2 && day.day == 29),
        isTrue,
      );
      expect(leap.every((day) => day.weekday >= 1 && day.weekday <= 7), isTrue);

      final common = monthCalendarDays(DateTime(2025, 2));
      expect(common.any((day) => day.month == 2 && day.day == 29), isFalse);
      expect(common.last.difference(common.first).inDays, 41);
    },
  );

  test(
    'offline template schedules 12 weeks with three gym and three cardio each week',
    () async {
      final state = AppState(LocalStore.memory());
      await state.load();
      var sequence = 0;
      final events = generateScheduledEvents(
        weeks: offlineTrainingPlan(),
        startDate: DateTime(2024, 2, 26),
        repeatWeeks: 12,
        idGenerator: (prefix) => '$prefix-${sequence++}',
      );
      expect(events, hasLength(72));
      expect(events.where((event) => event.type == 'workout'), hasLength(36));
      expect(events.where((event) => event.type == 'cardio'), hasLength(36));
      expect(events.first.date, '2024-02-26');
      expect(events.last.date, '2024-05-18');
      expect(events.every((event) => event.metadata['todos'] is List), isTrue);

      await state.addEventsUnique(events);
      await state.addEventsUnique(events);
      expect(state.events, hasLength(72));
    },
  );

  test('midweek start never schedules before selected day', () {
    var sequence = 0;
    final events = generateScheduledEvents(
      weeks: offlineTrainingPlan(),
      startDate: DateTime(2024, 2, 28),
      repeatWeeks: 1,
      idGenerator: (prefix) => '$prefix-${sequence++}',
    );
    final earliest = events
        .map((event) => event.date)
        .reduce((a, b) => a.compareTo(b) < 0 ? a : b);
    expect(earliest, '2024-02-28');
    expect(
      events.every((event) => !event.localDate.isBefore(DateTime(2024, 2, 28))),
      isTrue,
    );
    expect(events.map((event) => event.date).toSet(), {
      '2024-02-28',
      '2024-02-29',
      '2024-03-01',
      '2024-03-02',
      '2024-03-04',
      '2024-03-05',
    });
  });

  test('coach parser rejects unknown event types', () {
    expect(
      () => parseCoachPlan(
        '{"weeks":[{"days":[{"weekday":1,"type":"unknown","title":"Mystery"}]}]}',
      ),
      throwsFormatException,
    );
  });

  test('varying two-week coach pattern repeats across requested weeks', () {
    final parsed = parseCoachPlan(
      '{"weeks":['
      '{"days":[{"weekday":1,"type":"workout","title":"A","todos":["Squat 3x5"]}]},'
      '{"days":[{"weekday":3,"type":"cardio","title":"Walking","minutes":40}]}'
      ']}',
    );
    var sequence = 0;
    final events = generateScheduledEvents(
      weeks: parsed,
      startDate: DateTime(2026, 1, 5),
      repeatWeeks: 4,
      idGenerator: (prefix) => '$prefix-${sequence++}',
    );
    expect(events.map((event) => event.title), [
      'A',
      'Walking',
      'A',
      'Walking',
    ]);
    expect(events[2].date, '2026-01-19');
    expect(events[3].metadata['minutes'], 40);
  });
}
