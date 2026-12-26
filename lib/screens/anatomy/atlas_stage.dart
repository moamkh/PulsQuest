import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/quest_event.dart';
import 'avatar_fit.dart';

/// The atlas is drawn in a GPU texture. All input and navigation stay in Flutter.
class AtlasStage extends StatefulWidget {
  const AtlasStage({
    super.key,
    required this.shape,
    required this.linked,
    required this.onRecords,
    this.measurements = const [],
    this.initialLayer = 0,
    this.initialView = 'Front',
    this.initialProfile,
    this.initialSnapshotId,
    this.onProfileChanged,
  });
  final List<double> shape;
  final Set<String> linked;
  final ValueChanged<String> onRecords;
  final List<QuestEvent> measurements;
  final int initialLayer;
  final String initialView;
  final String? initialProfile;
  final String? initialSnapshotId;
  final ValueChanged<String>? onProfileChanged;
  @override
  State<AtlasStage> createState() => _AtlasStageState();
}

class _AtlasStageState extends State<AtlasStage> {
  static const bridge = MethodChannel('pulse/atlas');
  static const names = ['Muscles', 'Bones', 'Organs', 'Avatar'];
  static const mint = Color(0xff73f4d5);
  static const paper = Color(0xffedf1ff);
  static const dim = Color(0xffabb4cd);
  static const inks = [
    Color(0xffff9589),
    Color(0xffffdea4),
    Color(0xff77eaca),
    Color(0xffbca7ff),
  ];
  static const groupNames = {
    'surface': 'Surface muscle',
    'deep': 'Deep muscle',
    'bones': 'Skeleton',
    'organs': 'Internal anatomy',
    'skin': 'Body outline',
  };
  final hidden = <int>{};
  List<dynamic> parts = [];
  int layer = 0, selected = -1;
  int? texture;
  bool failed = false,
      deep = false,
      queued = false,
      dirty = false,
      loaded = false,
      avatarLimited = false;
  double yaw = 0, pitch = 0, zoom = 1, startZoom = 1;
  Offset pan = Offset.zero;
  Size? physical;
  bool torso = false;
  String orientation = 'Front';
  String previewProfile = 'neutral';
  String? snapshotId;
  AvatarModel? avatarModel;
  AvatarShapeAdjustment avatarShape = AvatarShapeAdjustment.zero;
  String predictionKey = '';
  final referenceCache = <String, List<double>>{};
  Set<int> get linkedParts => {
    for (int i = 0; i < parts.length; i++)
      if (linkKey(i) != null) i,
  };
  String? linkKey(int id) {
    final part = parts[id];
    for (final value in [
      part['region'],
      if (part['kind'] == 'cartilage') 'joints',
      if (part['kind'] == 'bone') 'bones',
      if (part['group'] == 'skin') 'skin',
    ]) {
      if (widget.linked.contains(value)) return value as String;
    }
    return null;
  }

  QuestEvent? get currentMeasurement {
    if (widget.measurements.isEmpty) return null;
    for (final item in widget.measurements) {
      if (item.id == snapshotId) return item;
    }
    return widget.measurements.last;
  }

  AvatarFit get currentFit => AvatarFit.fromMetadata({
    ...?currentMeasurement?.metadata,
    'avatarProfile': previewProfile,
  });

  static String profileName(String profile) => switch (profile) {
    'female' => 'Female',
    'male' => 'Male',
    _ => 'Measurements only',
  };

  String get profileLabel => profileName(previewProfile);

  @override
  void initState() {
    super.initState();
    layer = widget.initialLayer.clamp(0, 3);
    snapshotId = widget.initialSnapshotId ?? widget.measurements.lastOrNull?.id;
    previewProfile =
        widget.initialProfile ??
        currentMeasurement?.metadata['avatarProfile']?.toString() ??
        'neutral';
    setOrientation(widget.initialView);
    prepare();
  }

