import 'package:flutter_test/flutter_test.dart';
import 'package:gymtracker/screens/anatomy/anatomy_geometry.dart';

void main() {
  test('anatomy preserves abdomen and left/right limb links', () {
    expect(canonicalRegion('abdomen'), 'abdomen');
    final skeleton = humanMesh('skeleton');
    expect(skeleton.any((face) => face.region == 'left arm'), isTrue);
    expect(skeleton.any((face) => face.region == 'right arm'), isTrue);
    expect(skeleton.any((face) => face.region == 'left leg'), isTrue);
    expect(skeleton.any((face) => face.region == 'right leg'), isTrue);
  });

  test('fat and muscle measurements alter geometry independently', () {
    final baseline = humanMesh('exterior');
    final composed = humanMesh('exterior', fatScale: 1.1, muscleScale: .95);
    expect(composed, isNot(same(baseline)));
    expect(composed.length, baseline.length);
    expect(
      composed.any(
        (face) => face.vertices.asMap().entries.any(
          (entry) =>
              entry.value.x !=
              baseline[composed.indexOf(face)].vertices[entry.key].x,
        ),
      ),
      isTrue,
    );
  });
}
