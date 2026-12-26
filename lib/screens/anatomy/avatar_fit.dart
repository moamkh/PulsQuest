import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:path_provider/path_provider.dart';

class AvatarFit {
  AvatarFit._({
    required this.profile,
    required this.heightCm,
    required this.weightKg,
    required this.heightFactor,
    required this.targets,
    required this.scales,
  });

  static const zoneCount = 12;
  static const measurementKeys = [
    'neckCm',
    'wristCm',
    'ankleCm',
    'shoulderCm',
    'chestCm',
    'waistCm',
    'abdomenCm',
    'hipsCm',
    'leftUpperArmCm',
    'rightUpperArmCm',
    'thighCm',
    'calfCm',
  ];

  static const _weightResponse = [
    .20,
    .12,
    .10,
    .30,
    .45,
    .70,
    .78,
    .55,
    .35,
    .35,
    .32,
    .20,
  ];
  static const _muscleResponse = [
    .30,
    .12,
    .10,
    .45,
    .35,
    .08,
    .05,
    .20,
    .55,
    .55,
    .45,
    .32,
  ];
  static const _fatResponse = [
    .10,
    .08,
    .06,
    .12,
    .30,
    .45,
    .55,
    .35,
    .20,
    .20,
    .18,
    .12,
  ];

  final String profile;
  final double heightCm;
  final double weightKg;
  final double heightFactor;
  final List<double> targets;
  final List<double> scales;

  bool get hasApproximateZones => targets.any((target) => target <= 0);

  factory AvatarFit.fromMetadata(Map<String, dynamic> metadata) {
    final height = _positive(metadata['heightCm']) ?? 170;
    final weight = _positive(metadata['weightKg']) ?? 70;
    final fat = _nonnegative(metadata['fatPercent']) ?? 25;
    final muscle = _nonnegative(metadata['muscleMassKg']) ?? 30;
    final heightFactor = (height / 172).clamp(.75, 1.24).toDouble();
    final expectedWeight = 70 * heightFactor;
    final weightLoad = (weight / expectedWeight - 1).clamp(-.35, .65);
    final fatLoad = (fat / 25 - 1).clamp(-.4, .8);
    final muscleLoad = (muscle / 30 - 1).clamp(-.4, .7);
    final heightGirth = math.sqrt(heightFactor);
    final targets = List<double>.generate(
      zoneCount,
      (index) => _positive(metadata[measurementKeys[index]]) ?? 0,
    );
    final scales = List<double>.generate(zoneCount, (index) {
      final response =
          1 +
          _weightResponse[index] * weightLoad +
          _muscleResponse[index] * muscleLoad +
          _fatResponse[index] * fatLoad;
      return (heightGirth * response).clamp(.65, 1.5).toDouble();
    });
    final requestedProfile = metadata['avatarProfile'];
    return AvatarFit._(
      profile: requestedProfile == 'female' || requestedProfile == 'male'
          ? requestedProfile
          : 'neutral',
      heightCm: height,
      weightKg: weight,
      heightFactor: heightFactor,
      targets: List.unmodifiable(targets),
      scales: List.unmodifiable(scales),
    );
  }

  List<double> resolvedTargets(List<double> referenceCm) {
    _checkReferences(referenceCm);
    return List.generate(zoneCount, (index) {
      final target = targets[index];
      return target > 0 ? target : referenceCm[index] * scales[index];
    });
  }

  List<double> gains(List<double> referenceCm) {
    _checkReferences(referenceCm);
    return List.generate(zoneCount, (index) {
      final raw = targets[index] > 0 && referenceCm[index] > 0
          ? targets[index] / referenceCm[index] - 1
          : scales[index] - 1;
      return raw.clamp(-.32, .42).toDouble();
    });
  }

  bool isLimited(List<double> referenceCm) {
    _checkReferences(referenceCm);
    for (var index = 0; index < zoneCount; index++) {
      final raw = targets[index] > 0 && referenceCm[index] > 0
          ? targets[index] / referenceCm[index] - 1
          : scales[index] - 1;
      if (raw < -.32 || raw > .42) return true;
    }
    return false;
  }

  static void _checkReferences(List<double> referenceCm) {
    if (referenceCm.length != zoneCount ||
        referenceCm.any((value) => !value.isFinite || value <= 0)) {
      throw ArgumentError.value(
        referenceCm,
        'referenceCm',
        'Expected 12 positive finite reference circumferences',
      );
    }
  }

  static double? _positive(Object? value) {
    final number = value is num ? value.toDouble() : null;
    return number != null && number.isFinite && number > 0 ? number : null;
  }

  static double? _nonnegative(Object? value) {
    final number = value is num ? value.toDouble() : null;
    return number != null && number.isFinite && number >= 0 ? number : null;
  }
}

class AvatarShapeAdjustment {
  const AvatarShapeAdjustment(this.chest, this.waist, this.hips);

  static const zero = AvatarShapeAdjustment(0, 0, 0);

  final double chest;
  final double waist;
  final double hips;

  List<double> get values => [chest, waist, hips];
}

class AvatarModel {
  AvatarModel._(this._tiny, this._delta);

  static const tinyBytes = 387084;
  static const deltaBytes = 77448;
  static const coordinateCount = 19347;
  static const tinySha256 =
      'ba0b2f648934be0d036001195a58d0c06b0e65ee34c6cc6d2f8e4decf63a7c9f';
  static const deltaSha256 =
      '25c50f847817be90ec378cccf47530e117b911ef1815052450830d9de01ff211';

