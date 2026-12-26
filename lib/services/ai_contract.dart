import 'dart:convert';

import 'package:flutter/foundation.dart';

class AiImage {
  const AiImage(this.bytes, {this.mimeType = 'image/jpeg'});
  final Uint8List bytes;
  final String mimeType;
}

class AiRequest {
  const AiRequest({
    required this.prompt,
    this.systemPrompt =
        'Be accurate, concise, and explicit about uncertainty. Never invent data.',
    this.images = const [],
    this.useWebSearch = false,
  });

  final String prompt;
  final String systemPrompt;
  final List<AiImage> images;
  final bool useWebSearch;
}

class AiSource {
  const AiSource({required this.title, required this.url});
  final String title;
  final String url;
}

class AiReply {
  const AiReply({required this.text, this.sources = const []});
  final String text;
  final List<AiSource> sources;
}

abstract class AiClient extends ChangeNotifier {
  String get disclosureLabel;
  bool get isConfigured;
  Future<List<String>> listModels();
  Future<String> testConnection();
  Future<AiReply> complete(AiRequest request);
}

Map<String, dynamic> parseAiObject(String text) {
  final cleaned = text
      .trim()
      .replaceFirst(RegExp(r'^```(?:json)?\s*'), '')
      .replaceFirst(RegExp(r'\s*```$'), '');
  try {
    final value = jsonDecode(cleaned);
    if (value is Map<String, dynamic>) return value;
  } on FormatException {
    final start = cleaned.indexOf('{');
    final end = cleaned.lastIndexOf('}');
    if (start >= 0 && end > start) {
      final value = jsonDecode(cleaned.substring(start, end + 1));
      if (value is Map<String, dynamic>) return value;
    }
    rethrow;
  }
  throw const FormatException('The AI response was not a JSON object.');
}
