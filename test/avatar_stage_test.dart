import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymtracker/models/quest_event.dart';
import 'package:gymtracker/screens/anatomy/atlas_stage.dart';

QuestEvent snapshot(String id, double neck, String profile) => QuestEvent(
  id: id,
  section: QuestSection.body,
  date: '2026-01-02',
  time: '08:00',
  title: 'Body measurements',
  details: '',
  type: 'measurement',
  metadata: {
    'heightCm': 172,
    'weightKg': 70,
    'neckCm': neck,
    'avatarProfile': profile,
  },
);

void main() {
  testWidgets(
    'avatar history, profile, orientation, frame and pick stay synced',
    (tester) async {
      const channel = MethodChannel('pulse/atlas');
      final calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call);
            return switch (call.method) {
              'open' => 42,
              'frame' => {'avatarLimited': false},
              'pick' => 0,
              'close' => null,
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
              height: 700,
              child: AtlasStage(
                shape: const [1, 1, 1, 1],
                linked: const {},
                measurements: [
                  snapshot('first', 36, 'neutral'),
                  snapshot('second', 38, 'female'),
                ],
                initialLayer: 3,
                onRecords: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
      await tester.pump();
      Map<String, dynamic> lastFrame() => Map<String, dynamic>.from(
        calls.where((call) => call.method == 'frame').last.arguments as Map,
      );
      expect(lastFrame()['avatarProfile'], 'female');
      expect((lastFrame()['avatarTargets'] as List).first, 38);
      expect((lastFrame()['avatarTargets'] as List).length, 12);
      expect((lastFrame()['avatarScales'] as List).length, 12);
      expect(lastFrame()['avatarHeight'], 1);
      expect(lastFrame()['avatarShape'], [0, 0, 0]);
      expect(lastFrame()['center'], .89);
      await tester.tap(find.text('Measurements only'));
      await tester.pump(const Duration(milliseconds: 50));
      expect(lastFrame()['avatarProfile'], 'neutral');
      await tester.tap(find.text('Right'));
      await tester.pump(const Duration(milliseconds: 50));
      expect(lastFrame()['yaw'], closeTo(math.pi / 2, .00001));
      expect(lastFrame()['pitch'], 0);
      expect(lastFrame()['panX'], 0);
      expect(lastFrame()['panY'], 0);
      await tester.tap(find.textContaining('#2').first);
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('#1').last);
      await tester.pump(const Duration(milliseconds: 50));
      expect((lastFrame()['avatarTargets'] as List).first, 36);
      await tester.tap(find.byType(Texture));
      await tester.pump(const Duration(milliseconds: 50));
      final pick = Map<String, dynamic>.from(
        calls.lastWhere((call) => call.method == 'pick').arguments as Map,
      );
      expect(pick['avatarProfile'], lastFrame()['avatarProfile']);
      expect(pick['avatarTargets'], lastFrame()['avatarTargets']);
      expect(pick['avatarHeight'], lastFrame()['avatarHeight']);
      expect(find.text('Estimated unmeasured zones'), findsOneWidget);

      await tester.tap(find.byTooltip('Full screen avatar'));
      await tester.pumpAndSettle();
      expect(find.text('Avatar · Measurements only'), findsOneWidget);
      await tester.tap(find.text('Female'));
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('Avatar · Female'), findsOneWidget);
      expect(lastFrame()['avatarProfile'], 'female');
      await tester.tap(find.text('Male'));
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('Avatar · Male'), findsOneWidget);
      expect(lastFrame()['avatarProfile'], 'male');
      await tester.tap(find.text('Measurements only'));
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('Avatar · Measurements only'), findsOneWidget);
      expect(lastFrame()['avatarProfile'], 'neutral');
    },
  );
}
