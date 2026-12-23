import 'package:supabase_flutter/supabase_flutter.dart';

import 'supabase_secure_local_storage.dart';

abstract final class SupabaseRuntime {
  static const url = String.fromEnvironment('SUPABASE_URL');
  static const publishableKey =
      String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
  static const isConfigured = url != '' && publishableKey != '';
  static bool get isInitialized =>
      isConfigured && Supabase.instance.isInitialized;

  static Future<void> initialize() async {
    if (isConfigured) {
      await Supabase.initialize(
        url: url,
        publishableKey: publishableKey,
        authOptions: const FlutterAuthClientOptions(
          authFlowType: AuthFlowType.pkce,
          autoRefreshToken: true,
          localStorage: SupabaseSecureLocalStorage(
            persistSessionKey: 'smriti-auth-session-v1',
          ),
        ),
      );
    }
  }

  static SupabaseClient? get client =>
      isInitialized ? Supabase.instance.client : null;
}
