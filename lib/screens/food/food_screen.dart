import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/quest_event.dart';
import '../../services/ai_contract.dart';
import '../../services/ai_service.dart';
import '../../state/app_state.dart';
import '../../theme.dart';
import '../../widgets/ai_consent.dart';
import '../../widgets/quest_calendar.dart';
import '../../widgets/ai_summary.dart';
import 'meal_editor.dart';
import 'nutrition.dart';

class FoodScreen extends StatefulWidget {
  const FoodScreen({super.key, required this.state, required this.ai});
  final AppState state;
  final AiClient ai;

  @override
  State<FoodScreen> createState() => _FoodScreenState();
}

class _FoodScreenState extends State<FoodScreen> {
  DateTime _selected = DateTime.now();
  bool _busy = false;

  String get _dateKey => QuestEvent.isoDate(_selected);
  MacroTotals get _targets {
    final saved = widget.state.preferences['foodTargets.$_dateKey'];
    if (saved is! Map) return const MacroTotals();
    double number(String key) => (saved[key] as num?)?.toDouble() ?? 0;
    return MacroTotals(
      protein: number('protein'),
      carbs: number('carbs'),
      fat: number('fat'),
      kcal: number('kcal'),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Food quest'),
        actions: [
          IconButton(
            tooltip: 'Edit daily macro targets',
            onPressed: _editTargets,
            icon: const Icon(Icons.tune),
          ),
          IconButton(
            tooltip: 'AI meal estimate',
            onPressed: _busy ? null : _estimateMeal,
            icon: const Icon(Icons.auto_awesome_outlined),
          ),
          IconButton(
            tooltip: 'AI daily nutrition analysis',
            onPressed: _busy ? null : _dailyAnalysis,
            icon: const Icon(Icons.analytics_outlined),
          ),
        ],
      ),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: widget.state,
          builder: (context, _) {
            final events = widget.state
                .eventsForDay(_selected, QuestSection.food)
                .where(
                  (event) => const {'meal', 'plannedMeal'}.contains(event.type),
                )
                .toList();
            final totals = consumedTotals(events);
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                  child: QuestCalendar(
                    state: widget.state,
                    section: QuestSection.food,
                    selectedDay: _selected,
                    onSelected: (day) => setState(() => _selected = day),
                  ),
                ),
                _progressCard(totals),
                Expanded(
                  child: events.isEmpty
                      ? const Center(
                          child: Text(
                            'No meals on this day.\nPlan ahead or log what you ate.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: QuestColors.muted),
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(12, 0, 12, 88),
                          itemCount: events.length,
                          itemBuilder: (context, index) =>
                              _mealCard(events[index]),
                        ),
                ),
              ],
            );
          },
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showMealEditor(context, widget.state, _selected),
        icon: const Icon(Icons.add),
        label: const Text('Meal'),
      ),
    );
  }

  Widget _progressCard(MacroTotals consumed) {
    return Card(
      margin: const EdgeInsets.all(12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    DateFormat.yMMMEd().format(_selected),
                    maxLines: 1,
                    style: const TextStyle(fontWeight: FontWeight.w900),
                  ),
                ),
                Text(
                  '${consumed.kcal.round()} / ${_targets.kcal > 0 ? _targets.kcal.round() : '—'} kcal',
                  style: const TextStyle(
                    color: QuestColors.apricot,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            _macro('Protein', consumed.protein, _targets.protein),
            _macro('Carbs', consumed.carbs, _targets.carbs),
            _macro('Fat', consumed.fat, _targets.fat),
            if (_targets.kcal > 0)
              _macro('Energy', consumed.kcal, _targets.kcal, unit: 'kcal'),
            if (_targets.kcal == 0 && _targets.protein == 0)
              const Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Set personal targets with the tune button. No target is assumed.',
                  style: TextStyle(fontSize: 11, color: QuestColors.muted),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _macro(
    String label,
    double value,
    double target, {
    String unit = 'g',
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          SizedBox(
            width: 58,
            child: Text(label, style: const TextStyle(fontSize: 11)),
          ),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: targetProgress(value, target),
                minHeight: 7,
                color: QuestColors.apricot,
                backgroundColor: QuestColors.raised,
              ),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 88,
            child: Text(
              '${value.round()} / ${target > 0 ? target.round() : '—'} $unit',
              textAlign: TextAlign.end,
              style: const TextStyle(fontSize: 10),
            ),
          ),
        ],
      ),
    );
  }

  Widget _mealCard(QuestEvent event) {
    final nutrition = mealTotals(event);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Row(
          children: [
            Checkbox(
              value: event.done,
              onChanged: (_) async {
                await widget.state.updateEvent(
                  event.copyWith(
                    done: !event.done,
                    type: event.done ? 'plannedMeal' : 'meal',
                  ),
                );
                if (mounted && !event.done) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Meal checked eaten · +25 XP'),
                    ),
                  );
                }
              },
            ),
            Expanded(
              child: InkWell(
                onTap: () => showMealEditor(
                  context,
                  widget.state,
                  _selected,
                  existing: event,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      event.title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    Text(
                      '${event.time} · ${event.metadata['servings']} serving(s) · ${event.done ? 'consumed' : 'planned'}',
                      style: TextStyle(
                        color: event.done
                            ? QuestColors.apricot
                            : QuestColors.muted,
                        fontSize: 11,
                      ),
                    ),
                    Text(
                      'P ${nutrition.protein.round()}g · C ${nutrition.carbs.round()}g · F ${nutrition.fat.round()}g · ${nutrition.kcal.round()} kcal',
                    ),
                    if (event.details.isNotEmpty)
                      Text(
                        event.details,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: QuestColors.muted,
                          fontSize: 11,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            IconButton(
              tooltip: 'Delete ${event.title}',
              onPressed: () => widget.state.deleteEvent(event.id),
              icon: const Icon(Icons.delete_outline),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _editTargets() async {
    final protein = TextEditingController(text: '${_targets.protein.round()}');
    final carbs = TextEditingController(text: '${_targets.carbs.round()}');
    final fat = TextEditingController(text: '${_targets.fat.round()}');
    final kcal = TextEditingController(text: '${_targets.kcal.round()}');
    final form = GlobalKey<FormState>();
    String? validate(String? value) {
      final number = double.tryParse(value ?? '');
      return number == null || number < 0 || number > 20000
          ? 'Enter 0–20000'
          : null;
    }

    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Targets · ${DateFormat.MMMd().format(_selected)}'),
        content: Form(
          key: form,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'These are personal logging targets, not medical recommendations. Use 0 for no target.',
                ),
                TextFormField(
                  controller: protein,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Protein target (g)',
                  ),
                  validator: validate,
                ),
                TextFormField(
                  controller: carbs,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Carb target (g)',
                  ),
                  validator: validate,
                ),
                TextFormField(
                  controller: fat,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Fat target (g)',
                  ),
                  validator: validate,
                ),
                TextFormField(
                  controller: kcal,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Energy target (kcal)',
                  ),
                  validator: validate,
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
            child: const Text('Save targets'),
          ),
        ],
      ),
    );
    if (saved != true) return;
    await widget.state.setPreference('foodTargets.$_dateKey', {
      'protein': double.parse(protein.text),
      'carbs': double.parse(carbs.text),
      'fat': double.parse(fat.text),
      'kcal': double.parse(kcal.text),
    });
  }

  Future<void> _estimateMeal() async {
    final description = TextEditingController();
    final proceed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Describe the meal'),
        content: TextField(
          controller: description,
          minLines: 3,
          maxLines: 6,
          decoration: const InputDecoration(
            hintText: 'Two eggs, one slice of toast, and…',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Review AI consent'),
          ),
        ],
      ),
    );
    if (proceed != true || description.text.trim().isEmpty || !mounted) return;
    if (!await confirmAiAction(
      context,
      widget.ai,
      action: 'meal macro estimate',
      data:
          'Your meal description only. No food history, photos, health records, or token.',
    )) {
      return;
    }
    setState(() => _busy = true);
    try {
      final reply = await widget.ai.complete(
        AiRequest(
          systemPrompt:
              'Estimate nutrition from a meal description. Give reasonable ranges in details and state uncertainty. '
              'Do not invent precise ingredients or health claims. Return JSON only: '
              '{"title":"...","details":"Assumptions and uncertainty","servings":1,'
              '"protein":0,"carbs":0,"fat":0,"kcal":0,"planned":false}. Macros are per serving.',
          prompt: description.text.trim(),
        ),
      );
      final initial = parseAiObject(reply.text);
      if (!mounted) return;
      await showMealEditor(context, widget.state, _selected, initial: initial);
    } catch (error) {
      if (mounted) showAiError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _dailyAnalysis() async {
    final events = widget.state
        .eventsForDay(_selected, QuestSection.food)
        .where((event) => const {'meal', 'plannedMeal'}.contains(event.type))
        .toList();
    final webSearch =
        widget.ai is AiService && (widget.ai as AiService).webSearch;
    if (!await confirmAiAction(
      context,
      widget.ai,
      action: 'daily nutrition analysis',
      data:
          'Meals for $_dateKey, consumed/planned status, servings, macros, notes, and your targets for this day.${webSearch ? ' Web search is enabled.' : ''}',
      webSearch: webSearch,
    )) {
      return;
    }
    setState(() => _busy = true);
    try {
      final reply = await widget.ai.complete(
        AiRequest(
          systemPrompt: healthSummarySystemPrompt,
          useWebSearch: true,
          prompt:
              'Analyze this food log for nutrition-record consistency, not weight or health outcomes. '
              'Distinguish planned from consumed. Note macro-derived energy differences and uncertainty; do not diagnose. '
              'Targets: ${jsonEncode(_targets.toMap())}. Meals: ${jsonEncode(events.map(summaryRecord).toList())}',
        ),
      );
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(
            'Daily analysis · ${DateFormat.MMMd().format(_selected)}',
          ),
          content: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SelectableText(reply.text),
                for (final source in reply.sources)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: SelectableText(
                      'Source: ${source.title}\n${source.url}',
                    ),
                  ),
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
      if (mounted) showAiError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}
