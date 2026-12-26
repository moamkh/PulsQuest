import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymtracker/screens/anatomy/atlas_stage.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'bundled atlas parts, regions, and index offsets are coherent',
    () async {
      final raw = await rootBundle.loadString('assets/anatomy/atlas.json');
      final parts = jsonDecode(raw) as List<dynamic>;
      expect(parts, isNotEmpty);
      expect(
        parts.map((part) => part['group']).toSet(),
        containsAll(['bones', 'surface', 'deep', 'organs', 'skin']),
      );
      expect(parts.where((part) => part['side'] == 'left'), isNotEmpty);
      expect(parts.where((part) => part['side'] == 'right'), isNotEmpty);
      var next = 0;
      for (final part in parts) {
        expect(part['first'], next);
        expect(part['count'] as int, greaterThan(0));
        next += part['count'] as int;
      }
      final indices = File('assets/anatomy/indices.bin').lengthSync();
      final vertices = File('assets/anatomy/vertices.bin').lengthSync();
      expect(indices, next * 4);
      expect(vertices % 16, 0);
    },
  );

  testWidgets('AtlasStage wires open, frame, pick, records, and close', (
    tester,
  ) async {
    const channel = MethodChannel('pulse/atlas');
    final calls = <MethodCall>[];
    var records = '';
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          return switch (call.method) {
            'open' => 42,
            'frame' || 'close' => null,
            'pick' => 0,
            _ => throw PlatformException(code: 'unknown'),
          };
        });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 360,
            height: 640,
            child: AtlasStage(
              shape: const [1, 1, 1, 1],
              linked: const {'head'},
              onRecords: (value) => records = value,
            ),
          ),
        ),
      ),
    );
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();
    await tester.pump();
    expect(
      calls.where((call) => call.method == 'open').single.arguments,
      isNull,
    );
    final frame = calls.firstWhere((call) => call.method == 'frame');
    expect(frame.arguments['id'], 42);
    expect(frame.arguments['shape'], [1.0, 1.0, 1.0, 1.0]);
    expect(frame.arguments['highlights'], contains(0));

    await tester.tap(find.text('Bones'));
    await tester.pump(const Duration(milliseconds: 50));
    expect(
      calls.where((call) => call.method == 'frame').last.arguments['layer'],
      1,
    );
    await tester.tap(find.byType(Texture));
    await tester.pump(const Duration(milliseconds: 50));
    expect(calls.where((call) => call.method == 'pick'), isNotEmpty);
    expect(find.text('Atlas'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.receipt_long_outlined));
    expect(records, 'head');

    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    expect(calls.where((call) => call.method == 'close').single.arguments, {
      'id': 42,
    });
  });
}
