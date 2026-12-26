import 'package:flutter/material.dart';

import '../models/quest_event.dart';
import '../services/ai_service.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/pixel_art.dart';
import 'anatomy/anatomy_screen.dart';
import 'body/body_screen.dart';
import 'food/food_screen.dart';
import 'food/nutrition.dart';
import 'general/general_screen.dart';
import 'settings/settings_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.state, required this.ai});
  final AppState state;
  final AiService ai;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListenableBuilder(
          listenable: state,
          builder: (context, _) => LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxHeight < 700;
              final content = Column(
                children: [
                  if (state.lastError != null)
                    Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(10),
                      color: QuestColors.danger.withValues(alpha: .12),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              state.lastError!,
                              maxLines: 3,
                              style: const TextStyle(fontSize: 11),
                            ),
                          ),
                          if (state.loadFailed)
                            TextButton(
                              onPressed: state.retryLoad,
                              child: const Text('Retry'),
                            ),
                        ],
                      ),
                    ),
                  _Header(state: state, ai: ai, compact: compact),
                  SizedBox(height: compact ? 8 : 12),
                  _LevelQuest(state: state, compact: compact),
                  SizedBox(height: compact ? 10 : 16),
                  if (compact && constraints.maxHeight < 590)
                    Expanded(
                      child: SingleChildScrollView(
                        child: _panels(context, false),
                      ),
                    )
                  else
                    Expanded(child: _panels(context, true)),
                ],
              );
              return Padding(
                padding: EdgeInsets.fromLTRB(16, compact ? 8 : 12, 16, 12),
                child: content,
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _panels(BuildContext context, bool expanded) {
    final general = state.events
        .where((event) => event.section == QuestSection.general)
        .toList();
    final unresolved = general
        .where(
          (event) =>
              event.type == 'symptom' && event.metadata['resolved'] != true,
        )
        .length;
    final today = state.eventsForDay(DateTime.now(), QuestSection.body);
    final workouts = today
        .where((event) => const {'workout', 'cardio'}.contains(event.type))
        .toList();
    final meals = state
        .eventsForDay(DateTime.now(), QuestSection.food)
        .where((event) => const {'meal', 'plannedMeal'}.contains(event.type))
        .toList();
    final kcal = consumedTotals(meals).kcal;
    final panels = [
      _QuestPanel(
        title: 'General',
        subtitle: 'Records & care',
        count: '$unresolved open · ${general.length} records',
        color: QuestColors.mint,
        sprite: PixelSprite.heartBottle,
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => GeneralScreen(
              state: state,
              ai: ai,
              bodyMap: AnatomyView(state: state, ai: ai, embedded: true),
            ),
          ),
        ),
      ),
      _QuestPanel(
        title: 'Body',
        subtitle: 'Train & transform',
        count:
            '${workouts.where((event) => event.done).length}/${workouts.length} today · $levelLabel',
        color: QuestColors.lavender,
        sprite: PixelSprite.dumbbell,
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => BodyScreen(
              state: state,
              ai: ai,
              anatomy: AnatomyView(state: state, ai: ai, embedded: true),
            ),
          ),
        ),
      ),
      _QuestPanel(
        title: 'Food',
        subtitle: 'Fuel & recover',
        count:
            '${meals.where((event) => event.done).length}/${meals.length} eaten · ${kcal.round()} kcal',
        color: QuestColors.apricot,
        sprite: PixelSprite.bento,
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => FoodScreen(state: state, ai: ai),
          ),
        ),
      ),
    ];
    if (!expanded) {
      return Column(
        children: [
          for (final panel in panels)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: SizedBox(height: 160, child: panel),
            ),
        ],
      );
    }
    return Column(
      children: [
        for (var index = 0; index < panels.length; index++) ...[
          if (index > 0) const SizedBox(height: 12),
          Expanded(child: panels[index]),
        ],
      ],
    );
  }

  String get levelLabel => '${state.streak} day streak';
}

