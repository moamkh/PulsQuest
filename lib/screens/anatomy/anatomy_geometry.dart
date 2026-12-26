import 'dart:math' as math;
import 'dart:ui';

class Vector3 {
  const Vector3(this.x, this.y, this.z);
  const Vector3.all(double value) : this(value, value, value);
  final double x;
  final double y;
  final double z;

  Vector3 operator +(Vector3 other) =>
      Vector3(x + other.x, y + other.y, z + other.z);
  Vector3 operator -(Vector3 other) =>
      Vector3(x - other.x, y - other.y, z - other.z);
  Vector3 operator *(double scale) => Vector3(x * scale, y * scale, z * scale);
  double get length => math.sqrt(x * x + y * y + z * z);
  Vector3 normalized() => length == 0 ? this : this * (1 / length);
  Vector3 cross(Vector3 other) => Vector3(
    y * other.z - z * other.y,
    z * other.x - x * other.z,
    x * other.y - y * other.x,
  );
}

class MeshFace {
  const MeshFace(this.vertices, this.region, this.color);
  final List<Vector3> vertices;
  final String region;
  final Color color;
}

class ProjectedFace {
  const ProjectedFace(this.path, this.region, this.color, this.depth);
  final Path path;
  final String region;
  final Color color;
  final double depth;
}

