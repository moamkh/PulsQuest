import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/quest_event.dart';
import '../state/app_state.dart';
import '../theme.dart';

enum CalendarView { week, month, year }

List<DateTime> monthCalendarDays(DateTime month) {
  final first = DateTime(month.year, month.month);
  final leading = first.weekday - DateTime.monday;
  return List.generate(42, (index) => addCivilDays(first, index - leading));
}

class QuestCalendar extends StatefulWidget {
  const QuestCalendar({
    super.key,
    required this.state,
    required this.section,
    required this.selectedDay,
    required this.onSelected,
    this.initialView = CalendarView.week,
  });
  final AppState state;
  final QuestSection section;
  final DateTime selectedDay;
  final ValueChanged<DateTime> onSelected;
  final CalendarView initialView;

  @override
  State<QuestCalendar> createState() => _QuestCalendarState();
}

class _QuestCalendarState extends State<QuestCalendar> {
  late DateTime _selected;
  late DateTime _visible;
  late CalendarView _view;

  @override
  void initState() {
    super.initState();
    _selected = _day(widget.selectedDay);
    _visible = _selected;
    _view = widget.initialView;
  }

  @override
  void didUpdateWidget(QuestCalendar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedDay != widget.selectedDay) {
      _selected = _day(widget.selectedDay);
      _visible = _selected;
    }
  }

  static DateTime _day(DateTime value) => civilDate(value);

  void _select(DateTime day) {
    setState(() => _selected = _day(day));
    widget.onSelected(_selected);
  }

  void _move(int direction) {
    setState(
      () => _visible = switch (_view) {
        CalendarView.week => addCivilDays(_visible, direction * 7),
        CalendarView.month => DateTime(
          _visible.year,
          _visible.month + direction,
        ),
        CalendarView.year => DateTime(
          _visible.year + direction,
          _visible.month,
        ),
      },
    );
  }

  List<QuestEvent> _events(DateTime day) =>
      widget.state.eventsForDay(day, widget.section);

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.state,
      builder: (context, _) => Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      switch (_view) {
                        CalendarView.year => DateFormat.y().format(_visible),
                        _ => DateFormat.yMMMM().format(_visible),
                      },
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  PopupMenuButton<CalendarView>(
                    tooltip: 'Calendar view',
                    initialValue: _view,
                    onSelected: (view) => setState(() => _view = view),
                    itemBuilder: (_) => CalendarView.values
                        .map(
                          (view) => PopupMenuItem(
                            value: view,
                            child: Text(view.name),
                          ),
                        )
                        .toList(),
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Text(
                        _view.name.toUpperCase(),
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Previous ${_view.name}',
                    onPressed: () => _move(-1),
                    icon: const Icon(Icons.chevron_left),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Next ${_view.name}',
                    onPressed: () => _move(1),
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () {
                    final today = _day(DateTime.now());
                    setState(() => _visible = today);
                    _select(today);
                  },
                  child: const Text('Today'),
                ),
              ),
              switch (_view) {
                CalendarView.week => _week(),
                CalendarView.month => _month(),
                CalendarView.year => _year(),
              },
            ],
          ),
        ),
      ),
    );
  }

  Widget _week() {
    final monday = addCivilDays(_visible, 1 - _visible.weekday);
    return Row(
      children: List.generate(7, (index) {
        final day = addCivilDays(monday, index);
        return Expanded(child: _dayButton(day, compact: true));
      }),
    );
  }

  Widget _month() {
    final days = monthCalendarDays(_visible);
    return Column(
      children: [
        Row(
          children: ['M', 'T', 'W', 'T', 'F', 'S', 'S']
              .map(
                (label) => Expanded(
                  child: Center(
                    child: Text(
                      label,
                      style: TextStyle(color: QuestColors.muted, fontSize: 10),
                    ),
                  ),
                ),
              )
              .toList(),
        ),
        const SizedBox(height: 5),
        GridView.count(
          crossAxisCount: 7,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          childAspectRatio: .8,
          children: days
              .map(
                (day) => _dayButton(day, outside: day.month != _visible.month),
              )
              .toList(),
        ),
      ],
    );
  }

  Widget _dayButton(
    DateTime day, {
    bool compact = false,
    bool outside = false,
  }) {
    final events = _events(day);
    final done = events.where((event) => event.done).length;
    final selected = QuestEvent.isoDate(day) == QuestEvent.isoDate(_selected);
    final today = QuestEvent.isoDate(day) == QuestEvent.isoDate(DateTime.now());
    return Semantics(
      button: true,
      selected: selected,
      label:
          '${DateFormat.yMMMd().format(day)}, ${events.length} entries, $done completed',
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => _select(day),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          margin: const EdgeInsets.all(2),
          padding: EdgeInsets.symmetric(vertical: compact ? 8 : 4),
          decoration: BoxDecoration(
            color: selected
                ? Theme.of(context).colorScheme.primary
                : Colors.transparent,
            border: today && !selected
                ? Border.all(color: Theme.of(context).colorScheme.primary)
                : null,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (compact)
                Text(
                  DateFormat.E().format(day).substring(0, 1),
                  style: TextStyle(
                    color: selected ? QuestColors.ink : QuestColors.muted,
                    fontSize: 9,
                  ),
                ),
              Text(
                '${day.day}',
                style: TextStyle(
                  fontSize: compact ? 15 : 12,
                  fontWeight: FontWeight.w800,
                  color: selected
                      ? QuestColors.ink
                      : outside
                      ? QuestColors.muted.withValues(alpha: .35)
                      : null,
                ),
              ),
              const SizedBox(height: 3),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < events.length.clamp(0, 3); i++)
                    Container(
                      width: 4,
                      height: 4,
                      margin: const EdgeInsets.symmetric(horizontal: 1),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: events[i].done
                            ? QuestColors.mint
                            : selected
                            ? QuestColors.ink
                            : QuestColors.apricot,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _year() {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        childAspectRatio: 1.25,
        mainAxisSpacing: 4,
        crossAxisSpacing: 4,
      ),
      itemCount: 12,
      itemBuilder: (context, index) {
        final month = DateTime(_visible.year, index + 1);
        final days = monthCalendarDays(month);
        return InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => setState(() {
            _visible = month;
            _view = CalendarView.month;
          }),
          child: Padding(
            padding: const EdgeInsets.all(5),
            child: Column(
              children: [
                Text(
                  DateFormat.MMM().format(month),
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Expanded(
                  child: GridView.count(
                    crossAxisCount: 7,
                    physics: const NeverScrollableScrollPhysics(),
                    children: days.map((day) {
                      final count = day.month == month.month
                          ? _events(day).length
                          : 0;
                      return Container(
                        margin: const EdgeInsets.all(1),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(1),
                          color: count == 0
                              ? QuestColors.raised
                              : Theme.of(
                                  context,
                                ).colorScheme.primary.withValues(
                                  alpha: (count / 4).clamp(.3, 1),
                                ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
