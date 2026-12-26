import 'package:flutter_test/flutter_test.dart';
import 'package:gymtracker/screens/anatomy/avatar_fit.dart';

void main() {
  const references = <double>[
    38,
    17,
    18,
    112,
    102,
    75,
    85,
    100,
    32,
    33,
    56,
    37,
  ];
  const measured = <double>[36, 16, 17, 110, 100, 70, 82, 98, 31, 32, 55, 36];

  Map<String, dynamic> baseline() => {
    'heightCm': 172,
    'weightKg': 70,
    'fatPercent': 25,
    'muscleMassKg': 30,
  };

  test('old measurements use neutral profile and bounded height', () {
    final old = AvatarFit.fromMetadata(const {'heightCm': 250, 'weightKg': 70});
    expect(old.profile, 'neutral');
    expect(old.heightFactor, 1.24);
    expect(old.targets, everyElement(0));
    expect(old.hasApproximateZones, isTrue);
    expect(AvatarFit.fromMetadata(const {'heightCm': 100}).heightFactor, .75);
  });

  test('all twelve explicit corrections stay localized and authoritative', () {
    for (var zone = 0; zone < AvatarFit.zoneCount; zone++) {
      final metadata = baseline()..[AvatarFit.measurementKeys[zone]] = 110.0;
      final fit = AvatarFit.fromMetadata(metadata);
      final gains = fit.gains(List.filled(12, 100));
      for (var index = 0; index < AvatarFit.zoneCount; index++) {
        expect(
          gains[index],
          closeTo(index == zone ? .1 : 0, .000001),
          reason: 'zone $zone, gain $index',
        );
      }
      expect(fit.resolvedTargets(List.filled(12, 100))[zone], 110);
    }
  });

  test('all explicit inputs survive in exact zone order', () {
    final metadata = baseline();
    for (var index = 0; index < AvatarFit.zoneCount; index++) {
      metadata[AvatarFit.measurementKeys[index]] = measured[index];
    }
    metadata['avatarProfile'] = 'female';
    metadata['weightKg'] = 100;
    metadata['muscleMassKg'] = 40;
    final fit = AvatarFit.fromMetadata(metadata);
    expect(fit.profile, 'female');
    expect(fit.targets, measured);
    expect(fit.resolvedTargets(references), measured);
    expect(fit.hasApproximateZones, isFalse);
    for (var index = 0; index < AvatarFit.zoneCount; index++) {
      expect(
        fit.gains(references)[index],
        closeTo(measured[index] / references[index] - 1, .000001),
      );
    }
  });

  test('missing zones respond to weight, fat, and muscle by region', () {
    final baselineFit = AvatarFit.fromMetadata(baseline());
    final changed = AvatarFit.fromMetadata(
      baseline()
        ..['weightKg'] = 90
        ..['fatPercent'] = 35
        ..['muscleMassKg'] = 39,
    );
    expect(changed.scales[6], greaterThan(changed.scales[11]));
    expect(changed.scales[8], greaterThan(changed.scales[11]));
    expect(changed.scales[6], greaterThan(baselineFit.scales[6]));
    expect(changed.scales[8], greaterThan(baselineFit.scales[8]));
    expect(changed.heightFactor, baselineFit.heightFactor);
    final resolved = changed.resolvedTargets(references);
    for (var index = 0; index < AvatarFit.zoneCount; index++) {
      expect(
        resolved[index],
        closeTo(references[index] * changed.scales[index], .000001),
      );
    }
  });

  test('gain limits identify approximate limited fits', () {
    final high = AvatarFit.fromMetadata(baseline()..['neckCm'] = 200.0);
    expect(high.gains(references)[0], .42);
    expect(high.isLimited(references), isTrue);
    final low = AvatarFit.fromMetadata(baseline()..['neckCm'] = 1.0);
    expect(low.gains(references)[0], -.32);
    expect(low.isLimited(references), isTrue);
    expect(AvatarFit.fromMetadata(baseline()).isLimited(references), isFalse);
  });

  test('male profile is retained and unknown profiles fall back safely', () {
    expect(
      AvatarFit.fromMetadata(baseline()..['avatarProfile'] = 'male').profile,
      'male',
    );
    expect(
      AvatarFit.fromMetadata(baseline()..['avatarProfile'] = 'other').profile,
      'neutral',
    );
  });
}
