import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import 'ai_contract.dart';
import '../state/app_state.dart';

const cupAiBaseUrl = 'https://api.cupai.ir/v1';
const healthSummarySystemPrompt = '''
You support personal record keeping, not diagnosis. Compare only the user's own values,
report reference ranges, units, and dates. Never invent measurements, sources, or medical
facts. Distinguish measurement from AI estimate and explain uncertainty. Use authoritative
clinical guidance when web search is available and cite returned sources. Encourage qualified
clinician follow-up for abnormal or persistent findings. For chest pain, severe trouble
breathing, fainting, one-sided weakness, suicidal thoughts, or other urgent symptoms, advise
seeking emergency or urgent medical care now rather than relying on this app.
''';

class AiService extends AiClient {
  AiService(
    this.state, {
    http.Client? client,
    FlutterSecureStorage secureStorage = const FlutterSecureStorage(),
  }) : _client = client ?? http.Client(),
       _secureStorage = secureStorage {
    final saved = state.preferences['aiConfiguration'];
    final configuration = saved is Map ? saved : const {};
    _baseUrl =
        configuration['baseUrl'] as String? ??
        state.preferences['aiBaseUrl'] as String? ??
        cupAiBaseUrl;
    _model =
        configuration['model'] as String? ??
        state.preferences['aiModel'] as String? ??
        'gpt-6-luna';
    _webSearch =
        configuration['webSearch'] == true ||
        (saved is! Map && state.preferences['aiWebSearch'] == true);
  }

  final AppState state;
  final http.Client _client;
  final FlutterSecureStorage _secureStorage;
  late String _baseUrl;
  late String _model;
  String _token = '';
  bool _webSearch = false;

  String get baseUrl => _baseUrl;
  String get model => _model;
  bool get webSearch => _webSearch;
  bool get hasToken => _token.isNotEmpty;

  Future<void> initialize() async {
    _token = await _secureStorage.read(key: _tokenKey(_baseUrl)) ?? '';
    notifyListeners();
  }

  String _tokenKey(String base) =>
      'pulse_quest_provider_token_${base64Url.encode(utf8.encode(base))}';

  Uri _uri(String path) {
    final base = Uri.parse(_baseUrl.trim());
    if (base.scheme != 'https' || base.host.isEmpty || base.hasQuery) {
      throw const AiException(
        'Use a valid HTTPS API base URL without a query string.',
      );
    }
    final normalized = base.path.endsWith('/')
        ? base.path.substring(0, base.path.length - 1)
        : base.path;
    return base.replace(path: '$normalized$path');
  }

  @override
  String get disclosureLabel {
    final uri = Uri.tryParse(_baseUrl);
    return '$_model at ${uri?.host.isNotEmpty == true ? uri!.host : _baseUrl}';
  }

  @override
  bool get isConfigured {
    final uri = Uri.tryParse(_baseUrl);
    return uri != null &&
        uri.scheme == 'https' &&
        uri.host.isNotEmpty &&
        _token.isNotEmpty &&
        _model.trim().isNotEmpty;
  }

  Future<void> saveConfiguration({
    required String baseUrl,
    required String model,
    String? token,
    required bool webSearch,
    bool clearToken = false,
  }) async {
    final uri = Uri.parse(baseUrl.trim());
    if (uri.scheme != 'https' || uri.host.isEmpty) {
      throw const AiException('The provider must use a valid HTTPS URL.');
    }
    if (model.trim().isEmpty) throw const AiException('Enter a model name.');
    final nextBase = baseUrl.trim().replaceFirst(RegExp(r'/$'), '');
    final nextModel = model.trim();
    final key = _tokenKey(nextBase);
    final previousToken = await _secureStorage.read(key: key) ?? '';
    final nextToken = clearToken
        ? ''
        : token != null && token.isNotEmpty
        ? token
        : nextBase == _baseUrl
        ? _token
        : previousToken;
    try {
      if (clearToken) {
        await _secureStorage.delete(key: key);
      } else if (token != null && token.isNotEmpty) {
        await _secureStorage.write(key: key, value: token);
      }
      await state.setPreference('aiConfiguration', {
        'baseUrl': nextBase,
        'model': nextModel,
        'webSearch': webSearch,
      });
    } catch (_) {
      if (clearToken || (token != null && token.isNotEmpty)) {
        try {
          if (previousToken.isEmpty) {
            await _secureStorage.delete(key: key);
          } else {
            await _secureStorage.write(key: key, value: previousToken);
          }
        } catch (_) {
          // The active configuration remains unchanged; no partial state is activated.
        }
      }
      rethrow;
    }
    _baseUrl = nextBase;
    _model = nextModel;
    _webSearch = webSearch;
    _token = nextToken;
    notifyListeners();
  }

  Future<void> removeToken() async {
    await _secureStorage.delete(key: _tokenKey(_baseUrl));
    _token = '';
    notifyListeners();
  }

