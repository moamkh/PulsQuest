import 'package:flutter/material.dart';

import '../../services/ai_service.dart';
import '../../state/app_state.dart';
import '../../theme.dart';
import '../../widgets/ai_consent.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.state, required this.ai});
  final AppState state;
  final AiService ai;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _base;
  late final TextEditingController _model;
  final _token = TextEditingController();
  bool _custom = false;
  bool _obscure = true;
  bool _webSearch = false;
  bool _busy = false;
  String? _status;

  @override
  void initState() {
    super.initState();
    _base = TextEditingController(text: widget.ai.baseUrl);
    _model = TextEditingController(text: widget.ai.model);
    _custom = widget.ai.baseUrl != cupAiBaseUrl;
    _webSearch = widget.ai.webSearch;
  }

  @override
  void dispose() {
    _base.dispose();
    _model.dispose();
    _token.dispose();
    super.dispose();
  }

  Future<bool> _save() async {
    setState(() => _busy = true);
    try {
      await widget.ai.saveConfiguration(
        baseUrl: _base.text,
        model: _model.text,
        token: _token.text,
        webSearch: _webSearch,
      );
      _token.clear();
      setState(() => _status = 'Saved. Token remains private on this device.');
      return true;
    } catch (error) {
      if (mounted) showAiError(context, error);
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _action(String label, Future<dynamic> Function() action) async {
    if (!await _save() || !widget.ai.isConfigured || !mounted) return;
    setState(() {
      _busy = true;
      _status = null;
    });
    try {
      final result = await action();
      if (result is List<String>) {
        if (!mounted) return;
        final selected = await showDialog<String>(
          context: context,
          builder: (context) => SimpleDialog(
            title: Text('$label · choose a model'),
            children: result.isEmpty
                ? [
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text('No models returned.'),
                    ),
                  ]
                : result
                      .map(
                        (model) => SimpleDialogOption(
                          onPressed: () => Navigator.pop(context, model),
                          child: Text(model),
                        ),
                      )
                      .toList(),
          ),
        );
        if (selected != null) _model.text = selected;
        setState(
          () => _status = selected == null
              ? '${result.length} models available.'
              : 'Model selected. Save to use it.',
        );
      } else {
        setState(() => _status = 'Test reply: ${result.toString()}');
      }
    } catch (error) {
      if (mounted) showAiError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _removeToken() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove saved token?'),
        content: Text(
          'Remove the token bound to ${widget.ai.baseUrl} from secure device storage? Other endpoint tokens are unchanged.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove token'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.ai.removeToken();
      if (mounted) setState(() => _status = 'Token removed for this endpoint.');
    } catch (error) {
      if (mounted) showAiError(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('AI & privacy')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text(
            'OPTIONAL AI COMPANION',
            style: TextStyle(
              color: QuestColors.mint,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Manual tracking works fully offline. AI calls happen only after a confirmation that names the destination and data.',
            style: TextStyle(color: QuestColors.muted, height: 1.4),
          ),
          const SizedBox(height: 24),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('CupAI preset')),
              ButtonSegment(value: true, label: Text('Custom')),
            ],
            selected: {_custom},
            onSelectionChanged: (value) => setState(() {
              _custom = value.first;
              _base.text = _custom ? '' : cupAiBaseUrl;
            }),
          ),
          if (!_custom) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: QuestColors.apricot.withValues(alpha: .1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Text(
                'Tentative preset: verify the CupAI endpoint, model availability, and privacy terms before entering a key.',
                style: TextStyle(color: QuestColors.apricot),
              ),
            ),
          ],
          const SizedBox(height: 16),
          TextField(
            controller: _base,
            enabled: _custom,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(
              labelText: 'OpenAI-compatible HTTPS base URL',
              hintText: 'https://provider.example/v1',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _model,
            decoration: const InputDecoration(
              labelText: 'Model',
              hintText: 'gpt-6-luna',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _token,
            obscureText: _obscure,
            enableSuggestions: false,
            autocorrect: false,
            decoration: InputDecoration(
              labelText: widget.ai.hasToken
                  ? 'Replace saved token'
                  : 'Provider token',
              hintText: widget.ai.hasToken
                  ? '••••••••  (leave blank to keep)'
                  : 'Not stored in app JSON',
              suffixIcon: IconButton(
                tooltip: _obscure ? 'Show token' : 'Hide token',
                onPressed: () => setState(() => _obscure = !_obscure),
                icon: Icon(_obscure ? Icons.visibility_off : Icons.visibility),
              ),
            ),
          ),
          const SizedBox(height: 12),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Opt in to web search for summaries'),
            subtitle: const Text(
              'Uses /responses with web_search. Sources are shown only when returned.',
            ),
            value: _webSearch,
            onChanged: (value) => setState(() => _webSearch = value),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              FilledButton.icon(
                onPressed: _busy ? null : _save,
                icon: const Icon(Icons.save_outlined),
                label: const Text('Save'),
              ),
              OutlinedButton(
                onPressed: _busy
                    ? null
                    : () => _action('Models', widget.ai.listModels),
                child: const Text('List models'),
              ),
              OutlinedButton(
                onPressed: _busy
                    ? null
                    : () => _action('Connection', widget.ai.testConnection),
                child: const Text('Send real test'),
              ),
              if (widget.ai.hasToken)
                OutlinedButton.icon(
                  onPressed: _busy ? null : _removeToken,
                  icon: const Icon(Icons.key_off_outlined),
                  label: const Text('Remove endpoint token'),
                ),
            ],
          ),
          if (_busy) ...[
            const SizedBox(height: 20),
            const Center(child: CircularProgressIndicator()),
          ],
          if (_status != null) ...[
            const SizedBox(height: 20),
            SelectableText(
              _status!,
              style: const TextStyle(color: QuestColors.mint),
            ),
          ],
          const SizedBox(height: 28),
          const ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.lock_outline, color: QuestColors.mint),
            title: Text('Local-first storage'),
            subtitle: Text(
              'Entries and imported photos are AES-GCM encrypted on this device. Android backup is disabled. Deleting an entry also deletes its imported photos.',
            ),
          ),
          const ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              Icons.health_and_safety_outlined,
              color: QuestColors.apricot,
            ),
            title: Text('Records, not diagnosis'),
            subtitle: Text(
              'AI can be wrong and may decline estimates. Confirm urgent symptoms with a qualified clinician or emergency service.',
            ),
          ),
        ],
      ),
    );
  }
}
