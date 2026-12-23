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
    final trimmed = entered.trim();
    final digits = trimmed.replaceAll(RegExp(r'\D'), '');
    final callingDigits = callingCode.substring(1);
    if (trimmed.startsWith('+') && !digits.startsWith(callingDigits)) {
      throw const FormatException(
          'The phone number does not match the selected country code.');
    }
    var national = trimmed.startsWith('+')
        ? digits.substring(callingDigits.length)
        : digits;
    if (callingCode == '+91' && national.startsWith('0')) {
      throw const FormatException(
          'Enter the 10-digit mobile number without a leading 0.');
    }
    if (callingCode != '+91' && national.startsWith('0')) {
      national = national.replaceFirst(RegExp(r'^0+'), '');
    }
    if (callingCode == '+91' && !RegExp(r'^[6-9]\d{9}$').hasMatch(national)) {
      throw const FormatException(
          'Enter a valid 10-digit Indian mobile number.');
    }
    final requiredLength = switch (callingCode) {
      '+1' || '+44' => 10,
      '+61' => 9,
      '+65' => 8,
      _ => null,
    };
    if ((requiredLength != null && national.length != requiredLength) ||
        national.length < 7 ||
        national.length > 14 ||
        national.startsWith('0')) {
      throw const FormatException('Enter a valid phone number.');
    }
    return normalizeInternationalPhone('$callingCode$national');
  }

  static String normalizeInternationalPhone(String entered) {
    final value = entered.trim();
    final digits = value.replaceAll(RegExp(r'\D'), '');
    if (!value.startsWith('+') ||
        !RegExp(r'^[1-9]\d{7,14}$').hasMatch(digits)) {
      throw const FormatException(
          'Enter the new phone number with its country code, for example +919876543210.');
    }
    return '+$digits';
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
        authScreenLaunchMode: kIsWeb
            ? LaunchMode.platformDefault
            : LaunchMode.externalApplication,
      );

  Future<bool> linkProvider(OAuthProvider provider) =>
      _client.auth.linkIdentity(
        provider,
        redirectTo: kIsWeb ? null : nativeRedirect,
        authScreenLaunchMode: kIsWeb
            ? LaunchMode.platformDefault
            : LaunchMode.externalApplication,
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