  Future<http.Response> _send(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Duration timeout = const Duration(seconds: 45),
  }) async {
    if (!isConfigured) {
      throw const AiException(
        'Add and save a provider token in Settings first.',
      );
    }
    final request = http.Request(method, _uri(path))
      ..followRedirects = false
      ..maxRedirects = 0
      ..headers.addAll({
        'Authorization': 'Bearer $_token',
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      });
    if (body != null) request.body = jsonEncode(body);
    try {
      final streamed = await _client.send(request).timeout(timeout);
      final response = await http.Response.fromStream(
        streamed,
      ).timeout(timeout);
      if (response.statusCode >= 300 && response.statusCode < 400) {
        throw const AiException(
          'The provider returned a redirect; it was not followed.',
        );
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        if (path == '/responses' &&
            const {400, 404}.contains(response.statusCode)) {
          throw AiException(
            'Web search is unsupported or rejected by this provider/model (${response.statusCode}). '
            'Disable web search or use a provider that supports /responses with web_search. ${_httpError(response)}',
          );
        }
        throw AiException(_httpError(response));
      }
      return response;
    } on TimeoutException {
      throw const AiException(
        'The provider timed out. Check the endpoint and try again.',
      );
    } on AiException {
      rethrow;
    } catch (_) {
      throw const AiException(
        'Could not reach the provider. Check the endpoint and network.',
      );
    }
  }

  String _httpError(http.Response response) {
    var detail = '';
    try {
      final json = jsonDecode(response.body);
      if (json is Map && json['error'] is Map) {
        detail = json['error']['message']?.toString() ?? '';
      }
    } on FormatException {
      // The status code is sufficient when a provider returns non-JSON errors.
    }
    final safeDetail = detail.length > 240 ? detail.substring(0, 240) : detail;
    return 'Provider error ${response.statusCode}${safeDetail.isEmpty ? '' : ': $safeDetail'}';
  }

  Map<String, dynamic> _json(http.Response response) {
    try {
      final value = jsonDecode(response.body);
      if (value is Map<String, dynamic>) return value;
    } on FormatException {
      // Handled below without exposing the response body, which may echo input.
    }
    throw const AiException('The provider returned an invalid JSON response.');
  }

  @override
  Future<List<String>> listModels() async {
    final json = _json(
      await _send('GET', '/models', timeout: const Duration(seconds: 20)),
    );
    final data = json['data'];
    if (data is! List) {
      throw const AiException('The /models response has no data list.');
    }
    return data
        .map((item) => item is Map ? item['id']?.toString() : null)
        .whereType<String>()
        .toList()
      ..sort();
  }

  @override
  Future<String> testConnection() async {
    final reply = await complete(
      const AiRequest(
        prompt: 'Reply with exactly: Pulse Quest connection OK.',
        systemPrompt:
            'You are a connection test. Follow the user instruction exactly.',
      ),
    );
    return reply.text;
  }

  @override
  Future<AiReply> complete(AiRequest request) async {
    if (_webSearch && request.useWebSearch) return _responses(request);
    final messages = <Map<String, dynamic>>[
      {'role': 'system', 'content': request.systemPrompt},
      {
        'role': 'user',
        'content': request.images.isEmpty
            ? request.prompt
            : [
                {'type': 'text', 'text': request.prompt},
                for (final image in request.images)
                  {
                    'type': 'image_url',
                    'image_url': {
                      'url':
                          'data:${image.mimeType};base64,${base64Encode(image.bytes)}',
                    },
                  },
              ],
      },
    ];
    final json = _json(
      await _send(
        'POST',
        '/chat/completions',
        body: {'model': _model, 'messages': messages, 'temperature': 0.1},
        timeout: const Duration(seconds: 75),
      ),
    );
    final choices = json['choices'];
    if (choices is! List || choices.isEmpty || choices.first is! Map) {
      throw const AiException('The chat response contains no choices.');
    }
    final message = choices.first['message'];
    if (message is! Map) {
      throw const AiException('The chat response contains no message.');
    }
    final text = _contentText(message['content']);
    if (text.isEmpty) {
      throw const AiException('The provider returned an empty reply.');
    }
    return AiReply(text: text, sources: _sources(message['annotations']));
  }

  Future<AiReply> _responses(AiRequest request) async {
    final input = <Map<String, dynamic>>[
      {
        'role': 'system',
        'content': [
          {'type': 'input_text', 'text': request.systemPrompt},
        ],
      },
      {
        'role': 'user',
        'content': [
          {'type': 'input_text', 'text': request.prompt},
          for (final image in request.images)
            {
              'type': 'input_image',
              'image_url':
                  'data:${image.mimeType};base64,${base64Encode(image.bytes)}',
            },
        ],
      },
    ];
    final json = _json(
      await _send(
        'POST',
        '/responses',
        body: {
          'model': _model,
          'input': input,
          'tools': [
            {'type': 'web_search'},
          ],
        },
        timeout: const Duration(seconds: 90),
      ),
    );
    var text = json['output_text']?.toString() ?? '';
    final sources = <AiSource>[];
    if (json['output'] is List) {
      for (final item in json['output'] as List) {
        if (item is! Map || item['content'] is! List) continue;
        for (final content in item['content'] as List) {
          if (content is! Map) continue;
          if (text.isEmpty) text = _contentText(content);
          sources.addAll(_sources(content['annotations']));
        }
      }
    }
    if (text.isEmpty) {
      throw const AiException('The responses API returned no text.');
    }
    if (sources.isEmpty) {
      text +=
          '\n\nNo web sources were returned; this reply may not have used web search.';
    }
    return AiReply(text: text, sources: sources);
  }

  String _contentText(dynamic content) {
    if (content is String) return content.trim();
    if (content is List) {
      return content
          .whereType<Map>()
          .map((part) => part['text'] ?? part['output_text'] ?? '')
          .join('\n')
          .trim();
    }
    if (content is Map) {
      return (content['text'] ?? content['output_text'] ?? '')
          .toString()
          .trim();
    }
    return '';
  }

  List<AiSource> _sources(dynamic annotations) {
    if (annotations is! List) return const [];
    return annotations
        .whereType<Map>()
        .map((annotation) {
          final citation = annotation['url_citation'];
          final source = citation is Map ? citation : annotation;
          final url = source['url']?.toString() ?? '';
          return AiSource(title: source['title']?.toString() ?? url, url: url);
        })
        .where((source) => source.url.startsWith('https://'))
        .toList();
  }
}

class AiException implements Exception {
  const AiException(this.message);
  final String message;
  @override
  String toString() => message;
}
