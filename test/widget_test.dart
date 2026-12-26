import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymtracker/main.dart';
import 'package:gymtracker/services/ai_service.dart';
import 'package:gymtracker/services/local_store.dart';
import 'package:gymtracker/state/app_state.dart';

void main() {
  testWidgets('home fits three quests at 360x800 and opens Food', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final state = AppState(LocalStore.memory());
    await state.load();
    await tester.pumpWidget(PulseQuestApp(state: state, ai: AiService(state)));
    await tester.pumpAndSettle();

    expect(find.text('General'), findsOneWidget);
    expect(find.text('Body'), findsOneWidget);
    expect(find.text('Food'), findsOneWidget);
    expect(find.byType(SingleChildScrollView), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Food'));
    await tester.pumpAndSettle();
    expect(find.text('Food quest'), findsOneWidget);
    expect(
      find.text('No meals on this day.\nPlan ahead or log what you ate.'),
      findsOneWidget,
    );
  });
}
