import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/supabase_runtime.dart';

class AuthService {
  static const nativeRedirect = 'smriti://login-callback';

  static String friendlyError(String message) {
    final lower = message.toLowerCase();
    if (lower.contains('expired')) {
      return 'That code has expired. Request a new one.';
    }
    if (lower.contains('invalid') ||
        lower.contains('otp') ||
        lower.contains('token')) {
      return 'That code does not appear to be correct. Please try again.';
    }
    if (lower.contains('rate') || lower.contains('too many')) {
      return 'Please wait a little while before trying again.';
    }
    if (lower.contains('already') || lower.contains('exists')) {
      return 'This number could not be linked. Check the number or sign in to the account that uses it.';
    }
    return 'We could not complete verification. Check your connection and try again.';
  }

  /// Errors from requesting an SMS happen before a code exists, so never show
  /// the verification-code error here.
  static String phoneSendError(
    String message, {
    String? errorType,
    String? statusCode,
  }) {
    final lower = message.toLowerCase();
    if ((errorType == 'AuthRetryableFetchException' && statusCode == null) ||
        lower.contains('socketexception') ||
        lower.contains('failed host lookup') ||
        lower.contains('xmlhttprequest error') ||
        lower.contains('failed to fetch') ||
        lower.contains('networkerror') ||
        lower.contains('connection closed') ||
        lower.contains('connection reset')) {
      return 'Could not reach Supabase. Check your network or DNS connection, then try again.';
    }
    if (lower.contains('rate') || lower.contains('too many')) {
      return 'Please wait a little while before requesting another code.';
    }
    if (lower.contains('phone_provider_disabled') ||
        lower.contains('phone provider is not enabled') ||
        lower.contains('phone signups are disabled')) {
      return 'Phone sign-in is unavailable right now. Please try another sign-in method.';
    }
    if (lower.contains('invalid phone') || lower.contains('invalid number')) {
      return 'Check the phone number and country code, then try again.';
    }
    return 'We could not send an SMS. Check the number and try again shortly.';
  }

  SupabaseClient get _client {
    final client = SupabaseRuntime.client;
    if (client == null) {
      throw const AuthException(
        'Cloud sign-in is not configured for this Smriti build.',
      );
    }
    return client;
  }

  static String normalizePhone(String callingCode, String entered) {
    final trimmed = entered.trim();
    final digits = trimmed.replaceAll(RegExp(r'\D'), '');
    final callingDigits = callingCode.substring(1);
    if (trimmed.startsWith('+') && !digits.startsWith(callingDigits)) {
      throw const FormatException(
        'The phone number does not match the selected country code.',
      );
    }
    var national = trimmed.startsWith('+')
        ? digits.substring(callingDigits.length)
        : digits;
    if (callingCode == '+91' && national.startsWith('0')) {
      throw const FormatException(
        'Enter the 10-digit mobile number without a leading 0.',
      );
    }
    if (callingCode != '+91' && national.startsWith('0')) {
      national = national.replaceFirst(RegExp(r'^0+'), '');
    }
    if (callingCode == '+91' && !RegExp(r'^[6-9]\d{9}$').hasMatch(national)) {
      throw const FormatException(
        'Enter a valid 10-digit Indian mobile number.',
      );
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
        'Enter the new phone number with its country code, for example +919876543210.',
      );
    }
    return '+$digits';
  }

  Future<void> sendPhoneOtp(
    String phone, {
    OtpChannel channel = OtpChannel.sms,
  }) => _client.auth.signInWithOtp(
    phone: phone,
    shouldCreateUser: true,
    channel: channel,
  );

  Future<AuthResponse> verifyPhoneOtp(String phone, String token) =>
      _client.auth.verifyOTP(phone: phone, token: token, type: OtpType.sms);

  Future<void> resendPhoneOtp(
    String phone, {
    OtpChannel channel = OtpChannel.sms,
  }) => _client.auth.signInWithOtp(
    phone: phone,
    shouldCreateUser: true,
    channel: channel,
  );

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

  Future<void> resendPhoneChange(String phone) async {
    await _client.auth.resend(type: OtpType.phoneChange, phone: phone);
  }

  Future<AuthResponse> verifyPhoneChange(String phone, String token) async {
    final response = await _client.auth.verifyOTP(
      phone: phone,
      token: token,
      type: OtpType.phoneChange,
    );
    if (response.user?.phoneConfirmedAt == null) {
      throw const AuthException('Phone verification could not be confirmed.');
    }
    return response;
  }
}
