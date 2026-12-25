import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/data/supabase_runtime.dart';
import '../../core/localization/app_strings.dart';
import '../../core/services/auth_service.dart';
import '../../core/theme/app_theme.dart';

class PhoneVerificationScreen extends StatefulWidget {
  const PhoneVerificationScreen({
    super.key,
    required this.user,
    required this.onVerified,
  });

  final User user;
  final ValueChanged<User> onVerified;

  @override
  State<PhoneVerificationScreen> createState() =>
      _PhoneVerificationScreenState();
}

class _PhoneVerificationScreenState extends State<PhoneVerificationScreen> {
  static const _countries = <({String label, String code})>[
    (label: 'India', code: '+91'),
    (label: 'United States', code: '+1'),
    (label: 'United Kingdom', code: '+44'),
    (label: 'Canada', code: '+1'),
    (label: 'Australia', code: '+61'),
    (label: 'New Zealand', code: '+64'),
    (label: 'Singapore', code: '+65'),
  ];

  final _auth = AuthService();
  final _phone = TextEditingController();
  final _otp = TextEditingController();
  String _countryCode = '+91';
  String? _normalizedPhone;
  String? _error;
  bool _codeSent = false;
  bool _busy = false;
  int _resendSeconds = 0;
  Timer? _resendTimer;

  bool get _canSend {
    try {
      AuthService.normalizePhone(_countryCode, _phone.text);
      return true;
    } on FormatException {
      return false;
    }
  }

  String get _maskedPhone {
    final phone = _normalizedPhone ?? '';
    if (phone.length < 5) return phone;
    return '${phone.substring(0, phone.length - 4)}•••• ${phone.substring(phone.length - 4)}';
  }

  @override
  void dispose() {
    _resendTimer?.cancel();
    _phone.dispose();
    _otp.dispose();
    super.dispose();
  }

