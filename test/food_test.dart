import 'package:flutter_test/flutter_test.dart';
import 'package:gymtracker/models/quest_event.dart';
import 'package:gymtracker/screens/food/nutrition.dart';

QuestEvent meal(String id, bool done, {double servings = 1}) => QuestEvent(
  id: id,
  section: QuestSection.food,
  date: '2026-12-25',
  time: '12:30',
  title: id,
  details: '',
  type: done ? 'meal' : 'plannedMeal',
  done: done,
  metadata: {
    'servings': servings,
    'protein': 20,
    'carbs': 30,
    'fat': 10,
    'kcal': 290,
  },
);

void main() {
  test(
    'nutrition scales servings and excludes planned food until consumed',
    () {
      final events = [meal('eaten', true, servings: 2), meal('planned', false)];
      final totals = consumedTotals(events);
      expect(totals.protein, 40);
      expect(totals.carbs, 60);
      expect(totals.fat, 20);
      expect(totals.kcal, 580);
      expect(totals.calculatedKcal, 580);
    },
  );

  test('progress is bounded and unset targets stay empty', () {
    expect(targetProgress(50, 100), .5);
    expect(targetProgress(150, 100), 1);
    expect(targetProgress(20, 0), 0);
  });
}
