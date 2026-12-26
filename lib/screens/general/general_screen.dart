import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../models/quest_event.dart';
import '../../services/ai_contract.dart';
import '../../state/app_state.dart';
import '../../theme.dart';
import '../../widgets/ai_consent.dart';
import '../../widgets/ai_summary.dart';
import '../../widgets/quest_calendar.dart';
import 'record_editor.dart';
import 'symptom_editor.dart';
import 'trend_chart.dart';

class GeneralScreen extends StatefulWidget {
  const GeneralScreen({
    super.key,
    required this.state,
    required this.ai,
    this.bodyMap,
  });
  final AppState state;
  final AiClient ai;
  final Widget? bodyMap;

  @override
  State<GeneralScreen> createState() => _GeneralScreenState();
}

class _GeneralScreenState extends State<GeneralScreen> {
  DateTime _selected = DateTime.now();
  bool _reminderShown = false;
  bool _extracting = false;
  String? _analyte;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _showReminder());
  }

  List<QuestEvent> get _generalEvents => widget.state.events
      .where((event) => event.section == QuestSection.general)
      .toList();

  List<QuestEvent> get _dueSymptoms => _generalEvents.where((event) {
    if (event.type != 'symptom' || event.metadata['resolved'] == true) {
      return false;
    }
    final snooze = event.metadata['snoozeUntil']?.toString();
    return snooze == null ||
        snooze.compareTo(QuestEvent.isoDate(DateTime.now())) <= 0;
  }).toList();

  Future<void> _showReminder() async {
    if (_reminderShown || _dueSymptoms.isEmpty || !mounted) return;
    _reminderShown = true;
    final symptom = _dueSymptoms.first;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Symptom check-in'),
        content: Text(
          '“${symptom.title}” is unresolved (${_dueSymptoms.length} due). Has it changed?\n\n'
          'Follow up with a qualified clinician for persistent or concerning symptoms. Seek urgent care for severe or rapidly worsening symptoms.',
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _snooze(symptom);
            },
            child: const Text('Snooze 1 day'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _resolve(symptom);
            },
            child: const Text('Resolve'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(context);
              showSymptomEditor(
                context,
                widget.state,
                widget.ai,
                _selected,
                existing: symptom,
              );
            },
            child: const Text('Check in / follow up'),
          ),
        ],
      ),
    );
  }

  Future<void> _snooze(QuestEvent symptom) => widget.state.updateEvent(
    symptom.copyWith(
      metadata: {
        ...symptom.metadata,
        'snoozeUntil': QuestEvent.isoDate(
          DateTime.now().add(const Duration(days: 1)),
        ),
      },
    ),
  );

  Future<void> _resolve(QuestEvent symptom) => widget.state.updateEvent(
    symptom.copyWith(
      metadata: {
        ...symptom.metadata,
        'resolved': true,
        'resolvedAt': QuestEvent.isoDate(DateTime.now()),
      },
    ),
  );

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('General quest'),
          actions: [
            IconButton(
              tooltip: 'Extract lab photo with AI',
              onPressed: _extracting ? null : _extractLab,
              icon: const Icon(Icons.document_scanner_outlined),
            ),
            IconButton(
              tooltip: 'AI General summary',
              onPressed: () => showSectionSummary(
                context,
                widget.ai,
                QuestSection.general,
                _generalEvents,
              ),
              icon: const Icon(Icons.auto_awesome_outlined),
            ),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Timeline'),
              Tab(text: 'Trends'),
              Tab(text: 'Body map'),
            ],
          ),
        ),
        body: SafeArea(
          child: TabBarView(
            children: [
              _timeline(),
              _trends(),
              widget.bodyMap ??
                  const Center(
                    child: Text('Open Body to use the interactive 3D map.'),
                  ),
            ],
          ),
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => _addMenu(),
          icon: const Icon(Icons.add),
          label: const Text('Record'),
        ),
      ),
    );
  }

  void _addMenu() {
    showModalBottomSheet<void>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(
                Icons.science_outlined,
                color: QuestColors.mint,
              ),
              title: const Text('Test, doctor visit, or note'),
              subtitle: const Text('Blood, stool, urine, ultrasound, other'),
              onTap: () {
                Navigator.pop(context);
                showRecordEditor(context, widget.state, _selected);
              },
            ),
            ListTile(
              leading: const Icon(
                Icons.monitor_heart_outlined,
                color: QuestColors.mint,
              ),
              title: const Text('Symptom'),
              subtitle: const Text('Region, severity, notes, and photo'),
              onTap: () {
                Navigator.pop(context);
                showSymptomEditor(context, widget.state, widget.ai, _selected);
              },
            ),
            ListTile(
              leading: const Icon(
                Icons.document_scanner_outlined,
                color: QuestColors.mint,
              ),
              title: const Text('Lab photo → editable draft'),
              subtitle: const Text(
                'Optional AI vision; confirm before sending',
              ),
              onTap: () {
                Navigator.pop(context);
                _extractLab();
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _timeline() {
    return ListenableBuilder(
      listenable: widget.state,
      builder: (context, _) {
        final events = widget.state.eventsForDay(
          _selected,
          QuestSection.general,
        );
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
              child: QuestCalendar(
                state: widget.state,
                section: QuestSection.general,
                selectedDay: _selected,
                onSelected: (day) => setState(() => _selected = day),
              ),
            ),
            if (_dueSymptoms.isNotEmpty)
              ListTile(
                leading: const Icon(
                  Icons.notification_important_outlined,
                  color: QuestColors.apricot,
                ),
                title: Text(
                  '${_dueSymptoms.length} unresolved check-in${_dueSymptoms.length == 1 ? '' : 's'}',
                ),
                subtitle: const Text(
                  'Tap to review · urgent symptoms need medical care',
                ),
                onTap: () {
                  _reminderShown = false;
                  _showReminder();
                },
              ),
            Expanded(
              child: events.isEmpty
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'No records on this day. Add a report, visit, note, or symptom.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: QuestColors.muted),
                        ),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 88),
                      itemCount: events.length,
                      itemBuilder: (context, index) =>
                          _recordCard(events[index]),
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _recordCard(QuestEvent event) {
    final results = (event.metadata['results'] as List? ?? const [])
        .whereType<Map>()
        .toList();
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => event.type == 'symptom'
            ? showSymptomEditor(
                context,
                widget.state,
                widget.ai,
                _selected,
                existing: event,
              )
            : showRecordEditor(
                context,
                widget.state,
                _selected,
                existing: event,
              ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      event.title,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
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
              Text(
                '${event.time} · ${event.type == 'symptom' ? '${event.metadata['region']} · severity ${event.metadata['severity']}/10' : event.metadata['testType'] ?? event.type}',
                style: const TextStyle(color: QuestColors.mint, fontSize: 12),
              ),
              if (event.details.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  event.details,
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
              for (final result in results)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(result['analyte']?.toString() ?? ''),
                      ),
                      Text(
                        '${result['value'] ?? ''} ${result['units'] ?? ''}',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      if (!const {'', 'normal', null}.contains(result['flag']))
                        Padding(
                          padding: const EdgeInsets.only(left: 8),
                          child: Text(
                            '${result['flag']}'.toUpperCase(),
                            style: const TextStyle(
                              color: QuestColors.apricot,
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              if (event.imagePaths.isNotEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text(
                    'Encrypted photo attached · tap to review',
                    style: TextStyle(fontSize: 11, color: QuestColors.muted),
                  ),
                ),
              if (event.type == 'symptom' && event.metadata['resolved'] == true)
                const Text(
                  'RESOLVED',
                  style: TextStyle(
                    color: QuestColors.mint,
                    fontWeight: FontWeight.w900,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _trends() {
    final points = <String, List<TrendPoint>>{};
    final ranges = <String, String>{};
    final labels = <String, String>{};
    for (final event in _generalEvents) {
      for (final result
          in (event.metadata['results'] as List? ?? const [])
              .whereType<Map>()) {
        final name =
            result['analyte']
                ?.toString()
                .trim()
                .replaceAll(RegExp(r'\s+'), ' ')
                .toLowerCase() ??
            '';
        final units = result['units']?.toString().trim().toLowerCase() ?? '';
        final group = '$name|$units';
        final value = double.tryParse(
          result['value']?.toString().replaceAll(',', '.') ?? '',
        );
        if (name.isEmpty || value == null || !value.isFinite) continue;
        labels[group] = '$name${units.isEmpty ? '' : ' ($units)'}';
        points
            .putIfAbsent(group, () => [])
            .add(
              TrendPoint(
                event.localDate,
                value,
                result['referenceRange']?.toString() ?? '',
              ),
            );
        ranges[group] =
            '${result['units'] ?? ''} · report range ${result['referenceRange'] ?? 'not supplied'}';
      }
    }
    for (final list in points.values) {
      list.sort((a, b) => a.date.compareTo(b.date));
    }
    _analyte = points.containsKey(_analyte)
        ? _analyte
        : points.keys.firstOrNull;
    final selected = points[_analyte] ?? const <TrendPoint>[];
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'YOUR NUMERIC RECORDS OVER TIME',
          style: TextStyle(
            fontWeight: FontWeight.w900,
            color: QuestColors.mint,
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Values are plotted exactly as entered. Compare each result with its own report range and units.',
          style: TextStyle(color: QuestColors.muted),
        ),
        const SizedBox(height: 16),
        if (points.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Add structured numeric lab results to see trends here.',
              ),
            ),
          )
        else ...[
          DropdownButtonFormField<String>(
            initialValue: _analyte,
            decoration: const InputDecoration(labelText: 'Analyte'),
            items: points.keys
                .map(
                  (name) => DropdownMenuItem(
                    value: name,
                    child: Text(labels[name] ?? name),
                  ),
                )
                .toList(),
            onChanged: (value) => setState(() => _analyte = value),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: TrendChart(points: selected),
            ),
          ),
          ListTile(
            title: Text(
              '${selected.length} records · latest ${selected.last.value}',
            ),
            subtitle: Text(ranges[_analyte] ?? ''),
          ),
          if (selected.length > 1)
            Text(
              'Change since previous: ${(selected.last.value - selected[selected.length - 2].value).toStringAsFixed(2)}',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
        ],
      ],
    );
  }

  Future<void> _extractLab() async {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 2048,
      imageQuality: 85,
    );
    if (picked == null || !mounted) return;
    final stored = await widget.state.importPhoto(picked.path, prefix: 'lab');
    final bytes = await widget.state.readPhoto(stored);
    if (!mounted) return;
    final consent = await confirmAiAction(
      context,
      widget.ai,
      action: 'lab photo extraction',
      data:
          'The selected lab report photo. The provider will receive its visible health information. No token or other records.',
    );
    if (!consent) {
      await widget.state.deletePhoto(stored);
      return;
    }
    if (!mounted) return;
    setState(() => _extracting = true);
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const PopScope(
        canPop: false,
        child: Center(child: CircularProgressIndicator()),
      ),
    );
    try {
      final reply = await widget.ai.complete(
        AiRequest(
          systemPrompt:
              'Extract visible lab data only. Never infer or invent obscured values. Return JSON only: '
              '{"testType":"blood|stool|urine|ultrasound|other","title":"...",'
              '"results":[{"analyte":"...","value":"...","units":"...",'
              '"referenceRange":"...","flag":"normal|high|low|abnormal|borderline|","reviewed":false}]}. '
              'Keep value as text if non-numeric. Leave uncertain fields blank.',
          images: [AiImage(bytes)],
          prompt:
              'Extract this report into editable structured results. The user must review everything before saving.',
        ),
      );
      final initial = parseAiObject(reply.text);
      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      final saved = await showRecordEditor(
        context,
        widget.state,
        _selected,
        initial: initial,
        importedPhotos: [stored],
      );
      if (!saved) await widget.state.deletePhoto(stored);
    } catch (error) {
      if (mounted) Navigator.of(context, rootNavigator: true).pop();
      await widget.state.deletePhoto(stored);
      if (mounted) showAiError(context, error);
    } finally {
      if (mounted) setState(() => _extracting = false);
    }
  }

  Future<void> _delete(QuestEvent event) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete health record?'),
        content: Text(
          'Delete “${event.title}” and ${event.imagePaths.length} attached photo(s)? This cannot be undone.',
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
}
