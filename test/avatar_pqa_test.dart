import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final profile in ['neutral', 'female', 'male']) {
    test(
      '$profile PQA header, vertex stride, regions, and indices are coherent',
      () {
        final bytes = File('assets/anatomy/$profile.pqa').readAsBytesSync();
        expect(String.fromCharCodes(bytes.take(4)), 'PQA1');
        final data = ByteData.sublistView(bytes);
        final vertices = data.getInt32(4, Endian.little);
        final indices = data.getInt32(8, Endian.little);
        expect(vertices, greaterThan(0));
        expect(indices, greaterThan(0));
        expect(bytes.length, 92 + vertices * 64 + indices * 4);
        for (var zone = 0; zone < 12; zone++) {
          expect(data.getFloat32(12 + zone * 4, Endian.little), greaterThan(0));
        }
        var regionTotal = 0;
        for (var region = 0; region < 8; region++) {
          final count = data.getInt32(60 + region * 4, Endian.little);
          expect(count, greaterThanOrEqualTo(0));
          regionTotal += count;
        }
        expect(regionTotal, indices);
        final indexStart = 92 + vertices * 64;
        for (var offset = 0; offset < indices * 4; offset += 4) {
          final index = data.getUint32(indexStart + offset, Endian.little);
          expect(index, lessThan(vertices));
        }
      },
    );
  }
}
