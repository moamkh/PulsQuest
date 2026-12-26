import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../models/quest_event.dart';
import '../../services/ai_contract.dart';
import '../../state/app_state.dart';
import '../../theme.dart';
import '../../widgets/ai_consent.dart';
import '../../widgets/ai_summary.dart';
import '../general/region_links.dart';
import 'atlas_stage.dart';
import 'progress_editors.dart';

class AnatomyView extends StatefulWidget {
  const AnatomyView({
    super.key,
    required this.state,
    required this.ai,
    this.embedded = false,
  });
  final AppState state;
  final AiClient ai;
  final bool embedded;

  @override
  State<AnatomyView> createState() => _AnatomyViewState();
}

class _AnatomyViewState extends State<AnatomyView> {
  String? _selectedRegion;
  String _photoAngle = 'front';

  static const _angles = ['front', 'back', 'left', 'right', '45°'];

  List<QuestEvent> get _bodyEvents =>
      widget.state.events
          .where((event) => event.section == QuestSection.body)
          .toList()
        ..sort((a, b) {
          final byTime = '${a.date}${a.time}'.compareTo('${b.date}${b.time}');
          return byTime != 0
              ? byTime
              : widget.state.events
                    .indexOf(a)
                    .compareTo(widget.state.events.indexOf(b));
        });

  QuestEvent? get _latestMeasurement =>
      _bodyEvents.where((event) => event.type == 'measurement').lastOrNull;

  Map<String, List<QuestEvent>> get _links {
    final links = linkedRegions(widget.state);
    for (final event in _bodyEvents.where((event) => event.type == 'pain')) {
      links
          .putIfAbsent(
            event.metadata['region']?.toString() ?? 'other',
            () => [],
          )
          .add(event);
    }
    return links;
  }