  Future<void> _sendCode() async {
    if (_busy) return;
    String number;
    try {
      number = AuthService.normalizePhone(_countryCode, _phone.text);
    } on FormatException catch (error) {
      setState(() => _error = error.message);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      // updateUser links the phone to this existing authenticated identity.
      // signInWithOtp here would risk creating a separate account.
      await _auth.requestPhoneChange(number);
      if (!mounted) return;
      setState(() {
        _normalizedPhone = number;
        _codeSent = true;
      });
      _startResendTimer();
    } on AuthException catch (error) {
      if (mounted) setState(() => _error = _friendlyError(error));
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'We could not send a code. Please try again shortly.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _startResendTimer() {
    _resendTimer?.cancel();
    setState(() => _resendSeconds = 60);
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return timer.cancel();
      if (_resendSeconds <= 1) {
        timer.cancel();
        setState(() => _resendSeconds = 0);
      } else {
        setState(() => _resendSeconds--);
      }
    });
  }

  Future<void> _resendCode() async {
    final phone = _normalizedPhone;
    if (phone == null || _busy || _resendSeconds > 0) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _auth.resendPhoneChange(phone);
      _startResendTimer();
    } on AuthException catch (error) {
      if (mounted) setState(() => _error = _friendlyError(error));
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'We could not resend the code. Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verifyCode() async {
    final phone = _normalizedPhone;
    final token = _otp.text.trim();
    if (phone == null || token.length != 6 || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final response = await _auth.verifyPhoneChange(phone, token);
      final user = response.user;
      if (user == null || user.phoneConfirmedAt == null) {
        throw const AuthException('Phone verification could not be confirmed.');
      }
      widget.onVerified(user);
    } on AuthException catch (error) {
      if (mounted) setState(() => _error = _friendlyError(error));
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'We could not verify that code. Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _friendlyError(AuthException error) =>
      AuthService.friendlyError(error.message);

  void _changeNumber() {
    _resendTimer?.cancel();
    setState(() {
      _codeSent = false;
      _normalizedPhone = null;
      _resendSeconds = 0;
      _error = null;
      _otp.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    return Scaffold(
      backgroundColor: AppTheme.onboardingBlue,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.all(20),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircleAvatar(
                          radius: 30,
                          backgroundColor: AppTheme.goldSoft,
                          child: Icon(
                            _codeSent
                                ? Icons.sms_outlined
                                : Icons.phone_android_outlined,
                            color: AppTheme.ink,
                            size: 28,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          _codeSent
                              ? strings.get('enterVerificationCode')
                              : strings.get('verifyPhone'),
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _codeSent
                              ? '${strings.get('codeSentTo')} $_maskedPhone'
                              : strings.get('verifyPhoneDescription'),
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                        const SizedBox(height: 18),
                        if (!_codeSent) ...[
                          Align(
                            alignment: Alignment.centerLeft,
                            child: Text(strings.get('mobileNumber')),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              SizedBox(
                                width: 120,
                                child: DropdownButtonFormField<String>(
                                  initialValue: _countryCode,
                                  isExpanded: true,
                                  decoration: const InputDecoration(
                                    border: OutlineInputBorder(),
                                    contentPadding: EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 12,
                                    ),
                                  ),
                                  items: [
                                    for (final country in _countries)
                                      DropdownMenuItem(
                                        value: country.code,
                                        child: Text(
                                          '${country.code} ${country.label}',
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                  ],
                                  onChanged: _busy
                                      ? null
                                      : (value) => setState(
                                          () => _countryCode = value ?? '+91',
                                        ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: TextField(
                                  controller: _phone,
                                  enabled: !_busy,
                                  keyboardType: TextInputType.phone,
                                  autofillHints: const [
                                    AutofillHints.telephoneNumber,
                                  ],
                                  inputFormatters: [
                                    FilteringTextInputFormatter.allow(
                                      RegExp(r'[0-9 +()-]'),
                                    ),
                                  ],
                                  onChanged: (_) =>
                                      setState(() => _error = null),
                                  decoration: InputDecoration(
                                    labelText: strings.get('mobileNumber'),
                                    border: const OutlineInputBorder(),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppTheme.screenTint,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.verified_user_outlined,
                                      size: 16,
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        strings.get('privacyMatters'),
                                        style: Theme.of(
                                          context,
                                        ).textTheme.titleSmall,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  strings.get('phonePrivacyCopy'),
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton(
                              onPressed: _canSend && !_busy ? _sendCode : null,
                              child: _busy
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : Text(strings.get('sendVerificationCode')),
                            ),
                          ),
                        ] else ...[
                          TextField(
                            controller: _otp,
                            enabled: !_busy,
                            keyboardType: TextInputType.number,
                            textAlign: TextAlign.center,
                            autofillHints: const [AutofillHints.oneTimeCode],
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(6),
                            ],
                            decoration: InputDecoration(
                              labelText: strings.get('verificationCode'),
                              hintText: '••••••',
                              border: const OutlineInputBorder(),
                            ),
                            onChanged: (value) {
                              if (value.length == 6) unawaited(_verifyCode());
                            },
                          ),
                          const SizedBox(height: 8),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton(
                              onPressed: _otp.text.length == 6 && !_busy
                                  ? _verifyCode
                                  : null,
                              child: Text(strings.get('verifyContinue')),
                            ),
                          ),
                          TextButton(
                            onPressed: _busy || _resendSeconds > 0
                                ? null
                                : _resendCode,
                            child: Text(
                              _resendSeconds == 0
                                  ? strings.get('resendCode')
                                  : '${strings.get('resendCodeIn')} $_resendSeconds',
                            ),
                          ),
                          TextButton(
                            onPressed: _busy ? null : _changeNumber,
                            child: Text(strings.get('changePhoneNumber')),
                          ),
                        ],
                        if (_error != null) ...[
                          const SizedBox(height: 8),
                          Semantics(
                            liveRegion: true,
                            child: Text(
                              _error!,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.error,
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 10),
                        TextButton.icon(
                          onPressed: _busy
                              ? null
                              : () => SupabaseRuntime.client?.auth.signOut(),
                          icon: const Icon(Icons.logout),
                          label: Text(strings.get('signOut')),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
