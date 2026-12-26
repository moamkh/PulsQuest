import 'package:flutter/material.dart';

import '../services/ai_contract.dart';
import '../services/ai_service.dart';
import '../theme.dart';

Future<bool> confirmAiAction(
  BuildContext context,
  AiClient ai, {
  required String action,
  required String data,
  bool webSearch = false,
}) async {
  if (!ai.isConfigured) {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Connect AI first'),
        content: const Text(
          'Offline entry and editing remain available. Add an HTTPS provider and token in Settings before using AI.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ],
      ),
    );
    return false;
  }
  return await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('Send for $action?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Destination',
                style: TextStyle(color: QuestColors.muted),
              ),
              SelectableText(
                ai.disclosureLabel,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 16),
              const Text(
                'Data sent',
                style: TextStyle(color: QuestColors.muted),
              ),
              Text(data),
              if (webSearch) ...[
                const SizedBox(height: 12),
                const Text(
                  'Web search is enabled. The provider may send relevant query text to its search tool and return public sources.',
                ),
              ],
              const SizedBox(height: 16),
              const Text('Nothing is sent until you choose Send.'),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Send'),
            ),
          ],
        ),
      ) ??
      false;
}

void showAiError(BuildContext context, Object error) {
  if (!context.mounted) return;
  final message = error is AiException
      ? error.message
      : 'The AI action could not be completed.';
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}
