import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';

enum PixelSprite { heartBottle, dumbbell, bento, pulseMark }

class PixelArt extends StatelessWidget {
  const PixelArt(this.sprite, {super.key, this.color = QuestColors.mint});
  final PixelSprite sprite;
  final Color color;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _PixelPainter(sprite, color), size: Size.infinite);
}

class _PixelPainter extends CustomPainter {
  const _PixelPainter(this.sprite, this.color);
  final PixelSprite sprite;
  final Color color;

  static const _sprites = <PixelSprite, List<String>>{
    PixelSprite.heartBottle: [
      '......hhhh......',
      '.....hwwwwh.....',
      '......llll......',
      '.....l....l.....',
      '....ll.dd.ll....',
      '...l..d..d..l...',
      '..gl.ddppdd.l...',
      '..g..dppppd.l...',
      '..g..dppppd.l...',
      '..g...dppd..l...',
      '..g....dd...l...',
      '..g.........l...',
      '...g.......l....',
      '....gggggg......',
    ],
    PixelSprite.dumbbell: [
      '................',
      '................',
      '...pp......pp...',
      '..pppp....pppp..',
      '.pppppssssppppp.',
      '.pppppwwwwppppp.',
      '.pppppssssppppp.',
      '..pppp....pppp..',
      '...pp......pp...',
      '................',
      '................',
      '................',
      '................',
      '................',
    ],
    PixelSprite.bento: [
      '................',
      '.....k....k.....',
      '......ssss......',
      '....syyyywws....',
      '..sssywyywwws...',
      '..syyyywwwyys...',
      '..sbbbbbbbbbbs..',
      '.sgggrrrooooggs.',
      '.sgggrrrooooggs.',
      '..ssssssssssss..',
      '...ssssssssss...',
      '.....ssssss.....',
      '................',
      '................',
    ],
    PixelSprite.pulseMark: [
      '................',
      '...dd....dd.....',
      '..dppd..dppd....',
      '.dppppddppppd...',
      '.dppppppppppd...',
      '..dppppppppd....',
      '...dppppppd.....',
      '....dppppd......',
      '.....dppd.......',
      '......dd........',
      '................',
      '................',
      '................',
      '................',
    ],
  };

  @override
  void paint(Canvas canvas, Size size) {
    final pattern = Paint()..color = color.withValues(alpha: .07);
    for (var y = 0.0; y < size.height; y += 18) {
      for (var x = (y ~/ 18 % 2) * 9.0; x < size.width; x += 18) {
        canvas.drawRect(Rect.fromLTWH(x, y, 3, 3), pattern);
      }
    }
    if (sprite == PixelSprite.pulseMark) {
      final pulse = Paint()
        ..color = color
        ..strokeWidth = math.max(2, size.width * .06)
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.miter;
      canvas.drawPath(
        Path()
          ..moveTo(0, size.height * .65)
          ..lineTo(size.width * .2, size.height * .65)
          ..lineTo(size.width * .33, size.height * .42)
          ..lineTo(size.width * .45, size.height * .82)
          ..lineTo(size.width * .58, size.height * .58)
          ..lineTo(size.width, size.height * .58),
        pulse,
      );
    }
    final rows = _sprites[sprite]!;
    final cell = math.min(size.width / 18, size.height / 16);
    final left = (size.width - rows.first.length * cell) / 2;
    final top = (size.height - rows.length * cell) / 2;
    final colors = <String, Color>{
      'd': const Color(0xFFE8497E),
      'p': color,
      'h': const Color(0xFF8189A8),
      'w': const Color(0xFFF4F6FF),
      'l': const Color(0xFF8DD9E8),
      'g': const Color(0xFF397F91),
      's': const Color(0xFFAAB2CA),
      'k': const Color(0xFFFFD78C),
      'y': const Color(0xFFFFD85E),
      'b': const Color(0xFF573C48),
      'r': const Color(0xFFFF6D76),
      'o': const Color(0xFFFFB270),
    };
    final shadow = Paint()..color = Colors.black.withValues(alpha: .38);
    canvas.drawRect(
      Rect.fromLTWH(left + cell * 2, top + cell * 12, cell * 12, cell * 1.3),
      shadow,
    );
    for (var y = 0; y < rows.length; y++) {
      for (var x = 0; x < rows[y].length; x++) {
        final key = rows[y][x];
        if (key == '.') continue;
        final paint = Paint()..color = colors[key] ?? color;
        canvas.drawRect(
          Rect.fromLTWH(left + x * cell, top + y * cell, cell + .5, cell + .5),
          paint,
        );
      }
    }
    final gleam = Paint()..color = Colors.white.withValues(alpha: .85);
    canvas.drawRect(
      Rect.fromLTWH(size.width * .78, size.height * .12, 3, 14),
      gleam,
    );
    canvas.drawRect(
      Rect.fromLTWH(size.width * .78 - 5, size.height * .12 + 5, 14, 3),
      gleam,
    );
    canvas.drawRect(
      Rect.fromLTWH(size.width * .13, size.height * .25, 4, 4),
      gleam,
    );
  }

  @override
  bool shouldRepaint(_PixelPainter oldDelegate) =>
      oldDelegate.sprite != sprite || oldDelegate.color != color;
}