List<MeshFace> humanMesh(
  String layer, {
  double widthScale = 1,
  double heightScale = 1,
  double fatScale = 1,
  double muscleScale = 1,
}) {
  final faces = <MeshFace>[];
  void ellipsoid(
    String region,
    Color color,
    Vector3 center,
    Vector3 radius, {
    int segments = 12,
    int rings = 8,
  }) {
    faces.addAll(_ellipsoid(region, color, center, radius, segments, rings));
  }

  void bone(String region, Color color, Vector3 a, Vector3 b, double radius) {
    faces.addAll(_cylinder(region, color, a, b, radius));
  }

  const skin = Color(0xFF8FBAC6);
  const skinLight = Color(0xFFB0D7D5);
  const muscle = Color(0xFFC85168);
  const muscleLight = Color(0xFFE57987);
  const boneColor = Color(0xFFE5DFC5);
  const jointColor = Color(0xFFBAA2FF);

  if (layer == 'organs') {
    ellipsoid(
      'brain',
      const Color(0xFFE8A7C6),
      Vector3(0, 2.65, 0),
      Vector3(.27, .31, .24),
    );
    ellipsoid(
      'lungs',
      const Color(0xFFE89DA8),
      Vector3(-.24, 1.9, 0),
      Vector3(.24, .48, .22),
    );
    ellipsoid(
      'lungs',
      const Color(0xFFE89DA8),
      Vector3(.24, 1.9, 0),
      Vector3(.24, .48, .22),
    );
    ellipsoid(
      'heart',
      const Color(0xFFE84E68),
      Vector3(.1, 1.8, .25),
      Vector3(.18, .24, .16),
    );
    ellipsoid(
      'liver',
      const Color(0xFF9F4F52),
      Vector3(-.22, 1.25, .1),
      Vector3(.4, .2, .24),
    );
    ellipsoid(
      'digestive',
      const Color(0xFFFFB270),
      Vector3(0, .82, .08),
      Vector3(.34, .42, .22),
    );
    ellipsoid(
      'kidneys',
      const Color(0xFFB64B68),
      Vector3(-.23, 1.03, -.19),
      Vector3(.12, .22, .1),
    );
    ellipsoid(
      'kidneys',
      const Color(0xFFB64B68),
      Vector3(.23, 1.03, -.19),
      Vector3(.12, .22, .1),
    );
    bone(
      'digestive',
      const Color(0xFFFFD09A),
      Vector3(0, 2.35, 0),
      Vector3(0, 1.15, 0),
      .055,
    );
  } else if (layer == 'skeleton') {
    ellipsoid('head', boneColor, Vector3(0, 2.65, 0), Vector3(.27, .34, .25));
    bone('spine', boneColor, Vector3(0, .55, 0), Vector3(0, 2.35, 0), .07);
    for (var y = .75; y < 2.25; y += .18) {
      ellipsoid(
        'spine',
        jointColor,
        Vector3(0, y, 0),
        Vector3(.1, .07, .08),
        segments: 8,
        rings: 4,
      );
    }
    for (var index = 0; index < 6; index++) {
      final y = 1.45 + index * .14;
      final width = .5 - (index - 3).abs() * .035;
      for (final side in [-1, 1]) {
        var previous = Vector3(0, y, -.05);
        for (var step = 1; step <= 6; step++) {
          final angle = step * math.pi / 6;
          final next = Vector3(
            side * width * math.sin(angle),
            y - .05 * step / 6,
            .26 * (1 - math.cos(angle)),
          );
          bone('ribs', boneColor, previous, next, .025);
          previous = next;
        }
      }
    }
    for (final side in [-1, 1]) {
      final shoulder = Vector3(side * .6, 2.05, 0);
      final elbow = Vector3(side * .9, 1.35, 0);
      final wrist = Vector3(side * 1.02, .68, 0);
      final hip = Vector3(side * .24, .52, 0);
      final knee = Vector3(side * .31, -.55, 0);
      final ankle = Vector3(side * .34, -1.55, 0);
      final regionArm = side < 0 ? 'left arm' : 'right arm';
      final regionLeg = side < 0 ? 'left leg' : 'right leg';
      bone(regionArm, boneColor, shoulder, elbow, .055);
      bone(regionArm, boneColor, elbow, wrist, .045);
      ellipsoid(
        'joints',
        jointColor,
        shoulder,
        Vector3.all(.1),
        segments: 8,
        rings: 5,
      );
      ellipsoid(
        'joints',
        jointColor,
        elbow,
        Vector3.all(.08),
        segments: 8,
        rings: 5,
      );
      ellipsoid(
        regionArm,
        boneColor,
        Vector3(side * 1.03, .48, 0),
        Vector3(.12, .22, .06),
      );
      bone(regionLeg, boneColor, hip, knee, .075);
      bone(regionLeg, boneColor, knee, ankle, .06);
      ellipsoid(
        'joints',
        jointColor,
        hip,
        Vector3.all(.12),
        segments: 8,
        rings: 5,
      );
      ellipsoid(
        'joints',
        jointColor,
        knee,
        Vector3.all(.1),
        segments: 8,
        rings: 5,
      );
      ellipsoid(
        'joints',
        jointColor,
        ankle,
        Vector3.all(.08),
        segments: 8,
        rings: 5,
      );
      ellipsoid(
        regionLeg,
        boneColor,
        Vector3(side * .35, -1.75, .13),
        Vector3(.13, .09, .28),
      );
    }
  } else {
    final muscular = layer == 'muscles';
    final primary = muscular ? muscle : skin;
    final secondary = muscular ? muscleLight : skinLight;
    ellipsoid(
      'head',
      primary,
      Vector3(0, 2.61, 0),
      Vector3(.29, .37, .27),
      segments: 18,
      rings: 12,
    );
    faces.addAll(
      _loft((center) => 'neck', secondary, [
        _LoftRing(Vector3(0, 2.13, 0), .21, .18),
        _LoftRing(Vector3(0, 2.3, 0), .16, .145),
        _LoftRing(Vector3(0, 2.43, 0), .14, .13),
      ]),
    );
    faces.addAll(
      _loft(
        (center) => center.y < .76
            ? 'pelvis'
            : center.y < 1.36
            ? 'abdomen'
            : 'chest',
        primary,
        [
          _LoftRing(Vector3(0, .35, 0), .34, .23),
          _LoftRing(Vector3(0, .53, 0), .45, .28),
          _LoftRing(Vector3(0, .74, 0), .44, .27),
          _LoftRing(Vector3(0, .98, 0), .35, .225),
          _LoftRing(Vector3(0, 1.17, 0), .36, .23),
          _LoftRing(Vector3(0, 1.42, 0), .45, .27),
          _LoftRing(Vector3(0, 1.72, 0), .54, .3),
          _LoftRing(Vector3(0, 1.96, 0), .59, .29),
          _LoftRing(Vector3(0, 2.1, 0), .58, .25),
          _LoftRing(Vector3(0, 2.19, 0), .4, .2),
        ],
      ),
    );
    if (muscular) {
      for (final side in [-1, 1]) {
        ellipsoid(
          'chest',
          muscleLight,
          Vector3(side * .25, 1.9, .25),
          Vector3(.26, .17, .09),
        );
      }
      for (var y = 1.15; y < 1.65; y += .18) {
        ellipsoid(
          'abdomen',
          muscleLight,
          Vector3(0, y, .23),
          Vector3(.23, .08, .06),
          segments: 12,
          rings: 6,
        );
      }
    }
    for (final side in [-1, 1]) {
      final regionArm = side < 0 ? 'left arm' : 'right arm';
      final regionLeg = side < 0 ? 'left leg' : 'right leg';
      final shoulder = Vector3(side * .59, 2.02, 0);
      final elbow = Vector3(side * .87, 1.37, 0);
      final wrist = Vector3(side * .99, .75, 0);
      ellipsoid(regionArm, secondary, shoulder, Vector3(.2, .21, .19));
      faces.addAll(
        _loft((_) => regionArm, primary, [
          _LoftRing(shoulder, .17, .16),
          _LoftRing(shoulder + (elbow - shoulder) * .3, .185, .165),
          _LoftRing(shoulder + (elbow - shoulder) * .68, .145, .135),
          _LoftRing(elbow, .125, .12),
        ]),
      );
      ellipsoid('joints', secondary, elbow, Vector3(.13, .13, .125));
      faces.addAll(
        _loft((_) => regionArm, secondary, [
          _LoftRing(elbow, .125, .12),
          _LoftRing(elbow + (wrist - elbow) * .28, .14, .125),
          _LoftRing(elbow + (wrist - elbow) * .7, .1, .09),
          _LoftRing(wrist, .075, .07),
        ]),
      );
      ellipsoid(
        regionArm,
        primary,
        Vector3(side * 1.0, .56, .015),
        Vector3(.115, .2, .085),
      );

      final hip = Vector3(side * .24, .5, 0);
      final knee = Vector3(side * .3, -.5, 0);
      final ankle = Vector3(side * .34, -1.5, .015);
      ellipsoid(regionLeg, primary, hip, Vector3(.21, .22, .2));
      faces.addAll(
        _loft((_) => regionLeg, primary, [
          _LoftRing(hip, .215, .2),
          _LoftRing(hip + (knee - hip) * .27, .235, .215),
          _LoftRing(hip + (knee - hip) * .65, .18, .165),
          _LoftRing(knee, .135, .125),
        ]),
      );
      ellipsoid('joints', secondary, knee, Vector3(.14, .135, .13));
      faces.addAll(
        _loft((_) => regionLeg, secondary, [
          _LoftRing(knee, .135, .125),
          _LoftRing(knee + (ankle - knee) * .3, .165, .15),
          _LoftRing(knee + (ankle - knee) * .66, .12, .105),
          _LoftRing(ankle, .085, .08),
        ]),
      );
      ellipsoid('joints', secondary, ankle, Vector3(.095, .13, .095));
      ellipsoid(
        regionLeg,
        primary,
        Vector3(side * .34, -1.69, .17),
        Vector3(.145, .09, .34),
        segments: 16,
        rings: 10,
      );
    }
  }
  return faces
      .map(
        (face) => MeshFace(
          face.vertices.map((vertex) {
            final torso =
                vertex.y > .45 && vertex.y < 2.25 && vertex.x.abs() < .75;
            final composition = torso
                ? fatScale
                : vertex.y < 2.25
                ? muscleScale
                : 1.0;
            return Vector3(
              vertex.x * widthScale * composition,
              vertex.y * heightScale,
              vertex.z * widthScale * composition,
            );
          }).toList(),
          face.region,
          face.color,
        ),
      )
      .toList();
}

