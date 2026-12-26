import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme.dart';
import 'anatomy_geometry.dart';

class AnatomyPainter extends CustomPainter {
  AnatomyPainter({
    required this.layer,
    required this.rotationX,
    required this.rotationY,
    required this.zoom,
    required this.pan,
    required this.highlights,
    required this.selected,
    required this.widthScale,
    required this.heightScale,
    required this.fatScale,
    required this.muscleScale,
  });

  final String layer;
  final double rotationX;
  final double rotationY;
  final double zoom;
  final Offset pan;
  final Set<String> highlights;
  final String? selected;
  final double widthScale;
  final double heightScale;
  final double fatScale;
  final double muscleScale;
  final List<ProjectedFace> _drawn = [];

  String? hitRegion(Offset point) {
    for (final face in _drawn.reversed) {
      if (face.path.contains(point)) return face.region;
    }
    return null;
  }

  Vector3 _rotate(Vector3 vertex) {
    final cosY = math.cos(rotationY);
    final sinY = math.sin(rotationY);
    final x = vertex.x * cosY + vertex.z * sinY;
    final zY = -vertex.x * sinY + vertex.z * cosY;
    final cosX = math.cos(rotationX);
    final sinX = math.sin(rotationX);
    return Vector3(x, vertex.y * cosX - zY * sinX, vertex.y * sinX + zY * cosX);
  }

  @override
  void paint(Canvas canvas, Size size) {
    _drawn.clear();
    canvas.drawRect(Offset.zero & size, Paint()..color = QuestColors.panel);
    final grid = Paint()
      ..color = QuestColors.mint.withValues(alpha: .025)
      ..strokeWidth = 1;
    for (var x = 24.0; x < size.width; x += 36) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid);
    }
    for (var y = 24.0; y < size.height; y += 36) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }

    final rawFaces = <_RawFace>[];
    var minX = double.infinity;
    var maxX = double.negativeInfinity;
    var minY = double.infinity;
    var maxY = double.negativeInfinity;
    for (final face in humanMesh(
      layer,
      widthScale: widthScale,
      heightScale: heightScale,
      fatScale: fatScale,
      muscleScale: muscleScale,
    )) {
      final vertices = face.vertices.map(_rotate).toList();
      var depth = 0.0;
      final points = <Offset>[];
      for (final vertex in vertices) {
        depth += vertex.z;
        final perspective = 6.5 / (6.5 - vertex.z);
        final point = Offset(vertex.x * perspective, -vertex.y * perspective);
        points.add(point);
        minX = math.min(minX, point.dx);
        maxX = math.max(maxX, point.dx);
        minY = math.min(minY, point.dy);
        maxY = math.max(maxY, point.dy);
      }
      rawFaces.add(_RawFace(face, vertices, points, depth / vertices.length));
    }
    if (rawFaces.isEmpty) return;

    const padding = .06;
    final available = Rect.fromLTRB(
      size.width * padding,
      size.height * padding,
      size.width * (1 - padding),
      size.height * .87,
    );
    final rawWidth = math.max(maxX - minX, .01);
    final rawHeight = math.max(maxY - minY, .01);
    final scale =
        math.min(available.width / rawWidth, available.height / rawHeight) *
        zoom;
    final rawCenter = Offset((minX + maxX) / 2, (minY + maxY) / 2);
    final origin = available.center - rawCenter * scale + pan;

    final projected = <_RenderFace>[];
    for (final raw in rawFaces) {
      final points = raw.points.map((point) => origin + point * scale).toList();
      final edgeA = raw.vertices[1] - raw.vertices[0];
      final edgeB = raw.vertices[2] - raw.vertices[0];
      final normal = edgeA.cross(edgeB).normalized();
      final light = normal.x * -.4 + normal.y * .65 + normal.z * .8;
      final brightness = .58 + .5 * light.abs().clamp(0, 1);
      final region = canonicalRegion(raw.face.region);
      var color = Color.lerp(Colors.black, raw.face.color, brightness)!;
      if (highlights.contains(region)) {
        color = Color.lerp(color, QuestColors.apricot, .48)!;
      }
      if (selected == raw.face.region || selected == region) {
        color = Color.lerp(color, QuestColors.mint, .5)!;
      }
      final path = Path()..moveTo(points[0].dx, points[0].dy);
      for (final point in points.skip(1)) {
        path.lineTo(point.dx, point.dy);
      }
      path.close();
      projected.add(_RenderFace(path, raw.face.region, color, raw.depth));
    }
    projected.sort((a, b) => a.depth.compareTo(b.depth));
    for (final face in projected) {
      canvas.drawPath(face.path, Paint()..color = face.color);
      if (layer == 'organs' || layer == 'skeleton') {
        canvas.drawPath(
          face.path,
          Paint()
            ..color = Colors.black.withValues(alpha: .1)
            ..style = PaintingStyle.stroke
            ..strokeWidth = .3,
        );
      }
      _drawn.add(face);
    }
  }

  @override
  bool shouldRepaint(AnatomyPainter oldDelegate) => true;
}

class _RawFace {
  const _RawFace(this.face, this.vertices, this.points, this.depth);
  final MeshFace face;
  final List<Vector3> vertices;
  final List<Offset> points;
  final double depth;
}

class _RenderFace extends ProjectedFace {
  const _RenderFace(super.path, super.region, super.color, super.depth);
}