  Future<void> prepare() async {
    try {
      parts =
          jsonDecode(await rootBundle.loadString('assets/anatomy/atlas.json'))
              as List<dynamic>;
      AvatarModel.load().then((model) {
        avatarModel = model;
        predictionKey = '';
        if (model != null) {
          debugPrint('Avatar shape model loaded from private app files.');
        }
        if (mounted) redraw();
      });
      final handle = await bridge.invokeMethod<int>('open');
      if (!mounted) {
        if (handle != null) {
          await bridge.invokeMethod<void>('close', {'id': handle});
        }
        return;
      }
      if (handle == null) throw StateError('Missing texture');
      setState(() => texture = handle);
      redraw();
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  @override
  void didUpdateWidget(covariant AtlasStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.measurements.isNotEmpty &&
        !widget.measurements.any((item) => item.id == snapshotId)) {
      final previousProfile = previewProfile;
      snapshotId = widget.measurements.last.id;
      previewProfile =
          currentMeasurement?.metadata['avatarProfile']?.toString() ??
          'neutral';
      if (previewProfile != previousProfile) {
        widget.onProfileChanged?.call(previewProfile);
      }
    }
    redraw();
  }

  @override
  void dispose() {
    if (texture != null) bridge.invokeMethod<void>('close', {'id': texture});
    super.dispose();
  }

  void change(VoidCallback f) {
    final previousProfile = previewProfile;
    setState(f);
    redraw();
    if (previewProfile != previousProfile) {
      widget.onProfileChanged?.call(previewProfile);
    }
  }

  void setOrientation(String value) {
    orientation = value;
    yaw = switch (value) {
      'Right' => math.pi / 2,
      'Back' => math.pi,
      'Left' => -math.pi / 2,
      _ => 0,
    };
    pitch = 0;
    pan = Offset.zero;
    zoom = 1;
    torso = false;
  }

  void reset([int? index]) {
    if (index != null) layer = index;
    setOrientation('Front');
    deep = false;
    selected = -1;
    hidden.clear();
  }

  Map<String, dynamic> view() {
    final size = physical!;
    final aspect = size.aspectRatio;
    final fit = currentFit;
    final organs = layer == 2;
    final avatar = layer == 3;
    final baseCenter = organs
        ? (torso ? 1.223 : 1.275)
        : torso
        ? 1.261
        : .862;
    final center = avatar ? .89 : .86 + (baseCenter - .86) * fit.heightFactor;
    final baseSpan = organs
        ? (torso ? .54 : .975)
        : torso
        ? .87
        : 1.86;
    final span = baseSpan * fit.heightFactor;
    final minWidth = avatar
        ? .99
        : organs
        ? .31
        : torso
        ? .355
        : .715;
    return {
      'id': texture,
      'width': size.width.round(),
      'height': size.height.round(),
      'layer': layer,
      'deep': deep,
      'yaw': yaw,
      'pitch': pitch,
      'center': center,
      'span': math.max(span, minWidth / aspect) / zoom,
      'panX': pan.dx,
      'panY': pan.dy,
      'selected': selected,
      'hidden': hidden.toList(),
      'highlights': widget.linked.isEmpty ? <int>[] : linkedParts.toList(),
      'shape': widget.shape,
      'avatarProfile': fit.profile,
      'avatarTargets': fit.targets,
      'avatarScales': fit.scales,
      'avatarHeight': fit.heightFactor,
      'avatarShape': avatarShape.values,
    };
  }

  Future<List<double>> avatarReferences(String profile) async {
    final cached = referenceCache[profile];
    if (cached != null) return cached;
    final bytes = await rootBundle.load('assets/anatomy/$profile.pqa');
    final data = ByteData.sublistView(bytes);
    final references = List<double>.generate(
      12,
      (index) => data.getFloat32(12 + index * 4, Endian.little),
    );
    referenceCache[profile] = references;
    return references;
  }

  Future<void> updatePrediction() async {
    if (layer != 3) {
      avatarShape = AvatarShapeAdjustment.zero;
      return;
    }
    final fit = currentFit;
    final key = jsonEncode([
      fit.profile,
      fit.heightCm,
      fit.weightKg,
      fit.targets,
      fit.scales,
    ]);
    if (key == predictionKey) return;
    predictionKey = key;
    avatarShape = AvatarShapeAdjustment.zero;
    final model = avatarModel;
    if (model == null) return;
    final references = await avatarReferences(fit.profile);
    if (!mounted || key != predictionKey) return;
    avatarShape = model.adjust(fit, references);
  }

  Future<void> redraw() async {
    if (!mounted || failed || texture == null || physical == null) return;
    if (queued) {
      dirty = true;
      return;
    }
    queued = true;
    try {
      do {
        dirty = false;
        await updatePrediction();
        final reply = await bridge.invokeMethod<dynamic>('frame', view());
        final limited = reply is Map && reply['avatarLimited'] == true;
        if (mounted && (!loaded || avatarLimited != limited)) {
          setState(() {
            loaded = true;
            avatarLimited = limited;
          });
        }
      } while (mounted && dirty);
    } catch (_) {
      if (mounted) setState(() => failed = true);
    } finally {
      queued = false;
    }
  }

  Future<void> pick(Offset at, Size size) async {
    if (!loaded) return;
    final before = layer;
    try {
      final i = await bridge.invokeMethod<int>('pick', {
        ...view(),
        'x': at.dx / size.width,
        'y': at.dy / size.height,
      });
      if (mounted &&
          layer == before &&
          i != null &&
          i >= -1 &&
          i < parts.length) {
        change(() => selected = i);
      }
    } on PlatformException {
      if (mounted) setState(() => failed = true);
    }
  }

  Future<void> credits() async {
    final info = await rootBundle.loadString('assets/anatomy/SOURCES.md');
    if (!mounted) return;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 28),
          child: SelectableText(info, style: const TextStyle(height: 1.5)),
        ),
      ),
    );
  }

  Widget control(
    IconData icon,
    String tip,
    VoidCallback action, {
    bool active = false,
  }) {
    return IconButton(
      tooltip: tip,
      onPressed: action,
      icon: Icon(icon, color: active ? mint : paper, size: 21),
    );
  }

  Widget viewport(BuildContext context, BoxConstraints box) {
    final size = box.biggest;
    if (size.isEmpty) return const SizedBox.shrink();
    final ratio = math.min(
      MediaQuery.devicePixelRatioOf(context),
      1600.0 / size.longestSide,
    );
    final next = Size(
      (size.width * ratio).roundToDouble(),
      (size.height * ratio).roundToDouble(),
    );
    if (physical != next) {
      physical = next;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        redraw();
      });
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (d) => pick(d.localPosition, size),
          onScaleStart: (_) => startZoom = zoom,
          onScaleUpdate: (d) => change(() {
            if (d.pointerCount == 1) {
              yaw += d.focalPointDelta.dx * .012;
              pitch = (pitch + d.focalPointDelta.dy * .01).clamp(-1.35, 1.35);
              orientation = 'Custom';
            } else {
              final value = (startZoom * d.scale).clamp(.72, 8.0);
              final f = Offset(
                d.localFocalPoint.dx / size.width - .5,
                d.localFocalPoint.dy / size.height - .5,
              );
              pan =
                  f +
                  (pan -
                          f +
                          Offset(
                            d.focalPointDelta.dx / size.width,
                            d.focalPointDelta.dy / size.height,
                          )) *
                      (value / zoom);
              zoom = value;
            }
          }),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: ColoredBox(
              color: const Color(0xff151c31),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (texture != null) Texture(textureId: texture!),
                  if (!loaded || failed)
                    Center(
                      child: failed
                          ? TextButton.icon(
                              icon: const Icon(Icons.refresh),
                              label: const Text('Reload atlas'),
                              onPressed: () async {
                                final old = texture;
                                setState(() {
                                  failed = false;
                                  texture = null;
                                  loaded = false;
                                });
                                if (old != null) {
                                  await bridge.invokeMethod<void>('close', {
                                    'id': old,
                                  });
                                }
                                if (mounted) prepare();
                              },
                            )
                          : const CircularProgressIndicator(color: mint),
                    ),
                ],
              ),
            ),
          ),
        ),
        Positioned(
          left: 0,
          top: 0,
          child: control(
            Icons.info_outline_rounded,
            'Anatomy credits',
            credits,
          ),
        ),
        Positioned(
          right: 0,
          top: 0,
          child: control(
            Icons.restart_alt,
            'Reset view',
            () => change(() => reset()),
          ),
        ),
        if (layer == 3)
          Positioned(
            right: 46,
            top: 0,
            child: control(
              Icons.fullscreen,
              'Full screen avatar',
              openFullScreen,
            ),
          ),
        Positioned(
          right: 0,
          bottom: 0,
          child: Column(
            children: [
              if (hidden.isNotEmpty)
                control(
                  Icons.layers_clear_outlined,
                  'Restore hidden',
                  () => change(hidden.clear),
                  active: true,
                ),
              control(
                Icons.flip_camera_android_outlined,
                'Turn around',
                () => change(() {
                  yaw += math.pi;
                  pitch = 0;
                  pan = Offset.zero;
                }),
              ),
              if (layer != 3)
                control(
                  torso ? Icons.zoom_out_map : Icons.center_focus_strong,
                  'Torso focus',
                  () => change(() {
                    torso = !torso;
                    pan = Offset.zero;
                    zoom = 1;
                  }),
                  active: torso,
                ),
            ],
          ),
        ),
        if (layer == 0)
          Positioned(
            left: 4,
            bottom: 2,
            child: TextButton.icon(
              onPressed: () => change(() {
                deep = !deep;
                selected = -1;
              }),
              icon: Icon(
                Icons.layers_outlined,
                size: 17,
                color: deep ? mint : paper,
              ),
              label: Text(
                deep ? 'Surface' : 'Deep',
                style: TextStyle(
                  color: deep ? mint : paper,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget snapshotControls(dynamic item) {
    final measurement = currentMeasurement;
    final status = avatarLimited
        ? 'Approximate fit · correction limit reached'
        : currentFit.hasApproximateZones
        ? 'Estimated unmeasured zones'
        : item == null
        ? 'Measured snapshot'
        : item['name'] as String;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (measurement == null)
          const Text('No saved measurement snapshot')
        else
          DropdownButton<String>(
            value: measurement.id,
            isExpanded: true,
            isDense: true,
            underline: const SizedBox.shrink(),
            items: [
              for (var index = 0; index < widget.measurements.length; index++)
                DropdownMenuItem(
                  value: widget.measurements[index].id,
                  child: Text(
                    '${widget.measurements[index].date} ${widget.measurements[index].time} · #${index + 1}',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (id) => change(() {
              snapshotId = id;
              previewProfile =
                  currentMeasurement?.metadata['avatarProfile']?.toString() ??
                  'neutral';
              selected = -1;
            }),
          ),
        Text(
          status,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: avatarLimited ? inks[0] : dim, fontSize: 11),
        ),
      ],
    );
  }

  void openFullScreen() {
    final titleProfile = ValueNotifier<String>(previewProfile);
    Navigator.of(context)
        .push(
          MaterialPageRoute<void>(
            builder: (context) => Scaffold(
              backgroundColor: const Color(0xff101423),
              appBar: AppBar(
                title: ValueListenableBuilder<String>(
                  valueListenable: titleProfile,
                  builder: (context, profile, _) =>
                      Text('Avatar · ${profileName(profile)}'),
                ),
              ),
              body: SafeArea(
                child: AtlasStage(
                  shape: widget.shape,
                  measurements: widget.measurements,
                  linked: widget.linked,
                  initialLayer: 3,
                  initialView: orientation,
                  initialProfile: previewProfile,
                  initialSnapshotId: currentMeasurement?.id,
                  onProfileChanged: (profile) => titleProfile.value = profile,
                  onRecords: (region) {
                    Navigator.of(context).pop();
                    widget.onRecords(region);
                  },
                ),
              ),
            ),
          ),
        )
        .whenComplete(titleProfile.dispose);
  }

  Widget selector(String label, bool active, VoidCallback onTap) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: Semantics(
          button: true,
          selected: active,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(9),
            child: Container(
              height: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: active ? inks[3] : const Color(0xff212840),
                borderRadius: BorderRadius.circular(9),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  style: TextStyle(
                    color: active ? const Color(0xff101423) : paper,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget avatarSelectors() {
    return Column(
      children: [
        SizedBox(
          height: 34,
          child: Row(
            children: [
              const SizedBox(
                width: 66,
                child: Text('PROFILE', style: TextStyle(fontSize: 11)),
              ),
              for (final (value, label) in [
                ('neutral', 'Measurements only'),
                ('female', 'Female'),
                ('male', 'Male'),
              ])
                selector(
                  label,
                  previewProfile == value,
                  () => change(() => previewProfile = value),
                ),
            ],
          ),
        ),
        SizedBox(
          height: 34,
          child: Row(
            children: [
              SizedBox(
                width: 66,
                child: Text(
                  'VIEW\n$orientation',
                  style: const TextStyle(fontSize: 10),
                ),
              ),
              for (final name in ['Front', 'Right', 'Back', 'Left', 'Fit'])
                selector(
                  name,
                  name != 'Fit' && orientation == name,
                  () => change(
                    () => setOrientation(name == 'Fit' ? 'Front' : name),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final item = selected < 0 ? null : parts[selected];
    final link = item == null ? null : linkKey(selected);
    final color = inks[layer];
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Column(
        children: [
          Row(
            children: [
              for (int i = 0; i < names.length; i++)
                Expanded(
                  child: Semantics(
                    selected: layer == i,
                    button: true,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(13),
                      onTap: () => change(() => reset(i)),
                      child: Container(
                        height: 44,
                        margin: const EdgeInsets.symmetric(
                          horizontal: 2,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(13),
                          color: layer == i ? inks[i] : const Color(0xff212840),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          names[i],
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: i == layer ? const Color(0xff101423) : paper,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (layer == 3) avatarSelectors(),
          Expanded(child: LayoutBuilder(builder: viewport)),
          SizedBox(
            height: layer == 3 ? 64 : 76,
            child: Row(
              children: [
                if (layer != 3)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Icon(
                      item == null ? Icons.touch_app_outlined : Icons.adjust,
                      color: item == null ? color : mint,
                      size: 24,
                    ),
                  ),
                Expanded(
                  child: layer == 3
                      ? snapshotControls(item)
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              item == null
                                  ? 'Tap a structure'
                                  : item['name'] as String,
                              style: const TextStyle(
                                color: paper,
                                fontWeight: FontWeight.w700,
                                fontSize: 16,
                                height: 1.12,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              item == null
                                  ? 'Drag to rotate  ·  Pinch to zoom'
                                  : link == null
                                  ? groupNames[item['group']]!
                                  : 'View linked records',
                              style: TextStyle(
                                color: link == null ? dim : mint,
                                fontSize: 12.5,
                              ),
                            ),
                          ],
                        ),
                ),
                if (link != null)
                  control(
                    Icons.receipt_long_outlined,
                    'Linked records',
                    () => widget.onRecords(link),
                    active: true,
                  ),
                if (item != null) ...[
                  control(
                    Icons.visibility_off_outlined,
                    'Hide structure',
                    () => change(() {
                      hidden.add(selected);
                      selected = -1;
                    }),
                  ),
                  control(
                    Icons.close,
                    'Clear selection',
                    () => change(() => selected = -1),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
