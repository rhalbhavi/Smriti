import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/data/supabase_runtime.dart';
import '../../core/services/auth_service.dart';
import '../../core/theme/app_theme.dart';

class SignInScreen extends StatefulWidget {
  const SignInScreen({
    super.key,
    this.creatingAccount = false,
    this.accountMode = 'regular',
    this.initialError,
    this.onBack = _noop,
  });

  final bool creatingAccount;
  final String accountMode;
  final String? initialError;
  final VoidCallback onBack;

  static void _noop() {}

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
  final _otpController = TextEditingController();
  final _otpFocusNode = FocusNode();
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
  String? _debugAuthError;

  @override
  void initState() {
    super.initState();
    _error = widget.initialError;
  }

  @override
  void didUpdateWidget(covariant SignInScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialError != widget.initialError &&
        widget.initialError != null) {
      _error = widget.initialError;
      _codeSent = false;
      _normalizedPhone = null;
      _otpController.clear();
      _resendTimer?.cancel();
      _resendSeconds = 0;
    }
  }

  @override
  void dispose() {
    _resendTimer?.cancel();
    _phone.dispose();
    _otpController.dispose();
    _otpFocusNode.dispose();
    super.dispose();
  }

  String get _otp => _otpController.text;

  Future<void> _sendCode() async {
    setState(() {
      _busy = true;
      _error = null;
      _debugAuthError = null;
    });
    try {
      final number = AuthService.normalizePhone(_countryCode, _phone.text);
      await _auth.sendPhoneOtp(number, channel: OtpChannel.sms);
      if (!mounted) return;
      setState(() {
        _normalizedPhone = number;
        _codeSent = true;
      });
      _startResendTimer();
      _otpFocusNode.requestFocus();
    } on FormatException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on AuthException catch (error) {
      debugPrint(
        'Phone OTP request failed: type=${error.runtimeType}, '
        'status=${error.statusCode}, code=${error.code}',
      );
      if (mounted) {
        setState(() {
          _error = AuthService.phoneSendError(
            error.message,
            errorType: error.runtimeType.toString(),
            statusCode: error.statusCode,
          );
          _debugAuthError =
              '${error.runtimeType} · HTTP ${error.statusCode ?? 'none'} '
              '· code ${error.code ?? 'none'}';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'Could not send a code. Check your connection and try again.',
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
    final number = _normalizedPhone;
    if (number == null || _resendSeconds > 0 || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _debugAuthError = null;
    });
    try {
      await _auth.resendPhoneOtp(number, channel: OtpChannel.sms);
      _startResendTimer();
    } on AuthException catch (error) {
      debugPrint(
        'Phone OTP resend failed: type=${error.runtimeType}, '
        'status=${error.statusCode}, code=${error.code}',
      );
      if (mounted) {
        setState(() {
          _error = AuthService.phoneSendError(
            error.message,
            errorType: error.runtimeType.toString(),
            statusCode: error.statusCode,
          );
          _debugAuthError =
              '${error.runtimeType} · HTTP ${error.statusCode ?? 'none'} '
              '· code ${error.code ?? 'none'}';
        });
      }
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
          'The code was not accepted. Please try again.',
        );
      }
      // The app-level auth state listener routes to Home only after Supabase
      // creates a real verified session.
    } on AuthException catch (error) {
      if (mounted) {
        setState(() => _error = AuthService.friendlyError(error.message));
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not verify the code. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _onOtpChanged(String value) {
    final digits = value.replaceAll(RegExp(r'\D'), '');
    if (digits != value) {
      final code = digits.length > 6 ? digits.substring(0, 6) : digits;
      _otpController.value = TextEditingValue(
        text: code,
        selection: TextSelection.collapsed(offset: code.length),
      );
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
      if (mounted) {
        setState(() => _error = AuthService.friendlyError(error.message));
      }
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
        child: Stack(
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: ListView(
                  padding: const EdgeInsets.all(24),
                  shrinkWrap: true,
                  children: [
                    const Icon(Icons.favorite_outline, size: 52),
                    const SizedBox(height: 12),
                    Text(
                      widget.creatingAccount
                          ? 'Create your Smriti account'
                          : 'Welcome back to Smriti',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                    if (widget.creatingAccount) ...[
                      const SizedBox(height: 6),
                      Text(
                        widget.accountMode == 'caregiver'
                            ? 'Signing up as a caregiver'
                            : 'Signing up as a regular user',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ],
                    const SizedBox(height: 8),
                    const Text(
                      'Sign in with your phone to keep your account and information in sync across your devices.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 24),
                    if (!_codeSent) ...[
                      Text(
                        'Phone number',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          SizedBox(
                            width: 164,
                            child: DropdownButtonFormField<String>(
                              initialValue: _countryId,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'Country',
                                border: OutlineInputBorder(),
                              ),
                              items: [
                                for (final country in _countries)
                                  DropdownMenuItem(
                                    value: country.id,
                                    child: Text(
                                      '${country.code} · ${country.label}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                              ],
                              onChanged: _busy
                                  ? null
                                  : (value) => setState(
                                      () => _countryId = value ?? 'IN',
                                    ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              controller: _phone,
                              enabled: !_busy && configured,
                              keyboardType: TextInputType.phone,
                              autofillHints: const [
                                AutofillHints.telephoneNumber,
                              ],
                              inputFormatters: [
                                FilteringTextInputFormatter.allow(
                                  RegExp(r'[0-9 +()-]'),
                                ),
                              ],
                              decoration: const InputDecoration(
                                labelText: 'Mobile number',
                                border: OutlineInputBorder(),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: configured && !_busy ? _sendCode : null,
                        icon: _busy
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.sms_outlined),
                        label: const Text('Send SMS code'),
                      ),
                      if (!configured)
                        const Padding(
                          padding: EdgeInsets.only(top: 8),
                          child: Text(
                            'Phone sign-in is unavailable until this build is configured with Supabase.',
                          ),
                        ),
                    ] else ...[
                      Column(
                        children: [
                          const Icon(
                            Icons.sms_outlined,
                            size: 36,
                            semanticLabel: 'SMS',
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Enter verification code',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'We’ll send a verification code by SMS to this phone number.',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '${_countries.firstWhere((item) => item.id == _countryId).label} ($_countryCode)\n$_normalizedPhone',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodyLarge,
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      TextField(
                        controller: _otpController,
                        focusNode: _otpFocusNode,
                        enabled: !_busy,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.headlineMedium
                            ?.copyWith(
                              letterSpacing: 12,
                              fontWeight: FontWeight.w600,
                            ),
                        keyboardType: TextInputType.number,
                        autofillHints: const [AutofillHints.oneTimeCode],
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(6),
                        ],
                        decoration: const InputDecoration(
                          labelText: '6-digit verification code',
                          hintText: '••••••',
                          border: OutlineInputBorder(),
                          contentPadding: EdgeInsets.symmetric(vertical: 18),
                        ),
                        onChanged: _onOtpChanged,
                      ),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: _resendSeconds == 0 && !_busy
                            ? _resendCode
                            : null,
                        child: Text(
                          _resendSeconds == 0
                              ? 'Resend code'
                              : 'Resend code in $_resendSeconds seconds',
                        ),
                      ),
                      TextButton(
                        onPressed: _busy
                            ? null
                            : () => setState(() {
                                _codeSent = false;
                                _normalizedPhone = null;
                                _otpController.clear();
                              }),
                        child: const Text('Change phone number'),
                      ),
                    ],
                    if (_error != null) ...[
                      const SizedBox(height: 10),
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          _error!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ),
                      if (kDebugMode && _debugAuthError != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: SelectableText(
                            _debugAuthError!,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                    ],
                    const SizedBox(height: 16),
                    const Row(
                      children: [
                        Expanded(child: Divider()),
                        Padding(
                          padding: EdgeInsets.symmetric(horizontal: 12),
                          child: Text('or'),
                        ),
                        Expanded(child: Divider()),
                      ],
                    ),
                    const SizedBox(height: 13),
                    OutlinedButton.icon(
                      onPressed: configured && !_busy
                          ? () => _oauth(OAuthProvider.google)
                          : null,
                      style: OutlinedButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: AppTheme.ink,
                      ),
                      icon: const _GoogleGIcon(size: 22),
                      label: const Text('Continue with Google'),
                    ),
                    const SizedBox(height: 4),
                    OutlinedButton.icon(
                      onPressed: configured && !_busy
                          ? () => _oauth(OAuthProvider.apple)
                          : null,
                      style: OutlinedButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: AppTheme.ink,
                      ),
                      icon: const Icon(Icons.apple),
                      label: const Text('Continue with Apple'),
                    ),
                  ],
                ),
              ),
            ),
            Positioned(
              top: 20,
              left: 16,
              child: FilledButton(
                onPressed: _busy ? null : widget.onBack,
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.bottomBarGold,
                  foregroundColor: AppTheme.ink,
                  minimumSize: const Size(56, 56),
                ),
                child: const Icon(Icons.arrow_back, semanticLabel: 'Back'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GoogleGIcon extends StatelessWidget {
  const _GoogleGIcon({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size,
    child: CustomPaint(painter: _GoogleGPainter()),
  );
}

class _GoogleGPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final stroke = size.width * 0.19;
    final rect = Rect.fromCircle(
      center: center,
      radius: (size.width - stroke) / 2,
    );

    Paint arcPaint(Color color) => Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.butt;

    const deg = 3.141592653589793 / 180;
    // Blue right/bottom-right arc + crossbar
    canvas.drawArc(
      rect,
      -8 * deg,
      55 * deg,
      false,
      arcPaint(const Color(0xFF4285F4)),
    );
    // Green bottom arc
    canvas.drawArc(
      rect,
      45 * deg,
      102 * deg,
      false,
      arcPaint(const Color(0xFF34A853)),
    );
    // Yellow left arc
    canvas.drawArc(
      rect,
      145 * deg,
      70 * deg,
      false,
      arcPaint(const Color(0xFFFBBC05)),
    );
    // Red top arc
    canvas.drawArc(
      rect,
      213 * deg,
      105 * deg,
      false,
      arcPaint(const Color(0xFFEA4335)),
    );

    // Horizontal blue bar
    final barPaint = Paint()
      ..color = const Color(0xFF4285F4)
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.butt;
    canvas.drawLine(
      Offset(center.dx, center.dy),
      Offset(size.width - stroke * 0.1, center.dy),
      barPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
