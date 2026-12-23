import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/data/supabase_runtime.dart';
import '../../core/services/auth_service.dart';

class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key, required this.onContinueAsGuest});

  final VoidCallback onContinueAsGuest;

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  static const _countries = <({String id, String label, String code})>[
    (id: 'IN', label: 'India', code: '+91'),
    (id: 'US', label: 'United States', code: '+1'),
    (id: 'GB', label: 'United Kingdom', code: '+44'),
    (id: 'CA', label: 'Canada', code: '+1'),
    (id: 'AU', label: 'Australia', code: '+61'),
    (id: 'NZ', label: 'New Zealand', code: '+64'),
    (id: 'SG', label: 'Singapore', code: '+65'),
  ];

  final _phone = TextEditingController();
  final _otpControllers = List.generate(6, (_) => TextEditingController());
  final _otpFocusNodes = List.generate(6, (_) => FocusNode());
  final _auth = AuthService();
  String _countryId = 'IN';
  String get _countryCode =>
      _countries.firstWhere((item) => item.id == _countryId).code;
  String? _normalizedPhone;
  bool _codeSent = false;
  bool _busy = false;
  int _resendSeconds = 0;
  Timer? _resendTimer;
  String? _error;

  @override
  void dispose() {
    _resendTimer?.cancel();
    _phone.dispose();
    for (final controller in _otpControllers) {
      controller.dispose();
    }
    for (final focus in _otpFocusNodes) {
      focus.dispose();
    }
    super.dispose();
  }

  String get _otp => _otpControllers.map((item) => item.text).join();

  Future<void> _sendCode() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final number = AuthService.normalizePhone(_countryCode, _phone.text);
      await _auth.sendPhoneOtp(number);
      if (!mounted) return;
      setState(() {
        _normalizedPhone = number;
        _codeSent = true;
      });
      _startResendTimer();
      _otpFocusNodes.first.requestFocus();
    } on FormatException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on AuthException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error =
            'Could not send a code. Check your connection and try again.');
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
    final number = _normalizedPhone;
    if (number == null || _resendSeconds > 0 || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _auth.resendPhoneOtp(number);
      _startResendTimer();
    } on AuthException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not resend the code. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verifyCode() async {
    final number = _normalizedPhone;
    if (number == null || _otp.length != 6 || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final response = await _auth.verifyPhoneOtp(number, _otp);
      if (response.session == null) {
        throw const AuthException(
            'The code was not accepted. Please try again.');
      }
      // The app-level auth state listener routes to Home only after Supabase
      // creates a real verified session.
    } on AuthException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not verify the code. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _onOtpChanged(int index, String value) {
    final digits = value.replaceAll(RegExp(r'\D'), '');
    if (digits.length > 1) {
      final code = digits.substring(0, 6);
      for (var i = 0; i < 6; i++) {
        _otpControllers[i].text = i < code.length ? code[i] : '';
      }
      _otpFocusNodes[(code.length - 1).clamp(0, 5)].requestFocus();
    } else {
      _otpControllers[index].text = digits;
      if (digits.isNotEmpty && index < 5) {
        _otpFocusNodes[index + 1].requestFocus();
      } else if (digits.isEmpty && index > 0) {
        _otpFocusNodes[index - 1].requestFocus();
      }
    }
    setState(() {});
    if (_otp.length == 6) unawaited(_verifyCode());
  }

  Future<void> _oauth(OAuthProvider provider) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _auth.signInWithProvider(provider);
    } on AuthException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not open sign-in. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final configured = SupabaseRuntime.client != null;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: ListView(
              padding: const EdgeInsets.all(24),
              shrinkWrap: true,
              children: [
                const Icon(Icons.favorite_outline, size: 52),
                const SizedBox(height: 12),
                Text('Welcome to Smriti',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineMedium),
                const SizedBox(height: 8),
                const Text(
                  'Sign in with your phone to keep your account and information in sync across your devices.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                if (!_codeSent) ...[
                  Text('Phone number',
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 8),
                  Row(children: [
                    SizedBox(
                      width: 164,
                      child: DropdownButtonFormField<String>(
                        initialValue: _countryId,
                        isExpanded: true,
                        decoration: const InputDecoration(
                            labelText: 'Country', border: OutlineInputBorder()),
                        items: [
                          for (final country in _countries)
                            DropdownMenuItem(
                              value: country.id,
                              child: Text('${country.code} · ${country.label}',
                                  maxLines: 1, overflow: TextOverflow.ellipsis),
                            ),
                        ],
                        onChanged: _busy
                            ? null
                            : (value) =>
                                setState(() => _countryId = value ?? 'IN'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _phone,
                        enabled: !_busy && configured,
                        keyboardType: TextInputType.phone,
                        autofillHints: const [AutofillHints.telephoneNumber],
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(
                              RegExp(r'[0-9 +()-]'))
                        ],
                        decoration: const InputDecoration(
                            labelText: 'Mobile number',
                            border: OutlineInputBorder()),
                      ),
                    ),
                  ]),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: configured && !_busy ? _sendCode : null,
                    icon: _busy
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.sms_outlined),
                    label: const Text('Send one-time code'),
                  ),
                  if (!configured)
                    const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: Text(
                          'Phone sign-in is unavailable until this build is configured with Supabase.'),
                    ),
                ] else ...[
                  Text('Enter the 6-digit code sent to $_normalizedPhone',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      for (var i = 0; i < 6; i++)
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 3),
                            child: TextField(
                              controller: _otpControllers[i],
                              focusNode: _otpFocusNodes[i],
                              enabled: !_busy,
                              textAlign: TextAlign.center,
                              keyboardType: TextInputType.number,
                              autofillHints: i == 0
                                  ? const [AutofillHints.oneTimeCode]
                                  : null,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                                LengthLimitingTextInputFormatter(6)
                              ],
                              decoration: const InputDecoration(
                                counterText: '',
                                border: OutlineInputBorder(),
                              ),
                              onChanged: (value) => _onOtpChanged(i, value),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed:
                        _resendSeconds == 0 && !_busy ? _resendCode : null,
                    child: Text(_resendSeconds == 0
                        ? 'Resend code'
                        : 'Resend code in $_resendSeconds seconds'),
                  ),
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => setState(() {
                              _codeSent = false;
                              _normalizedPhone = null;
                              for (final controller in _otpControllers) {
                                controller.clear();
                              }
                            }),
                    child: const Text('Change phone number'),
                  ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 10),
                  Semantics(
                    liveRegion: true,
                    child: Text(_error!,
                        style: TextStyle(
                            color: Theme.of(context).colorScheme.error)),
                  ),
                ],
                const SizedBox(height: 16),
                const Row(children: [
                  Expanded(child: Divider()),
                  Padding(
                      padding: EdgeInsets.symmetric(horizontal: 12),
                      child: Text('or')),
                  Expanded(child: Divider())
                ]),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: configured && !_busy
                      ? () => _oauth(OAuthProvider.google)
                      : null,
                  icon: const Icon(Icons.account_circle_outlined),
                  label: const Text('Continue with Google'),
                ),
                OutlinedButton.icon(
                  onPressed: configured && !_busy
                      ? () => _oauth(OAuthProvider.apple)
                      : null,
                  icon: const Icon(Icons.apple),
                  label: const Text('Continue with Apple'),
                ),
                const SizedBox(height: 12),
                TextButton.icon(
                  onPressed: widget.onContinueAsGuest,
                  icon: const Icon(Icons.phone_android_outlined),
                  label: const Text('Continue as Guest'),
                ),
                const Text(
                  'Guest information stays on this device and does not sync. You can create an account later and bring your supported local data with you.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
