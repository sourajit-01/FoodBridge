import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config.dart';
import '../../../shared/providers.dart';

class SustainabilityAssistantPage extends ConsumerStatefulWidget {
  const SustainabilityAssistantPage({super.key});

  @override
  ConsumerState<SustainabilityAssistantPage> createState() =>
      _SustainabilityAssistantPageState();
}

class _SustainabilityAssistantPageState
    extends ConsumerState<SustainabilityAssistantPage> {
  static const _topics = {
    'prevention': 'Prevent avoidable food waste',
    'coordination': 'Coordinate lower-mileage pickups',
    'packaging': 'Plan reusable container returns',
    'measurement': 'Track program impact',
  };

  bool _busy = false;
  String? _topic;
  String? _answer;
  String? _error;

  Future<void> _ask(String topic) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _topic = topic;
      _answer = null;
      _error = null;
    });
    try {
      final response = await Supabase.instance.client.functions
          .invoke('sustainability', body: {'topic': topic})
          .timeout(const Duration(seconds: 18));
      final data = response.data;
      final answer = data is Map ? data['answer'] : null;
      if (!mounted) return;
      setState(() {
        if (answer is String && answer.trim().isNotEmpty) {
          _answer = answer.trim();
        } else {
          _error = 'No answer was returned. Try again later.';
        }
      });
    } on FunctionException catch (error) {
      if (!mounted) return;
      final details = error.details;
      final code = details is Map ? details['code'] : null;
      setState(() {
        _error = switch (error.status) {
          401 || 403 => 'Sign in again to use the assistant.',
          429 when code == 'quota' =>
            'The daily assistant limit has been reached. Try again tomorrow.',
          429 => 'The assistant is busy. Try again later.',
          404 => 'The assistant is not deployed on this server.',
          503 when code == 'unconfigured' =>
            'AI is not configured on this server.',
          _ => 'The assistant is temporarily unavailable. Try again later.',
        };
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not reach the assistant. Check your connection.';
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final demo = ref.watch(modeProvider);
    final session = !demo && Config.configured
        ? Supabase.instance.client.auth.currentSession
        : null;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Sustainability assistant')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              'Waste less, rescue more',
              style: theme.textTheme.headlineSmall,
            ),
            const SizedBox(height: 8),
            const Text(
              'Explore ideas for reducing waste and improving food-rescue operations. '
              'This tool does not assess food safety or individual donations.',
            ),
            const SizedBox(height: 12),
            const Text(
              'Only the preset question is sent to Google Gemini. Your account and donation details are not sent.',
            ),
            const SizedBox(height: 20),
            if (session == null)
              Text(
                demo
                    ? 'AI is unavailable in demo mode.'
                    : !Config.configured
                    ? 'Connect FoodBridge to its backend to use AI.'
                    : 'Sign in to use the assistant.',
              ),
            for (final entry in _topics.entries)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: OutlinedButton(
                  onPressed: session == null || _busy
                      ? null
                      : () => _ask(entry.key),
                  child: Text(entry.value),
                ),
              ),
            if (_busy) ...[
              const SizedBox(height: 12),
              const LinearProgressIndicator(),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
            ],
            if (_answer != null && _topic != null && session != null)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _topics[_topic]!,
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      Text(_answer!),
                      const SizedBox(height: 12),
                      Text(
                        'Generated by Gemini · General education only',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
