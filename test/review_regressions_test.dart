import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymtracker/models/quest_event.dart';
import 'package:gymtracker/services/ai_contract.dart';
import 'package:gymtracker/services/ai_service.dart';
import 'package:gymtracker/services/local_store.dart';
import 'package:gymtracker/state/app_state.dart';
import 'package:gymtracker/widgets/ai_summary.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'summary payload strips identifiers, paths, and irrelevant metadata',
    () {
      const event = QuestEvent(
        id: 'private-id',
        section: QuestSection.general,
        date: '2026-01-01',
        time: '10:00',
        title: 'Report',
        details: 'Details',
        type: 'lab',
        imagePaths: ['private-photo.bin'],
        metadata: {
          'planKey': 'internal',
          'localPath': '/private/report.jpg',
          'results': [
            {'analyte': 'ALT', 'value': 40, 'units': 'U/L', 'id': 'result-id'},
          ],
          'todos': [
            {'id': 'todo-id', 'label': 'Set', 'done': true},
          ],
        },
      );
      final record = summaryRecord(event);
      expect(record.containsKey('id'), isFalse);
      expect(record.containsKey('imagePaths'), isFalse);
      expect(record['metadata'], isNot(contains('planKey')));
      expect(record['metadata'], isNot(contains('localPath')));
      expect(
        (record['metadata']['results'] as List).single.containsKey('id'),
        isFalse,
      );
      expect((record['metadata']['todos'] as List).single, {
        'label': 'Set',
        'done': true,
      });
    },
  );

  test('web search 400 explains unsupported provider behavior', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final state = AppState(LocalStore.memory());
    await state.load();
    final ai = AiService(
      state,
      client: MockClient((_) async => http.Response('{}', 400)),
    );
    await ai.saveConfiguration(
      baseUrl: 'https://example.test/v1',
      model: 'test',
      token: 'token',
      webSearch: true,
    );
    await expectLater(
      ai.complete(const AiRequest(prompt: 'Summary', useWebSearch: true)),
      throwsA(
        isA<AiException>().having(
          (error) => error.message,
          'message',
          contains('unsupported or rejected'),
        ),
      ),
    );
  });
}
