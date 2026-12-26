import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymtracker/models/quest_event.dart';
import 'package:gymtracker/screens/anatomy/progress_editors.dart';
import 'package:gymtracker/services/local_store.dart';
import 'package:gymtracker/state/app_state.dart';

Future<void> openEditor(WidgetTester tester, AppState state) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => FilledButton(
            onPressed: () => showMeasurementEditor(context, state),
            child: const Text('Open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
}

QuestEvent measurement(String id, String time, Map<String, dynamic> metadata) =>
    QuestEvent(
      id: id,
      section: QuestSection.body,
      date: '2026-01-02',
      time: time,
      title: 'Body measurements',
      details: 'Prior notes',
      type: 'measurement',
      metadata: metadata,
    );

void main() {
  testWidgets(
    'editor prefills old data and saves profile plus all tape zones',
    (tester) async {
      final state = AppState(LocalStore.memory());
      await state.load();
      await state.addEvent(
        measurement('old', '08:00', {
          'heightCm': 170,
          'weightKg': 70,
          'fatPercent': 25,
          'muscleMassKg': 30,
          'boneDensity': 1.1,
          'boneDensityUnit': 'g/cm²',
          'source': 'measured',
          'legacy': 'retained',
        }),
      );
      await openEditor(tester, state);
      expect(find.text('170'), findsOneWidget);
      expect(find.text('70'), findsOneWidget);
      expect(find.text('Prior notes'), findsOneWidget);
      expect(find.text('Measurements only'), findsOneWidget);
      await tester.tap(find.text('Female'));
      await tester.tap(find.text('Tape measurements (cm) · optional'));
      await tester.pumpAndSettle();
      const values = [36.0, 16, 17, 110, 100, 70, 82, 98, 31, 32, 55, 36];
      const labels = [
        'Neck',
        'Wrist',
        'Ankle',
        'Shoulder girth',
        'Chest',
        'Narrowest waist',
        'Abdomen at navel',
        'Fullest hips',
        'LEFT upper arm',
        'RIGHT upper arm',
        'Thigh 10cm above knee',
        'Calf',
      ];
      for (var index = 0; index < labels.length; index++) {
        final field = find.widgetWithText(TextFormField, labels[index]);
        await tester.ensureVisible(field);
        await tester.enterText(field, '${values[index]}');
      }
      await tester.ensureVisible(find.text('Save measurement'));
      await tester.tap(find.text('Save measurement'));
      await tester.pumpAndSettle();
      final saved = state.events.last;
      expect(saved.metadata['avatarProfile'], 'female');
      expect(saved.metadata['legacy'], 'retained');
      expect(saved.metadata['heightCm'], 170);
      expect(saved.metadata['weightKg'], 70);
      expect(saved.metadata['boneDensity'], 1.1);
      const keys = [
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
      for (var index = 0; index < keys.length; index++) {
        expect(saved.metadata[keys[index]], values[index]);
      }
      expect(state.events.length, 2);
    },
  );

  testWidgets('tape input must be positive before a snapshot is saved', (
    tester,
  ) async {
    final state = AppState(LocalStore.memory());
    await state.load();
    await state.addEvent(
      measurement('old', '08:00', {'heightCm': 170, 'weightKg': 70}),
    );
    await openEditor(tester, state);
    await tester.tap(find.text('Tape measurements (cm) · optional'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'Neck'), '-2');
    await tester.tap(find.text('Save measurement'));
    await tester.pump();
    expect(find.text('Enter a positive finite number (cm)'), findsOneWidget);
    expect(state.events.length, 1);
  });
}
