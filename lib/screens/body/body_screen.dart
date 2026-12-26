import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/quest_event.dart';
import '../../services/ai_contract.dart';
import '../../state/app_state.dart';
import '../../theme.dart';
import '../../widgets/ai_consent.dart';
import '../../widgets/ai_summary.dart';
import '../../widgets/quest_calendar.dart';
import 'body_schedule.dart';
import 'event_editors.dart';

class BodyScreen extends StatefulWidget {
  const BodyScreen({
    super.key,
    required this.state,
    required this.ai,
    this.anatomy,
  });
  final AppState state;
  final AiClient ai;
  final Widget? anatomy;

  @override
  State<BodyScreen> createState() => _BodyScreenState();
}

class _BodyScreenState extends State<BodyScreen> {
  DateTime _selected = DateTime.now();
  final _coachText = TextEditingController();
  final _weeks = TextEditingController(text: '12');
  DateTime _start = DateTime.now();
  List<List<PlanItem>>? _preview;
  bool _parsing = false;

  @override
  void dispose() {
    _coachText.dispose();
    _weeks.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tabs = [
      'Training',
      'Coach plan',
      if (widget.anatomy != null) '3D & avatar',
    ];
    return DefaultTabController(
      length: tabs.length,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Body quest'),
          actions: [
            IconButton(
              tooltip: 'AI Body summary',
              onPressed: () => showSectionSummary(
                context,
                widget.ai,
                QuestSection.body,
                widget.state.events
                    .where((event) => event.section == QuestSection.body)
                    .toList(),
              ),
              icon: const Icon(Icons.auto_awesome_outlined),
            ),
          ],
          bottom: TabBar(tabs: tabs.map((tab) => Tab(text: tab)).toList()),
        ),
        body: SafeArea(
          child: TabBarView(
            children: [
              _trainingTab(),
              _coachTab(),
              if (widget.anatomy != null) widget.anatomy!,
            ],
          ),
        ),
      ),
    );
  }

  Widget _trainingTab() {
    return ListenableBuilder(
      listenable: widget.state,
      builder: (context, _) {
        final events = widget.state
            .eventsForDay(_selected, QuestSection.body)
            .where((event) => const {'workout', 'cardio'}.contains(event.type))
            .toList();
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
              child: QuestCalendar(
                state: widget.state,
                section: QuestSection.body,
                selectedDay: _selected,
                onSelected: (day) => setState(() => _selected = day),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      DateFormat.yMMMEd().format(_selected),
                      maxLines: 1,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                  IconButton.filledTonal(
                    tooltip: 'Add workout',
                    onPressed: () =>
                        showWorkoutEditor(context, widget.state, _selected),
                    icon: const Icon(Icons.fitness_center),
                  ),
                  IconButton.filledTonal(
                    tooltip: 'Add cardio',
                    onPressed: () =>
                        showCardioEditor(context, widget.state, _selected),
                    icon: const Icon(Icons.directions_run),
                  ),
                ],
              ),
            ),
            Expanded(
              child: events.isEmpty
                  ? const _EmptyDay()
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 20),
                      itemCount: events.length,
                      itemBuilder: (context, index) =>
                          _eventCard(events[index]),
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _eventCard(QuestEvent event) {
    final todos = (event.metadata['todos'] as List? ?? const [])
        .whereType<Map>()
        .toList();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Checkbox(
                  value: event.done,
                  onChanged: (_) async {
                    await widget.state.toggleEvent(event.id);
                    if (mounted && event.done == false) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Quest complete · +25 XP'),
                        ),
                      );
                    }
                  },
                ),
                Expanded(
                  child: InkWell(
                    onTap: () => event.type == 'cardio'
                        ? showCardioEditor(
                            context,
                            widget.state,
                            _selected,
                            existing: event,
                          )
                        : showWorkoutEditor(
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
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w900,
                            decoration: event.done
                                ? TextDecoration.lineThrough
                                : null,
                          ),
                        ),
                        Text(
                          '${event.time}${event.type == 'cardio' ? ' · ${event.metadata['minutes'] ?? 0} min' : ''}',
                          style: const TextStyle(
                            color: QuestColors.lavender,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Delete ${event.title}',
                  onPressed: () => _delete(event),
                  icon: const Icon(Icons.delete_outline),
                ),
              ],
            ),
            if (event.details.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                child: Text(
                  event.details,
                  style: const TextStyle(color: QuestColors.muted),
                ),
              ),
            for (var index = 0; index < todos.length; index++)
              CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(todos[index]['label']?.toString() ?? ''),
                value: todos[index]['done'] == true,
                onChanged: (_) async {
                  final updated = [
                    for (var i = 0; i < todos.length; i++)
                      {
                        ...todos[i],
                        if (i == index) 'done': todos[i]['done'] != true,
                      },
                  ];
                  await widget.state.updateEvent(
                    event.copyWith(
                      metadata: {...event.metadata, 'todos': updated},
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _delete(QuestEvent event) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete entry?'),
        content: Text(
          'Delete “${event.title}” and its exercise progress? This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) await widget.state.deleteEvent(event.id);
  }

  Widget _coachTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'COACH MESSAGE → REAL CALENDAR',
          style: TextStyle(
            color: QuestColors.lavender,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Paste a plan or start from the editable offline template. Nothing enters your calendar until you review and confirm.',
          style: TextStyle(color: QuestColors.muted),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _coachText,
          minLines: 4,
          maxLines: 8,
          decoration: const InputDecoration(
            labelText: 'Coach message',
            hintText: 'Monday: lower body, 3 exercises…',
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            FilledButton.icon(
              onPressed: _parsing ? null : _parseCoach,
              icon: const Icon(Icons.auto_awesome_outlined),
              label: const Text('Parse with AI'),
            ),
            OutlinedButton.icon(
              onPressed: () => setState(() => _preview = offlineTrainingPlan()),
              icon: const Icon(Icons.offline_bolt_outlined),
              label: const Text('Offline 3 gym + 3 cardio'),
            ),
          ],
        ),
        if (_parsing)
          const Padding(
            padding: EdgeInsets.all(20),
            child: Center(child: CircularProgressIndicator()),
          ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _weeks,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Repeat weeks',
                  hintText: '12',
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _pickStart,
                icon: const Icon(Icons.today_outlined),
                label: Text(DateFormat.Md().format(_start)),
              ),
            ),
          ],
        ),
        if (_preview != null) ...[
          const SizedBox(height: 20),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'EDITABLE PREVIEW',
                  style: TextStyle(fontWeight: FontWeight.w900),
                ),
              ),
              Text(
                '${_preview!.length} week pattern${_preview!.length == 1 ? '' : 's'}',
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (var week = 0; week < _preview!.length; week++) ...[
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Week ${week + 1}',
                    style: const TextStyle(color: QuestColors.lavender),
                  ),
                ),
                IconButton(
                  tooltip: 'Add item to week ${week + 1}',
                  onPressed: () => setState(
                    () => _preview![week].add(
                      PlanItem(
                        weekday: _start.weekday,
                        type: 'workout',
                        title: 'New workout',
                      ),
                    ),
                  ),
                  icon: const Icon(Icons.add_circle_outline),
                ),
              ],
            ),
            for (var index = 0; index < _preview![week].length; index++)
              Card(
                child: ListTile(
                  leading: CircleAvatar(
                    child: Text('${_preview![week][index].weekday}'),
                  ),
                  title: Text(_preview![week][index].title),
                  subtitle: Text(
                    '${_weekday(_preview![week][index].weekday)} · ${_preview![week][index].type}'
                    '${_preview![week][index].type == 'cardio' ? ' · ${_preview![week][index].minutes} min' : ' · ${_preview![week][index].todos.length} exercises'}',
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.edit_outlined),
                      IconButton(
                        tooltip: 'Remove preview item',
                        onPressed: () =>
                            setState(() => _preview![week].removeAt(index)),
                        icon: const Icon(Icons.remove_circle_outline),
                      ),
                    ],
                  ),
                  onTap: () => _editPlanItem(_preview![week][index]),
                ),
              ),
          ],
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: _confirmPlan,
            icon: const Icon(Icons.event_available_outlined),
            label: const Text('Confirm & create dated workouts'),
          ),
        ],
      ],
    );
  }

  Future<void> _pickStart() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _start,
      firstDate: DateTime(2000),
      lastDate: DateTime(2200),
    );
    if (picked != null) setState(() => _start = picked);
  }

  Future<void> _parseCoach() async {
    if (_coachText.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Paste a coach message first, or use the offline template.',
          ),
        ),
      );
      return;
    }
    if (!await confirmAiAction(
      context,
      widget.ai,
      action: 'coach plan parsing',
      data:
          'The coach message you pasted. No health records, photos, or token.',
    )) {
      return;
    }
    setState(() => _parsing = true);
    try {
      final reply = await widget.ai.complete(
        const AiRequest(
          prompt: '',
          systemPrompt: '',
        ).copyForCoach(_coachText.text),
      );
      setState(() => _preview = parseCoachPlan(reply.text));
    } catch (error) {
      if (mounted) showAiError(context, error);
    } finally {
      if (mounted) setState(() => _parsing = false);
    }
  }

  Future<void> _editPlanItem(PlanItem item) async {
    final title = TextEditingController(text: item.title);
    final details = TextEditingController(text: item.details);
    final minutes = TextEditingController(text: '${item.minutes}');
    final exercises = TextEditingController(
      text: item.todos.map((todo) => todo['label']).join('\n'),
    );
    var weekday = item.weekday;
    var type = item.type;
    final save = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Edit plan item'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: title,
                  decoration: const InputDecoration(labelText: 'Title'),
                ),
                DropdownButtonFormField<int>(
                  initialValue: weekday,
                  decoration: const InputDecoration(labelText: 'Day'),
                  items: List.generate(
                    7,
                    (index) => DropdownMenuItem(
                      value: index + 1,
                      child: Text(_weekday(index + 1)),
                    ),
                  ),
                  onChanged: (value) => weekday = value ?? 1,
                ),
                DropdownButtonFormField<String>(
                  initialValue: type,
                  items: const [
                    DropdownMenuItem(
                      value: 'workout',
                      child: Text('Gym workout'),
                    ),
                    DropdownMenuItem(value: 'cardio', child: Text('Cardio')),
                  ],
                  onChanged: (value) =>
                      setDialogState(() => type = value ?? 'workout'),
                ),
                if (type == 'cardio')
                  TextField(
                    controller: minutes,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Minutes'),
                  )
                else
                  TextField(
                    controller: exercises,
                    maxLines: 5,
                    decoration: const InputDecoration(
                      labelText: 'Exercises with sets/reps',
                    ),
                  ),
                TextField(
                  controller: details,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'Details'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Apply'),
            ),
          ],
        ),
      ),
    );
    if (save != true) return;
    setState(() {
      item.title = title.text.trim().isEmpty ? item.title : title.text.trim();
      item.details = details.text.trim();
      item.weekday = weekday;
      item.type = type;
      item.minutes = (int.tryParse(minutes.text) ?? 30).clamp(1, 1440);
      item.todos = exercises.text
          .split('\n')
          .map((line) => line.trim())
          .where((line) => line.isNotEmpty)
          .toList()
          .asMap()
          .entries
          .map(
            (entry) => {
              'id': 'exercise-${entry.key}',
              'label': entry.value,
              'done': false,
            },
          )
          .toList();
    });
  }

  Future<void> _confirmPlan() async {
    final weeks = int.tryParse(_weeks.text) ?? 0;
    if (_preview == null || weeks < 1 || weeks > 104) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Preview a plan and enter 1–104 weeks.')),
      );
      return;
    }
    final events = generateScheduledEvents(
      weeks: _preview!,
      startDate: _start,
      repeatWeeks: weeks,
      idGenerator: widget.state.newId,
    );
    final before = widget.state.events.length;
    await widget.state.addEventsUnique(events);
    if (!mounted) return;
    final added = widget.state.events.length - before;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '$added dated entries added · ${events.length - added} duplicates skipped',
        ),
      ),
    );
  }

  static String _weekday(int day) =>
      DateFormat.E().format(DateTime(2024, 1, day));
}

extension on AiRequest {
  AiRequest copyForCoach(String coachText) => AiRequest(
    systemPrompt:
        'Convert coach text to structured training data. Return JSON only, no markdown. '
        'Do not invent missing exercises. Use weekdays 1=Monday through 7=Sunday. '
        'Schema: {"weeks":[{"days":[{"weekday":1,"type":"workout|cardio",'
        '"title":"...","details":"...","minutes":30,"todos":[{"label":"Exercise · 3 sets × 8 reps"}]}]}]}. '
        'Use separate week objects when the message describes varying weeks.',
    prompt: 'Parse this coach message:\n${jsonEncode(coachText)}',
  );
}

class _EmptyDay extends StatelessWidget {
  const _EmptyDay();
  @override
  Widget build(BuildContext context) => const Center(
    child: Padding(
      padding: EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.add_task, size: 36, color: QuestColors.lavender),
          SizedBox(height: 12),
          Text(
            'No training here yet',
            style: TextStyle(fontWeight: FontWeight.w900),
          ),
          SizedBox(height: 5),
          Text(
            'Add a workout or cardio session. Your rest days count too.',
            textAlign: TextAlign.center,
            style: TextStyle(color: QuestColors.muted),
          ),
        ],
      ),
    ),
  );
}
