import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymtracker/main.dart';
import 'package:gymtracker/models/quest_event.dart';
import 'package:gymtracker/screens/anatomy/anatomy_screen.dart';
import 'package:gymtracker/screens/body/body_screen.dart';
import 'package:gymtracker/screens/food/food_screen.dart';
import 'package:gymtracker/screens/general/general_screen.dart';
import 'package:gymtracker/services/ai_service.dart';
import 'package:gymtracker/services/local_store.dart';
import 'package:gymtracker/state/app_state.dart';
import 'package:gymtracker/theme.dart';

const generatePreviews = bool.fromEnvironment('PULSE_QUEST_PREVIEWS');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  if (!generatePreviews) return;

  setUpAll(() async {
    final executable = File(Platform.resolvedExecutable);
    final root = executable.parent.parent.parent.parent.parent.parent;
    final fonts = {
      'Roboto': 'Roboto-Regular.ttf',
      'MaterialIcons': 'MaterialIcons-Regular.otf',
    };
    for (final entry in fonts.entries) {
      final file = File(
        '${root.path}/bin/cache/artifacts/material_fonts/${entry.value}',
      );
      expect(
        file.existsSync(),
        isTrue,
        reason: 'Missing SDK font ${file.path}',
      );
      final loader = FontLoader(entry.key)
        ..addFont(Future.value(ByteData.sublistView(file.readAsBytesSync())));
      await loader.load();
    }
  });

  testWidgets(
    'capture five mobile screens with real fonts',
    (tester) async {
      const size = Size(360, 800);
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final state = AppState(LocalStore.memory());
      await state.load();
      final today = QuestEvent.isoDate(DateTime.now());
      await state.addEventsUnique([
        QuestEvent(
          id: 'sample-lab',
          section: QuestSection.general,
          date: today,
          time: '09:00',
          title: 'Quarterly blood panel',
          details: 'Sample preview record',
          type: 'lab',
          metadata: {
            'testType': 'blood',
            'results': [
              {
                'analyte': 'Vitamin D',
                'value': 28,
                'units': 'ng/mL',
                'referenceRange': '30–100',
                'flag': 'low',
                'reviewed': true,
              },
            ],
          },
        ),
        QuestEvent(
          id: 'sample-workout',
          section: QuestSection.body,
          date: today,
          time: '08:00',
          title: 'Full body strength',
          details: 'Technique first',
          type: 'workout',
          done: true,
          metadata: {
            'todos': [
              {'label': 'Goblet squat · 3 × 8', 'done': true},
            ],
          },
        ),
        QuestEvent(
          id: 'sample-measurement',
          section: QuestSection.body,
          date: today,
          time: '07:00',
          title: 'Measurements',
          details: '',
          type: 'measurement',
          metadata: {
            'heightCm': 175,
            'weightKg': 72,
            'fatPercent': 22,
            'muscleMassKg': 34,
          },
        ),
        QuestEvent(
          id: 'sample-meal',
          section: QuestSection.food,
          date: today,
          time: '12:30',
          title: 'Egg and grain bowl',
          details: 'Sample preview meal',
          type: 'meal',
          done: true,
          metadata: {
            'protein': 30,
            'carbs': 45,
            'fat': 15,
            'kcal': 435,
            'servings': 1,
          },
        ),
      ]);
      final ai = AiService(state);
      final screens = <String, Widget>{
        'home': PulseQuestApp(state: state, ai: ai),
        'general': MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildQuestTheme(),
          home: GeneralScreen(state: state, ai: ai),
        ),
        'body': MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildQuestTheme(),
          home: BodyScreen(
            state: state,
            ai: ai,
            anatomy: AnatomyView(state: state, ai: ai, embedded: true),
          ),
        ),
        'food': MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildQuestTheme(),
          home: FoodScreen(state: state, ai: ai),
        ),
      };
      for (final entry in screens.entries) {
        final boundary = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(key: boundary, child: entry.value),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 120));
        expect(
          tester.takeException(),
          isNull,
          reason: '${entry.key} rendered with an exception',
        );
        expect(
          find.byIcon(Icons.settings_rounded),
          entry.key == 'home' ? findsOneWidget : findsNothing,
        );
        await tester.runAsync(() async {
          final render =
              boundary.currentContext!.findRenderObject()
                  as RenderRepaintBoundary;
          final image = await render.toImage(pixelRatio: 2);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          final output = File('docs/screenshots/${entry.key}-360x800.png');
          output.createSync(recursive: true);
          output.writeAsBytesSync(bytes!.buffer.asUint8List(), flush: true);
          expect(output.lengthSync(), greaterThan(10000));
          image.dispose();
        });
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
      }
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