class _LoftRing {
  const _LoftRing(this.center, this.radiusA, this.radiusB);
  final Vector3 center;
  final double radiusA;
  final double radiusB;
}

List<MeshFace> _loft(
  String Function(Vector3 center) region,
  Color color,
  List<_LoftRing> rings,
) {
  final direction = (rings.last.center - rings.first.center).normalized();
  final helper = direction.z.abs() < .9 ? Vector3(0, 0, 1) : Vector3(0, 1, 0);
  final u = direction.cross(helper).normalized();
  final v = direction.cross(u).normalized();
  const sides = 18;
  final points = rings
      .map(
        (ring) => List<Vector3>.generate(sides, (index) {
          final angle = index * 2 * math.pi / sides;
          return ring.center +
              u * (ring.radiusA * math.cos(angle)) +
              v * (ring.radiusB * math.sin(angle));
        }),
      )
      .toList();
  final faces = <MeshFace>[];
  for (var ring = 0; ring < rings.length - 1; ring++) {
    final segmentRegion = region(
      (rings[ring].center + rings[ring + 1].center) * .5,
    );
    for (var side = 0; side < sides; side++) {
      final next = (side + 1) % sides;
      faces.add(
        MeshFace(
          [
            points[ring][side],
            points[ring][next],
            points[ring + 1][next],
            points[ring + 1][side],
          ],
          segmentRegion,
          color,
        ),
      );
    }
  }
  for (var side = 0; side < sides; side++) {
    final next = (side + 1) % sides;
    faces.add(
      MeshFace(
        [rings.first.center, points.first[next], points.first[side]],
        region(rings.first.center),
        color,
      ),
    );
    faces.add(
      MeshFace(
        [rings.last.center, points.last[side], points.last[next]],
        region(rings.last.center),
        color,
      ),
    );
  }
  return faces;
}