class _Header extends StatelessWidget {
  const _Header({required this.state, required this.ai, required this.compact});
  final AppState state;
  final AiService ai;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: compact ? 48 : 58,
      child: Row(
        children: [
          SizedBox(
            width: compact ? 43 : 50,
            child: const PixelArt(PixelSprite.pulseMark),
          ),
          const SizedBox(width: 8),
          const Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'PULSE QUEST',
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 22,
                    height: 1,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.2,
                  ),
                ),
                SizedBox(height: 5),
                Text(
                  'YOUR EVERYDAY ADVENTURE',
                  maxLines: 1,
                  style: TextStyle(
                    color: QuestColors.muted,
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.1,
                  ),
                ),
              ],
            ),
          ),
          IconButton.filledTonal(
            tooltip: 'AI and privacy settings',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => SettingsScreen(state: state, ai: ai),
              ),
            ),
            icon: const Icon(Icons.settings_rounded),
          ),
        ],
      ),
    );
  }
}

class _LevelQuest extends StatelessWidget {
  const _LevelQuest({required this.state, required this.compact});
  final AppState state;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: compact ? 61 : 70,
      child: Row(
        children: [
          Container(
            width: compact ? 54 : 62,
            height: compact ? 54 : 62,
            decoration: BoxDecoration(
              color: QuestColors.lavender.withValues(alpha: .14),
              border: Border.all(color: QuestColors.lavender, width: 2),
              borderRadius: BorderRadius.circular(17),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  '${state.level}',
                  style: const TextStyle(
                    fontSize: 24,
                    height: 1,
                    fontWeight: FontWeight.w900,
                    color: QuestColors.lavender,
                  ),
                ),
                const Text(
                  'LEVEL',
                  style: TextStyle(fontSize: 8, fontWeight: FontWeight.w800),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${state.xp} XP',
                        style: const TextStyle(fontWeight: FontWeight.w900),
                      ),
                    ),
                    Text(
                      '${250 - state.levelProgress} TO NEXT',
                      style: const TextStyle(
                        color: QuestColors.muted,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: state.levelProgress / 250,
                    minHeight: 10,
                    backgroundColor: QuestColors.raised,
                    color: QuestColors.lavender,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  '${state.streak} day streak · ${state.completedCount} quests complete',
                  maxLines: 1,
                  style: const TextStyle(
                    color: QuestColors.muted,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _QuestPanel extends StatefulWidget {
  const _QuestPanel({
    required this.title,
    required this.subtitle,
    required this.count,
    required this.color,
    required this.sprite,
    required this.onTap,
  });
  final String title;
  final String subtitle;
  final String count;
  final Color color;
  final PixelSprite sprite;
  final VoidCallback onTap;

  @override
  State<_QuestPanel> createState() => _QuestPanelState();
}

class _QuestPanelState extends State<_QuestPanel> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '${widget.title}. ${widget.subtitle}. ${widget.count}',
      child: AnimatedScale(
        scale: _pressed ? .98 : 1,
        duration: const Duration(milliseconds: 100),
        child: Material(
          color: QuestColors.panel,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
            side: BorderSide(color: widget.color.withValues(alpha: .32)),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: widget.onTap,
            onHighlightChanged: (value) => setState(() => _pressed = value),
            child: Stack(
              children: [
                Positioned(
                  right: -25,
                  top: -35,
                  child: Container(
                    width: 140,
                    height: 140,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: widget.color.withValues(alpha: .055),
                    ),
                  ),
                ),
                Positioned(
                  right: 4,
                  top: 6,
                  bottom: 4,
                  width: 155,
                  child: PixelArt(widget.sprite, color: widget.color),
                ),
                Positioned.fill(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(18, 16, 142, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.title,
                          style: const TextStyle(
                            fontSize: 30,
                            height: 1,
                            fontWeight: FontWeight.w900,
                            letterSpacing: -.8,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          widget.subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: QuestColors.muted,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          widget.count,
                          maxLines: 2,
                          style: TextStyle(
                            color: widget.color,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 7),
                        Row(
                          children: [
                            Text(
                              'ENTER',
                              style: TextStyle(
                                color: widget.color,
                                fontSize: 9,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 1,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Icon(
                              Icons.arrow_forward_rounded,
                              color: widget.color,
                              size: 15,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
