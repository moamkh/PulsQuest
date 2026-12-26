import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymtracker/services/ai_contract.dart';
import 'package:gymtracker/services/ai_service.dart';
import 'package:gymtracker/services/local_store.dart';
import 'package:gymtracker/state/app_state.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  Future<AiService> configured(http.Client client) async {
    final state = AppState(LocalStore.memory());
    await state.load();
    final service = AiService(state, client: client);
    await service.saveConfiguration(
      baseUrl: 'https://example.test/v1',
      model: 'gpt-test',
      token: 'test-token',
      webSearch: false,
    );
    return service;
  }

  test(
    'lists models and sends vision in OpenAI-compatible chat format',
    () async {
      final requests = <http.Request>[];
      final client = MockClient((request) async {
        requests.add(request);
        if (request.url.path.endsWith('/models')) {
          return http.Response(
            jsonEncode({
              'data': [
                {'id': 'z'},
                {'id': 'a'},
              ],
            }),
            200,
          );
        }
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {'content': 'Visible draft'},
              },
            ],
          }),
          200,
        );
      });
      final service = await configured(client);
      expect(await service.listModels(), ['a', 'z']);
      final reply = await service.complete(
        AiRequest(
          prompt: 'Read this',
          images: [
            AiImage(Uint8List.fromList([1, 2, 3])),
          ],
        ),
      );
      expect(reply.text, 'Visible draft');
      final body = jsonDecode(requests.last.body) as Map<String, dynamic>;
      final content = body['messages'][1]['content'] as List;
      expect(content[1]['type'], 'image_url');
      expect(
        content[1]['image_url']['url'],
        startsWith('data:image/jpeg;base64,'),
      );
      expect(requests.last.followRedirects, isFalse);
      expect(requests.last.headers['authorization'], 'Bearer test-token');
    },
  );

  test('web search uses responses tools and returns annotations', () async {
    final client = MockClient((request) async {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      expect(body['tools'], [
        {'type': 'web_search'},
      ]);
      return http.Response(
        jsonEncode({
          'output_text': 'Sourced reply',
          'output': [
            {
              'content': [
                {
                  'annotations': [
                    {
                      'url_citation': {
                        'title': 'Guidance',
                        'url': 'https://example.org/guide',
                      },
                    },
                  ],
                },
              ],
            },
          ],
        }),
        200,
      );
    });
    final service = await configured(client);
    await service.saveConfiguration(
      baseUrl: 'https://example.test/v1',
      model: 'gpt-test',
      webSearch: true,
    );
    final reply = await service.complete(
      const AiRequest(prompt: 'Summarize', useWebSearch: true),
    );
    expect(reply.text, 'Sourced reply');
    expect(reply.sources.single.title, 'Guidance');
  });

  test('rejects redirects, invalid JSON, and cleartext providers', () async {
    final redirect = await configured(
      MockClient((_) async => http.Response('', 302)),
    );
    expect(() => redirect.listModels(), throwsA(isA<AiException>()));
    final invalid = await configured(
      MockClient((_) async => http.Response('not json', 200)),
    );
    expect(() => invalid.listModels(), throwsA(isA<AiException>()));
    final service = await configured(
      MockClient((_) async => http.Response('{}', 200)),
    );
    expect(
      () => service.saveConfiguration(
        baseUrl: 'http://unsafe.test',
        model: 'x',
        webSearch: false,
      ),
      throwsA(isA<AiException>()),
    );
  });

  test('parses fenced JSON objects without accepting arrays', () {
    expect(parseAiObject('```json\n{"weeks":[]}\n```')['weeks'], isEmpty);
    expect(() => parseAiObject('[]'), throwsFormatException);
  });
}
