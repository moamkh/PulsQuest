import 'dart:math' as math;
import 'dart:ui' as ui show TextDirection;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../theme.dart';

class TrendPoint {
  const TrendPoint(this.date, this.value, this.range);
  final DateTime date;
  final double value;
  final String range;
}

class TrendChart extends StatelessWidget {
  const TrendChart({super.key, required this.points});
  final List<TrendPoint> points;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _TrendPainter(points),
      child: const SizedBox(height: 210, width: double.infinity),
    );
  }
}

class _TrendPainter extends CustomPainter {
  const _TrendPainter(this.points);
  final List<TrendPoint> points;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;
    const left = 42.0;
    const bottom = 28.0;
    final width = size.width - left - 12;
    final height = size.height - bottom - 12;
    final values = points.map((point) => point.value);
    var minimum = values.reduce(math.min);
    var maximum = values.reduce(math.max);
    final padding = math.max((maximum - minimum) * .15, 1.0);
    minimum -= padding;
    maximum += padding;
    Offset position(int index) {
      final x =
          left +
          (points.length == 1
              ? width / 2
              : width * index / (points.length - 1));
      final y =
          12 +
          height * (1 - (points[index].value - minimum) / (maximum - minimum));
      return Offset(x, y);
    }

    final grid = Paint()..color = QuestColors.outline;
    final labelStyle = const TextStyle(color: QuestColors.muted, fontSize: 10);
    for (var index = 0; index < 4; index++) {
      final y = 12 + height * index / 3;
      canvas.drawLine(Offset(left, y), Offset(size.width - 12, y), grid);
      final value = maximum - (maximum - minimum) * index / 3;
      final painter = TextPainter(
        text: TextSpan(text: value.toStringAsFixed(1), style: labelStyle),
        textDirection: ui.TextDirection.ltr,
      )..layout(maxWidth: 38);
      painter.paint(canvas, Offset(0, y - 6));
    }
    final line = Paint()
      ..color = QuestColors.mint
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke;
    final path = Path()..moveTo(position(0).dx, position(0).dy);
    for (var index = 1; index < points.length; index++) {
      path.lineTo(position(index).dx, position(index).dy);
    }
    canvas.drawPath(path, line);
    for (var index = 0; index < points.length; index++) {
      canvas.drawCircle(position(index), 5, Paint()..color = QuestColors.ink);
      canvas.drawCircle(position(index), 3, Paint()..color = QuestColors.mint);
    }
    for (final index in {0, points.length - 1}) {
      final painter = TextPainter(
        text: TextSpan(
          text: DateFormat.Md().format(points[index].date),
          style: labelStyle,
        ),
        textDirection: ui.TextDirection.ltr,
      )..layout();
      final x = (position(index).dx - painter.width / 2).clamp(
        0.0,
        size.width - painter.width,
      );
      painter.paint(canvas, Offset(x, size.height - 18));
    }
  }

  @override
  bool shouldRepaint(_TrendPainter oldDelegate) => oldDelegate.points != points;
}
