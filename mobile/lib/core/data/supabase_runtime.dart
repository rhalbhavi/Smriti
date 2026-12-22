import 'package:supabase_flutter/supabase_flutter.dart';

abstract final class SupabaseRuntime {
  static const url = String.fromEnvironment('SUPABASE_URL');
  static const publishableKey =
      String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
  static const isConfigured = url != '' && publishableKey != '';
  static bool get isInitialized =>
      isConfigured && Supabase.instance.isInitialized;

  static Future<void> initialize() async {
    if (isConfigured) {
      await Supabase.initialize(url: url, publishableKey: publishableKey);
    }
  }

  static SupabaseClient? get client =>
      isInitialized ? Supabase.instance.client : null;
}