  final Uint8List _tiny;
  final Uint8List _delta;
  final _cache = <String, AvatarShapeAdjustment>{};

  static Future<AvatarModel?> load({Directory? directory}) async {
    try {
      final root = directory ?? await getApplicationSupportDirectory();
      final tiny = await File('${root.path}/bodylab/tiny.bin').readAsBytes();
      final delta = await File(
        '${root.path}/bodylab/profile_delta.bin',
      ).readAsBytes();
      return decode(tiny, delta);
    } catch (_) {
      return null;
    }
  }

  static Future<AvatarModel?> decode(Uint8List tiny, Uint8List delta) async {
    if (tiny.length != tinyBytes || delta.length != deltaBytes) return null;
    if (await _hash(tiny) != tinySha256 || await _hash(delta) != deltaSha256) {
      return null;
    }
    return AvatarModel._(tiny, delta);
  }

  static Future<String> _hash(Uint8List bytes) async {
    final digest = await Sha256().hash(bytes);
    return digest.bytes
        .map((value) => value.toRadixString(16).padLeft(2, '0'))
        .join();
  }

  List<double> predict(List<double> features, {String profile = 'neutral'}) {
    if (features.length != 14 ||
        features.any((value) => !value.isFinite || value <= 0)) {
      throw ArgumentError.value(
        features,
        'features',
        'Expected 14 positive values',
      );
    }
    final data = ByteData.sublistView(_tiny);
    final statistics = Float32List.view(data.buffer, data.offsetInBytes, 42);
    final intercept = Int16List.view(
      data.buffer,
      data.offsetInBytes + 168,
      coordinateCount,
    );
    final coefficients = Int8List.view(
      data.buffer,
      data.offsetInBytes + 38862,
      14 * coordinateCount,
    );
    final z = List<double>.generate(
      14,
      (index) => (features[index] - statistics[index]) / statistics[14 + index],
    );
    final output = Float64List(coordinateCount);
    for (var index = 0; index < coordinateCount; index++) {
      output[index] = intercept[index] * .0001;
    }
    for (var feature = 0; feature < 14; feature++) {
      final start = feature * coordinateCount;
      final weightedScale = z[feature] * statistics[28 + feature];
      for (var index = 0; index < coordinateCount; index++) {
        output[index] += weightedScale * coefficients[start + index];
      }
    }
    if (profile == 'female' || profile == 'male') {
      final deltaData = ByteData.sublistView(_delta);
      final delta = Float32List.view(
        deltaData.buffer,
        deltaData.offsetInBytes,
        coordinateCount + 15,
      );
      var factor = profile == 'male' ? 1.0 : 0.0;
      factor -= delta[0];
      for (var feature = 0; feature < 14; feature++) {
        factor -= z[feature] * delta[feature + 1];
      }
      for (var index = 0; index < coordinateCount; index++) {
        output[index] += factor * delta[index + 15];
      }
    }
    return output;
  }

  AvatarShapeAdjustment adjust(AvatarFit fit, List<double> referenceCm) {
    final features = <double>[
      fit.heightCm,
      fit.weightKg,
      ...fit.resolvedTargets(referenceCm),
    ];
    final key = jsonEncode([fit.profile, features]);
    final cached = _cache[key];
    if (cached != null) return cached;
    final prediction = predict(features, profile: fit.profile);
    final result = AvatarShapeAdjustment(
      _dampedRatio(prediction, 1.20, .018, .17),
      _dampedRatio(prediction, 1.10, .018, .19),
      _dampedRatio(prediction, .82, .02, .25),
    );
    if (_cache.length >= 32) _cache.remove(_cache.keys.first);
    _cache[key] = result;
    return result;
  }

  late final List<double> _mean = _readMean();

  List<double> _readMean() {
    final data = ByteData.sublistView(_tiny);
    final intercept = Int16List.view(
      data.buffer,
      data.offsetInBytes + 168,
      coordinateCount,
    );
    return List.generate(coordinateCount, (index) => intercept[index] * .0001);
  }

  double _dampedRatio(
    List<double> prediction,
    double centerY,
    double toleranceY,
    double limitX,
  ) {
    final ratio = _sectionRatio(prediction, _mean, centerY, toleranceY, limitX);
    if (!ratio.isFinite || ratio <= 0) return 0;
    return (.35 * math.log(ratio)).clamp(-.10, .10).toDouble();
  }

  static double _sectionRatio(
    List<double> prediction,
    List<double> mean,
    double centerY,
    double toleranceY,
    double limitX,
  ) {
    final predicted = _Bounds();
    final baseline = _Bounds();
    var count = 0;
    for (var offset = 0; offset < coordinateCount; offset += 3) {
      final x = mean[offset];
      final y = mean[offset + 1];
      if (x.abs() >= limitX || (y - centerY).abs() > toleranceY) continue;
      predicted.include(prediction[offset], prediction[offset + 2]);
      baseline.include(x, mean[offset + 2]);
      count++;
    }
    if (count < 3) return 1;
    final predictedRatio = predicted.width / predicted.depth;
    final baselineRatio = baseline.width / baseline.depth;
    return predictedRatio / baselineRatio;
  }
}

class _Bounds {
  double minX = double.infinity;
  double maxX = double.negativeInfinity;
  double minZ = double.infinity;
  double maxZ = double.negativeInfinity;

  void include(double x, double z) {
    minX = math.min(minX, x);
    maxX = math.max(maxX, x);
    minZ = math.min(minZ, z);
    maxZ = math.max(maxZ, z);
  }

  double get width => maxX - minX;
  double get depth => maxZ - minZ;
}
