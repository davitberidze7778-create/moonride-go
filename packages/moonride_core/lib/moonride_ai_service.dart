import 'package:supabase_flutter/supabase_flutter.dart';

/// Authenticated client for the MOONRIDE in-app AI assistant.
/// The OpenAI API key remains exclusively in Supabase Edge Function secrets.
class MoonrideAiService {
  MoonrideAiService({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  Future<String> reply({
    required List<Map<String, String>> messages,
  }) async {
    final response = await _client.functions.invoke(
      'moonride-ai-assistant',
      body: {'messages': messages},
    );

    final payload = response.data;
    if (response.status < 200 || response.status >= 300) {
      final message = payload is Map && payload['error'] is String
          ? payload['error'] as String
          : 'AI assistant is temporarily unavailable.';
      throw Exception(message);
    }
    if (payload is! Map || payload['answer'] is! String) {
      throw const FormatException('AI assistant returned an invalid response.');
    }
    return (payload['answer'] as String).trim();
  }
}
