import '../../models/quest_event.dart';

class MacroTotals {
  const MacroTotals({
    this.protein = 0,
    this.carbs = 0,
    this.fat = 0,
    this.kcal = 0,
  });
  final double protein;
  final double carbs;
  final double fat;
  final double kcal;

  MacroTotals operator +(MacroTotals other) => MacroTotals(
    protein: protein + other.protein,
    carbs: carbs + other.carbs,
    fat: fat + other.fat,
    kcal: kcal + other.kcal,
  );

  double get calculatedKcal => protein * 4 + carbs * 4 + fat * 9;

  Map<String, double> toMap() => {
    'protein': protein,
    'carbs': carbs,
    'fat': fat,
    'kcal': kcal,
  };
}

MacroTotals mealTotals(QuestEvent event) {
  final servings = _number(event.metadata['servings'], fallback: 1);
  return MacroTotals(
    protein: _number(event.metadata['protein']) * servings,
    carbs: _number(event.metadata['carbs']) * servings,
    fat: _number(event.metadata['fat']) * servings,
    kcal: _number(event.metadata['kcal']) * servings,
  );
}

MacroTotals consumedTotals(Iterable<QuestEvent> events) {
  return events
      .where(
        (event) =>
            event.section == QuestSection.food &&
            const {'meal', 'plannedMeal'}.contains(event.type) &&
            event.done,
      )
      .fold(const MacroTotals(), (total, event) => total + mealTotals(event));
}

double targetProgress(double consumed, double target) =>
    target <= 0 ? 0 : (consumed / target).clamp(0, 1);

double _number(dynamic value, {double fallback = 0}) {
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '') ?? fallback;
}
