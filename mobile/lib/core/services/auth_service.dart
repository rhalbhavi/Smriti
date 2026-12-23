import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/supabase_runtime.dart';

class AuthService {
  static const nativeRedirect = 'smriti://login-callback';

  SupabaseClient get _client {
    final client = SupabaseRuntime.client;
    if (client == null) {
      throw const AuthException(
          'Cloud sign-in is not configured for this Smriti build.');
    }
    return client;
  }

  static String normalizePhone(String callingCode, String entered) {
    final digits = entered.replaceAll(RegExp(r'\D'), '');
    if (callingCode == '+91' && digits.startsWith('0')) {
      throw const FormatException('Enter the 10-digit mobile number without a leading 0.');
    }
    final national = callingCode == '+91' ? digits : digits;
    if (callingCode == '+91' &&
        !RegExp(r'^[6-9]\d{9}$').hasMatch(national)) {
      throw const FormatException('Enter a valid 10-digit Indian mobile number.');
    }
    if (national.length < 7 || national.length > 14) {
      throw const FormatException('Enter a valid phone number.');
    }
    return '$callingCode$national';
  }

  Future<void> sendPhoneOtp(String phone) => _client.auth.signInWithOtp(
        phone: phone,
        shouldCreateUser: true,
      );

  Future<AuthResponse> verifyPhoneOtp(String phone, String token) =>
      _client.auth.verifyOTP(phone: phone, token: token, type: OtpType.sms);

  Future<void> resendPhoneOtp(String phone) async {
    await _client.auth.resend(phone: phone, type: OtpType.sms);
  }

  Future<bool> signInWithProvider(OAuthProvider provider) =>
      _client.auth.signInWithOAuth(
        provider,
        redirectTo: kIsWeb ? null : nativeRedirect,
        authScreenLaunchMode:
            kIsWeb ? LaunchMode.platformDefault : LaunchMode.externalApplication,
      );

  Future<bool> linkProvider(OAuthProvider provider) => _client.auth.linkIdentity(
        provider,
        redirectTo: kIsWeb ? null : nativeRedirect,
        authScreenLaunchMode:
            kIsWeb ? LaunchMode.platformDefault : LaunchMode.externalApplication,
      );

  Future<void> addRecoveryEmail(String email) async {
    await _client.auth.updateUser(UserAttributes(email: email.trim()));
  }

  Future<void> requestPhoneChange(String phone) async {
    await _client.auth.updateUser(UserAttributes(phone: phone));
  }

  Future<void> verifyPhoneChange(String phone, String token) async {
    await _client.auth.verifyOTP(
      phone: phone,
      token: token,
      type: OtpType.phoneChange,
    );
  }
}
