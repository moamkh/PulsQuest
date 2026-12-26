import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gymtracker/screens/anatomy/avatar_fit.dart';

void main() {
  const privateTestsEnabled = bool.fromEnvironment(
    'PULSE_QUEST_PRIVATE_TESTS',
    defaultValue: true,
  );
  final privateModelTestsAvailable =
      privateTestsEnabled &&
      [
        '.tools/bodylab/tiny.bin',
        '.tools/bodylab/profile_delta.bin',
        '.tools/bodylab/tiny_test_input.bin',
        '.tools/bodylab/android_tiny.bin',
      ].every((path) => File(path).existsSync());
  final privateModelSkip = privateModelTestsAvailable
      ? false
      : 'Private avatar research files are unavailable';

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
  final input = <double>[172, 70, ...references];

  test(
    'tiny inference matches the Android research reference output',
    () async {
      final model = await AvatarModel.load(directory: Directory('.tools'));
      expect(model, isNotNull);
      final inputBytes = File(
        '.tools/bodylab/tiny_test_input.bin',
      ).readAsBytesSync();
      final inputData = ByteData.sublistView(inputBytes);
      final features = Float32List.view(
        inputData.buffer,
        inputData.offsetInBytes,
        14,
      );
      final expectedBytes = File(
        '.tools/bodylab/android_tiny.bin',
      ).readAsBytesSync();
      final expectedData = ByteData.sublistView(expectedBytes);
      final expected = Float32List.view(
        expectedData.buffer,
        expectedData.offsetInBytes,
        AvatarModel.coordinateCount,
      );
      final actual = model!.predict(features, profile: 'neutral');
      var maximumDifference = 0.0;
      for (var index = 0; index < expected.length; index++) {
        final difference = (actual[index] - expected[index]).abs();
        if (difference > maximumDifference) maximumDifference = difference;
      }
      expect(maximumDifference, lessThan(.000002));
    },
    skip: privateModelSkip,
  );

  test(
    'profile delta is applied only to female and male predictions',
    () async {
      final model = await AvatarModel.load(directory: Directory('.tools'));
      final neutral = model!.predict(input);
      final female = model.predict(input, profile: 'female');
      final male = model.predict(input, profile: 'male');
      expect(female, isNot(equals(neutral)));
      expect(male, isNot(equals(neutral)));
      expect(female, isNot(equals(male)));
    },
    skip: privateModelSkip,
  );

  test(
    'model influences cached fit even when every girth is explicit',
    () async {
      final model = await AvatarModel.load(directory: Directory('.tools'));
      final metadata = <String, dynamic>{
        'heightCm': 172,
        'weightKg': 70,
        'avatarProfile': 'female',
        for (var index = 0; index < 12; index++)
          AvatarFit.measurementKeys[index]: references[index],
      };
      final fit = AvatarFit.fromMetadata(metadata);
      final first = model!.adjust(fit, references);
      final second = model.adjust(fit, references);
      expect(first.values.any((value) => value != 0), isTrue);
      expect(first.values.every((value) => value.abs() <= .1), isTrue);
      expect(identical(first, second), isTrue);
      expect(fit.resolvedTargets(references), references);
    },
    skip: privateModelSkip,
  );

  test('missing, short, and corrupt model files fall back safely', () async {
    expect(
      await AvatarModel.load(directory: Directory('build/no_private_model')),
      isNull,
    );
    expect(await AvatarModel.decode(Uint8List(1), Uint8List(1)), isNull);
    if (!privateModelTestsAvailable) return;
    final model = await AvatarModel.load(directory: Directory('.tools'));
    final tiny = File('.tools/bodylab/tiny.bin').readAsBytesSync();
    final delta = File('.tools/bodylab/profile_delta.bin').readAsBytesSync();
    final corrupt = Uint8List.fromList(tiny)..[0] ^= 1;
    expect(model, isNotNull);
    expect(await AvatarModel.decode(corrupt, delta), isNull);
  });
}
