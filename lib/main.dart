import 'package:flutter/material.dart';

import 'screens/home_screen.dart';
import 'services/ai_service.dart';
import 'services/local_store.dart';
import 'state/app_state.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final state = AppState(await LocalStore.create());
  try {
    await state.load().timeout(const Duration(seconds: 12));
  } catch (_) {
    state.loaded = true;
    state.lastError =
        'Local data could not be opened. Your files were left untouched.';
  }
  final ai = AiService(state);
  try {
    await ai.initialize().timeout(const Duration(seconds: 5));
  } catch (_) {
    // Manual offline flows remain available if secure storage is unavailable.
  }
  runApp(PulseQuestApp(state: state, ai: ai));
}

class PulseQuestApp extends StatelessWidget {
  const PulseQuestApp({super.key, required this.state, required this.ai});
  final AppState state;
  final AiService ai;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Pulse Quest',
      debugShowCheckedModeBanner: false,
      theme: buildQuestTheme(),
      home: HomeScreen(state: state, ai: ai),
    );
  }
}