  @override
  Widget build(BuildContext context) {
    final content = DefaultTabController(
      length: 3,
      child: Column(
        children: [
          Container(
            color: QuestColors.ink,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                const Expanded(
                  child: TabBar(
                    tabs: [
                      Tab(text: '3D atlas'),
                      Tab(text: 'Progress'),
                      Tab(text: 'Photos'),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'AI Body progress summary',
                  onPressed: () => showSectionSummary(
                    context,
                    widget.ai,
                    QuestSection.body,
                    _bodyEvents,
                  ),
                  icon: const Icon(Icons.auto_awesome_outlined),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListenableBuilder(
              listenable: widget.state,
              builder: (context, _) =>
                  TabBarView(children: [_atlas(), _progress(), _photos()]),
            ),
          ),
        ],
      ),
    );
    if (widget.embedded) return content;
    return Scaffold(
      appBar: AppBar(title: const Text('3D anatomy')),
      body: SafeArea(child: content),
    );
  }

  Widget _atlas() {
    final measurement = _latestMeasurement;
    final height =
        (measurement?.metadata['heightCm'] as num?)?.toDouble() ?? 170;
    final weight =
        (measurement?.metadata['weightKg'] as num?)?.toDouble() ?? 70;
    final heightScale = (height / 170).clamp(.85, 1.2);
    final expected = 70 * height / 170;
    final widthScale = math
        .sqrt((weight / expected).clamp(.65, 1.6))
        .clamp(.82, 1.22);
    final fat = (measurement?.metadata['fatPercent'] as num?)?.toDouble();
    final muscle = (measurement?.metadata['muscleMassKg'] as num?)?.toDouble();
    final fatScale = fat == null
        ? 1.0
        : math.sqrt((fat / 25).clamp(.65, 1.8)).clamp(.9, 1.18);
    final expectedMuscle = 30 * height / 170;
    final muscleScale = muscle == null
        ? 1.0
        : math.sqrt((muscle / expectedMuscle).clamp(.7, 1.5)).clamp(.9, 1.15);
    return AtlasStage(
      shape: [widthScale, heightScale, fatScale, muscleScale],
      measurements: _bodyEvents
          .where((event) => event.type == 'measurement')
          .toList(),
      linked: _links.keys.toSet(),
      onRecords: (region) {
        setState(() => _selectedRegion = region);
        showModalBottomSheet<void>(
          context: context,
          showDragHandle: true,
          isScrollControlled: true,
          builder: (context) => SafeArea(child: _regionInspector(360)),
        );
      },
    );
  }

  Widget _regionInspector(double height) {
    final region = _selectedRegion;
    final linked = region == null
        ? const <QuestEvent>[]
        : _links[region] ?? const [];
    return Container(
      height: height,
      width: double.infinity,
      margin: const EdgeInsets.all(12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: QuestColors.panel,
        borderRadius: BorderRadius.circular(16),
      ),
      child: region == null
          ? const Center(
              child: Text(
                'Apricot regions have linked notes, reviewed flags, or pain logs. Tap to see why.',
                textAlign: TextAlign.center,
                style: TextStyle(color: QuestColors.muted),
              ),
            )
          : ListView(
              children: [
                Text(
                  region.toUpperCase(),
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    color: QuestColors.mint,
                  ),
                ),
                if (linked.isEmpty)
                  const Text(
                    'No linked records. This is an anatomical view, not a diagnosis.',
                  )
                else
                  for (final event in linked) ...[
                    const SizedBox(height: 5),
                    Text(
                      event.type == 'pain'
                          ? '${event.date}: ${event.metadata['category']} pain, severity ${event.metadata['severity']}/10. Your pain log is linked here.'
                          : regionLinkReason(region, event),
                    ),
                    TextButton(
                      onPressed: () => showDialog<void>(
                        context: context,
                        builder: (context) => AlertDialog(
                          title: Text(event.title),
                          content: SingleChildScrollView(
                            child: Text(
                              '${event.date} ${event.time}\n\n${event.details}\n\n'
                              'Discuss this record with a qualified clinician when appropriate.',
                            ),
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(context),
                              child: const Text('Close'),
                            ),
                          ],
                        ),
                      ),
                      child: Text('Open linked record: ${event.title}'),
                    ),
                  ],
              ],
            ),
    );
  }

  Widget _progress() {
    final logs =
        _bodyEvents
            .where(
              (event) => const {
                'measurement',
                'estimate',
                'pain',
              }.contains(event.type),
            )
            .toList()
          ..sort((a, b) => b.date.compareTo(a.date));
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Wrap(
            spacing: 8,
            children: [
              FilledButton.icon(
                onPressed: () => showMeasurementEditor(context, widget.state),
                icon: const Icon(Icons.straighten),
                label: const Text('Measurement'),
              ),
              OutlinedButton.icon(
                onPressed: () => showPainEditor(context, widget.state),
                icon: const Icon(Icons.spatial_audio_off_outlined),
                label: const Text('Pain'),
              ),
            ],
          ),
        ),
        Expanded(
          child: logs.isEmpty
              ? const Center(
                  child: Text('No measurements, estimates, or pain logs yet.'),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 20),
                  itemCount: logs.length,
                  itemBuilder: (context, index) {
                    final event = logs[index];
                    final data = event.metadata;
                    return Card(
                      child: ListTile(
                        title: Text(event.title),
                        subtitle: Text(switch (event.type) {
                          'measurement' =>
                            '${data['heightCm']} cm · ${data['weightKg']} kg\n'
                                'Fat ${data['fatPercent'] ?? '—'}% · muscle ${data['muscleMassKg'] ?? '—'} kg\n'
                                'Bone density ${data['boneDensity'] ?? '—'} ${data['boneDensityUnit'] ?? ''}',
                          'estimate' =>
                            'AI ESTIMATE · NOT MEASURED\nFat ${data['fatMin']}–${data['fatMax']}% · '
                                'muscle ${data['muscleMin']}–${data['muscleMax']} kg\n${data['uncertainty']}',
                          _ =>
                            '${event.date} · ${data['category']} · ${data['severity']}/10\n${event.details}',
                        }),
                        trailing: IconButton(
                          tooltip: 'Delete progress entry',
                          onPressed: () => widget.state.deleteEvent(event.id),
                          icon: const Icon(Icons.delete_outline),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _photos() {
    final photos = _bodyEvents
        .where((event) => event.type == 'progressPhoto')
        .toList();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: _photoAngle,
                  decoration: const InputDecoration(
                    labelText: 'View for optional AI estimate',
                  ),
                  items: _angles
                      .map(
                        (angle) =>
                            DropdownMenuItem(value: angle, child: Text(angle)),
                      )
                      .toList(),
                  onChanged: (value) =>
                      setState(() => _photoAngle = value ?? 'front'),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filledTonal(
                tooltip: 'AI rough fat and muscle ranges',
                onPressed: () => _estimate(photos),
                icon: const Icon(Icons.auto_awesome_outlined),
              ),
            ],
          ),
        ),
        Expanded(
          child: GridView.count(
            crossAxisCount: 2,
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 20),
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            childAspectRatio: .95,
            children: _angles.map((angle) {
              final event = photos
                  .where((photo) => photo.metadata['angle'] == angle)
                  .lastOrNull;
              return Card(
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () =>
                      event == null ? _addPhoto(angle) : _reviewPhoto(event),
                  onLongPress: event == null
                      ? null
                      : () => _confirmDeletePhoto(event),
                  child: Column(
                    children: [
                      Expanded(
                        child: event == null
                            ? const Center(
                                child: Icon(
                                  Icons.add_a_photo_outlined,
                                  size: 32,
                                ),
                              )
                            : FutureBuilder(
                                future: widget.state.readPhoto(
                                  event.imagePaths.first,
                                ),
                                builder: (context, snapshot) => snapshot.hasData
                                    ? Image.memory(
                                        snapshot.data!,
                                        width: double.infinity,
                                        fit: BoxFit.cover,
                                      )
                                    : const Center(
                                        child: CircularProgressIndicator(),
                                      ),
                              ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(8),
                        child: Text(
                          '$angle · ${event == null ? 'add' : 'review · long-press delete'}',
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }

  Future<void> _addPhoto(String angle) async {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 2048,
      imageQuality: 85,
    );
    if (picked == null) return;
    final stored = await widget.state.importPhoto(
      picked.path,
      prefix: 'progress',
    );
    final old = _bodyEvents
        .where(
          (event) =>
              event.type == 'progressPhoto' && event.metadata['angle'] == angle,
        )
        .lastOrNull;
    await widget.state.addEvent(
      QuestEvent(
        id: widget.state.newId('progress-photo'),
        section: QuestSection.body,
        date: QuestEvent.isoDate(DateTime.now()),
        time: '12:00',
        title: '$angle progress photo',
        details: 'Private encrypted progress photo',
        type: 'progressPhoto',
        metadata: {'angle': angle},
        imagePaths: [stored],
      ),
    );
    if (old != null) await widget.state.deleteEvent(old.id);
  }

  Future<void> _reviewPhoto(QuestEvent event) async {
    final bytes = await widget.state.readPhoto(event.imagePaths.first);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(event.title),
        content: Image.memory(bytes),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _confirmDeletePhoto(event);
            },
            child: const Text('Delete photo'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _addPhoto(event.metadata['angle'].toString());
            },
            child: const Text('Replace'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmDeletePhoto(QuestEvent event) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete progress photo?'),
        content: Text(
          'Permanently delete the ${event.metadata['angle']} encrypted photo? This cannot be undone.',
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

  Future<void> _estimate(List<QuestEvent> photos) async {
    final measurement = _latestMeasurement;
    final photo = photos
        .where((event) => event.metadata['angle'] == _photoAngle)
        .lastOrNull;
    if (measurement == null || photo == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Add a measured height/weight and a photo for this view first.',
          ),
        ),
      );
      return;
    }
    final height = (measurement.metadata['heightCm'] as num).toDouble();
    final weight = (measurement.metadata['weightKg'] as num).toDouble();
    if (!await confirmAiAction(
      context,
      widget.ai,
      action: 'rough visual body-composition estimate',
      data:
          'The selected $_photoAngle progress photo plus measured height $height cm and weight $weight kg. No bone-density request.',
    )) {
      return;
    }
    if (!mounted) return;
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
              'You may decline visual body-composition estimation. If you can respond, give broad uncertain ranges only. '
              'Never estimate bone density. Do not make health judgments. Return JSON only: '
              '{"declined":false,"fatMin":0,"fatMax":0,"muscleMin":0,"muscleMax":0,"uncertainty":"..."} '
              'or {"declined":true,"uncertainty":"reason"}. Muscle range must be explicitly rough and may be declined independently.',
          images: [
            AiImage(await widget.state.readPhoto(photo.imagePaths.first)),
          ],
          prompt:
              'Measured height: $height cm. Measured weight: $weight kg. View: $_photoAngle. '
              'Estimate only broad fat percentage and muscle mass ranges if permitted; include substantial uncertainty.',
        ),
      );
      final initial = parseAiObject(reply.text);
      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      if (initial['declined'] == true) {
        await showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('AI declined an estimate'),
            content: Text(
              initial['uncertainty']?.toString() ??
                  'A visual estimate was not available.',
            ),
            actions: [
              FilledButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('OK'),
              ),
            ],
          ),
        );
        return;
      }
      await saveAiEstimate(context, widget.state, initial, height, weight);
    } catch (error) {
      if (mounted) Navigator.of(context, rootNavigator: true).pop();
      if (mounted) showAiError(context, error);
    }
  }
}