List<MeshFace> _ellipsoid(
  String region,
  Color color,
  Vector3 center,
  Vector3 radius,
  int segments,
  int rings,
) {
  final faces = <MeshFace>[];
  Vector3 point(double latitude, double longitude) =>
      center +
      Vector3(
        radius.x * math.cos(latitude) * math.cos(longitude),
        radius.y * math.sin(latitude),
        radius.z * math.cos(latitude) * math.sin(longitude),
      );
  for (var ring = 0; ring < rings; ring++) {
    final a = -math.pi / 2 + math.pi * ring / rings;
    final b = -math.pi / 2 + math.pi * (ring + 1) / rings;
    for (var segment = 0; segment < segments; segment++) {
      final c = 2 * math.pi * segment / segments;
      final d = 2 * math.pi * (segment + 1) / segments;
      faces.add(
        MeshFace(
          [point(a, c), point(a, d), point(b, d), point(b, c)],
          region,
          color,
        ),
      );
    }
  }
  return faces;
}

List<MeshFace> _cylinder(
  String region,
  Color color,
  Vector3 start,
  Vector3 end,
  double radius,
) {
  final direction = (end - start).normalized();
  final helper = direction.z.abs() < .9 ? Vector3(0, 0, 1) : Vector3(0, 1, 0);
  final u = direction.cross(helper).normalized() * radius;
  final v = direction.cross(u).normalized() * radius;
  final faces = <MeshFace>[];
  const sides = 10;
  for (var index = 0; index < sides; index++) {
    final a = index * 2 * math.pi / sides;
    final b = (index + 1) * 2 * math.pi / sides;
    final first = u * math.cos(a) + v * math.sin(a);
    final second = u * math.cos(b) + v * math.sin(b);
    faces.add(
      MeshFace(
        [start + first, start + second, end + second, end + first],
        region,
        color,
      ),
    );
  }
  return faces;
}

String canonicalRegion(String region) {
  if (const {
    'muscles',
    'chest',
    'abdomen',
    'pelvis',
    'spine',
    'ribs',
  }.contains(region)) {
    return switch (region) {
      'chest' => 'chest',
      'abdomen' => 'abdomen',
      'spine' || 'ribs' => 'bones',
      'pelvis' => 'joints',
      _ => 'joints',
    };
  }
  return _normalizeForAnatomy(region);
}

String _normalizeForAnatomy(String region) {
  if (region == 'pelvis') return 'joints';
  return region;
}

String describeRegion(String region, Map<String, List<dynamic>> links) =>
    region;
