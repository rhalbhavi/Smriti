import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/data/supabase_runtime.dart';
import 'core/localization/app_strings.dart';
import 'core/models/user_profile.dart';
import 'core/services/local_app_state_store.dart';
import 'core/services/guest_data_migration_service.dart';
import 'core/services/profile_repository.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/profile_setup_screen.dart';
import 'features/auth/sign_in_screen.dart';
import 'features/auth/account_choice_screen.dart';
import 'features/auth/phone_verification_screen.dart';
import 'features/language_selection/language_selection_screen.dart';
import 'features/splash/splash_screen.dart';
import 'shared/widgets/app_shell.dart';
import 'shared/widgets/partial_dob_picker.dart';

class SmritiApp extends StatefulWidget {
  const SmritiApp({super.key});

  @override
  State<SmritiApp> createState() => _SmritiAppState();
}

class _SmritiAppState extends State<SmritiApp> with WidgetsBindingObserver {
  final _localStore = LocalAppStateStore();
  final _profiles = ProfileRepository();
  StreamSubscription<AuthState>? _authSubscription;
  Locale _locale = const Locale('en');
  String _userName = '';
  PartialDateOfBirth? _dob;
  bool _compactLayout = false;
  double _accessibilityTextScale = 1;
  bool _splashDone = false;
  bool _bootReady = false;
  bool _languageSelected = false;
  bool? _createAccountChoice;
  bool _showGuestAccountChoices = false;
  bool _onboarded = false;
  bool _profileBusy = false;
  User? _user;
  UserProfile? _profile;
  String? _profileError;
  LocalAppState _localState = const LocalAppState();
  String? _activatingUserId;
  String? _signupError;
  bool _preserveSignupErrorOnSignOut = false;
  bool _rejectingExistingSignup = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _compactLayout = _currentViewIsCompact();
    unawaited(_bootstrap());
  }

  Future<void> _bootstrap() async {
    _localState = await _localStore.load();
    _languageSelected = _localState.languageSelected;
    _onboarded = _localState.setupComplete;
    _userName = _localState.displayName;
    _locale = Locale(_localState.languageCode);
    _accessibilityTextScale = _localState.textScale;
    _dob = _localState.birthday == null
        ? null
        : PartialDateOfBirth(
            year: _localState.birthday!.year,
            month: _localState.birthday!.month,
            day: _localState.birthday!.day,
          );
    if (mounted) setState(() {});
    final client = SupabaseRuntime.client;
    if (client != null) {
      _authSubscription = client.auth.onAuthStateChange.listen(
        (state) => unawaited(_handleAuthState(state)),
      );
      final user = client.auth.currentUser;
      if (user != null) {
        if (_isExistingAccountDuringSignup(user)) {
          await _rejectExistingAccount();
        } else if (user.phoneConfirmedAt != null) {
          await _activateUser(user);
        } else {
          _user = user;
        }
      }
    }
    if (mounted) setState(() => _bootReady = true);
  }

  Future<void> _handleAuthState(AuthState state) async {
    final user = state.session?.user;
    if (user != null) {
      if (_isExistingAccountDuringSignup(user)) {
        await _rejectExistingAccount();
        return;
      }
      if (user.phoneConfirmedAt == null) {
        _activatingUserId = null;
        _user = user;
        _profile = null;
        _profileError = null;
        _profileBusy = false;
        if (mounted) setState(() {});
        return;
      }
      await _activateUser(user);
      return;
    }
    if (state.event == AuthChangeEvent.signedOut) {
      if (_preserveSignupErrorOnSignOut) {
        _preserveSignupErrorOnSignOut = false;
        return;
      }
      if (_localState.isGuest) {
        _user = null;
        _profile = null;
        _profileError = null;
        _profileBusy = false;
        if (mounted) setState(() {});
        return;
      }
      _user = null;
      _profile = null;
      _onboarded = false;
      _localState = const LocalAppState();
      await _localStore.save(_localState);
      if (mounted) setState(() {});
    }
  }

  bool _isExistingAccountDuringSignup(User user) {
    if (_localState.pendingSignupMode == null) return false;
    final startedAt = _localState.pendingSignupStartedAt;
    final createdAt = DateTime.tryParse(user.createdAt)?.toUtc();
    if (startedAt == null || createdAt == null) return false;
    return createdAt.isBefore(
      startedAt.toUtc().subtract(const Duration(seconds: 2)),
    );
  }

  Future<void> _rejectExistingAccount() async {
    if (_rejectingExistingSignup) return;
    _rejectingExistingSignup = true;
    _signupError =
        'This email or phone number is already linked to an existing account. Please log in using this number/email or create a new account.';
    _createAccountChoice = true;
    _preserveSignupErrorOnSignOut = true;
    try {
      await SupabaseRuntime.client?.auth.signOut(scope: SignOutScope.local);
    } catch (_) {
      _preserveSignupErrorOnSignOut = false;
    }
    _user = null;
    _profile = null;
    _profileError = null;
    _profileBusy = false;
    _activatingUserId = null;
    _localState = LocalAppState(
      languageSelected: true,
      languageCode: _locale.languageCode,
      textScale: _accessibilityTextScale,
    );
    try {
      await _localStore.save(_localState);
    } catch (_) {}
    _rejectingExistingSignup = false;
    if (mounted) setState(() {});
  }

  Future<void> _activateUser(User user) async {
    if (_isExistingAccountDuringSignup(user)) {
      await _rejectExistingAccount();
      return;
    }
    if (user.phoneConfirmedAt == null) {
      _user = user;
      _profile = null;
      if (mounted) setState(() {});
      return;
    }
    if (_activatingUserId == user.id) return;
    _activatingUserId = user.id;
    if (mounted) {
      setState(() {
        _user = user;
        _profileBusy = true;
        _profileError = null;
      });
    }
    try {
      var profile = await _profiles.loadOrCreate(user);
      if (!mounted) return;
      final pendingSignupMode = _localState.pendingSignupMode;
      if (pendingSignupMode != null && !profile.setupCompleted) {
        profile = await _profiles.updateBasics(
          current: profile,
          accountMode: pendingSignupMode,
        );
      }
      if (!profile.setupCompleted && _languageSelected) {
        profile = await _profiles.updateBasics(
          current: profile,
          language: _localState.languageCode,
        );
      }
      if (_localState.isGuest) {
        await GuestDataMigrationService().migrateToCurrentAccount();
      }
      _profile = profile;
      _userName = profile.displayName;
      _locale = Locale(profile.preferredLanguage);
      _dob = profile.birthday == null
          ? null
          : PartialDateOfBirth(
              year: profile.birthday!.year,
              month: profile.birthday!.month,
              day: profile.birthday!.day,
            );
      _onboarded = profile.setupCompleted;
      _localState = LocalAppState(
        setupComplete: profile.setupCompleted,
        languageSelected: true,
        displayName: profile.displayName,
        languageCode: profile.preferredLanguage,
        birthday: profile.birthday,
        textScale: _accessibilityTextScale,
        locationEnabled: _localState.locationEnabled,
        isGuest: false,
        accountMode: profile.accountMode,
      );
      try {
        await _localStore.save(_localState);
      } catch (_) {}
    } catch (_) {
      if (mounted) {
        setState(
          () => _profileError =
              'Your sign-in worked, but Smara could not load your profile. Check the connection or account database setup and try again.',
        );
      }
    } finally {
      _activatingUserId = null;
      if (mounted) setState(() => _profileBusy = false);
    }
  }

  @override
  void didChangeMetrics() {
    final next = _currentViewIsCompact();
    if (next != _compactLayout && mounted) {
      setState(() => _compactLayout = next);
    }
  }

  bool _currentViewIsCompact() {
    final views = WidgetsBinding.instance.platformDispatcher.views;
    if (views.isEmpty) return false;
    final view = views.first;
    if (view.devicePixelRatio == 0) return false;
    final size = view.physicalSize / view.devicePixelRatio;
    return size.width < 680;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _authSubscription?.cancel();
    super.dispose();
  }

  void _setLocale(Locale locale) {
    setState(() => _locale = locale);
    _persistGuestSettings(languageCode: locale.languageCode);
    if (_user != null && _profile != null) {
      unawaited(() async {
        try {
          _profile = await _profiles.updateBasics(
            current: _profile!,
            language: locale.languageCode,
          );
        } catch (_) {}
      }());
    }
  }

  void _setUserName(String name) {
    setState(() => _userName = name);
    _persistGuestSettings(displayName: name);
    if (_user != null && _profile != null) {
      unawaited(() async {
        try {
          _profile = await _profiles.updateBasics(
            current: _profile!,
            displayName: name,
          );
        } catch (_) {}
      }());
    }
  }

  void _setDob(PartialDateOfBirth? dob) {
    setState(() => _dob = dob);
    _persistGuestSettings(
      birthday: dob?.year == null
          ? null
          : DateTime(dob!.year!, dob.month ?? 1, dob.day ?? 1),
      clearBirthday: dob?.year == null,
    );
    if (_user != null && _profile != null) {
      unawaited(() async {
        try {
          _profile = dob?.year == null
              ? await _profiles.updateBasics(
                  current: _profile!,
                  clearBirthday: true,
                )
              : await _profiles.updateBasics(
                  current: _profile!,
                  birthday: DateTime(dob!.year!, dob.month ?? 1, dob.day ?? 1),
                );
        } catch (_) {}
      }());
    }
  }

  void _setLocationEnabled(bool enabled) {
    _localState = LocalAppState(
      setupComplete: _onboarded,
      languageSelected: _languageSelected,
      displayName: _userName,
      languageCode: _locale.languageCode,
      birthday: _localState.birthday,
      textScale: _accessibilityTextScale,
      locationEnabled: enabled,
      isGuest: _localState.isGuest,
      accountMode: _localState.accountMode,
      pendingSignupMode: _localState.pendingSignupMode,
      pendingSignupStartedAt: _localState.pendingSignupStartedAt,
    );
    unawaited(_localStore.save(_localState));
  }

  void _persistGuestSettings({
    String? languageCode,
    String? displayName,
    DateTime? birthday,
    bool clearBirthday = false,
  }) {
    if (_user != null || !_localState.isGuest) return;
    _localState = LocalAppState(
      setupComplete: true,
      languageSelected: true,
      displayName: displayName ?? _localState.displayName,
      languageCode: languageCode ?? _locale.languageCode,
      birthday: clearBirthday ? null : birthday ?? _localState.birthday,
      textScale: _accessibilityTextScale,
      locationEnabled: _localState.locationEnabled,
      isGuest: true,
      accountMode: 'regular',
    );
    unawaited(_localStore.save(_localState));
  }

  void _completeProfileSetup(UserProfile profile) {
    setState(() {
      _profile = profile;
      _profileError = null;
      _userName = profile.displayName;
      _locale = Locale(profile.preferredLanguage);
      _dob = profile.birthday == null
          ? null
          : PartialDateOfBirth(
              year: profile.birthday!.year,
              month: profile.birthday!.month,
              day: profile.birthday!.day,
            );
      _onboarded = true;
    });
    _localState = LocalAppState(
      setupComplete: true,
      languageSelected: true,
      displayName: profile.displayName,
      languageCode: profile.preferredLanguage,
      birthday: profile.birthday,
      textScale: _accessibilityTextScale,
      locationEnabled: _localState.locationEnabled,
      isGuest: false,
      accountMode: profile.accountMode,
    );
    unawaited(_localStore.save(_localState));
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Smara',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light.copyWith(
        visualDensity: _compactLayout
            ? const VisualDensity(horizontal: -1.25, vertical: -1.25)
            : const VisualDensity(horizontal: -0.25, vertical: -0.25),
      ),
      builder: (context, child) {
        final media = MediaQuery.of(context);
        final baseTextScaler = _compactLayout
            ? _PhonePortraitTextScaler(media.textScaler)
            : media.textScaler;
        return MediaQuery(
          data: media.copyWith(
            textScaler: _AccessibilityTextScaler(
              baseTextScaler,
              _accessibilityTextScale,
            ),
          ),
          child: DefaultTextStyle.merge(
            style: const TextStyle(fontFamily: 'DMSans'),
            child: child ?? const SizedBox.shrink(),
          ),
        );
      },
      locale: _locale,
      supportedLocales: AppStrings.supportedLocales,
      localizationsDelegates: AppStrings.delegates,
      home: _home(),
    );
  }

  Widget _home() {
    if (!_splashDone || !_bootReady || _profileBusy) {
      return SplashScreen(onFinished: () => setState(() => _splashDone = true));
    }
    if (_user != null) {
      if (_user!.phoneConfirmedAt == null) {
        return PhoneVerificationScreen(
          user: _user!,
          onVerified: (user) {
            _user = user;
            unawaited(_activateUser(user));
          },
        );
      }
      if (_profileError != null) {
        return Scaffold(
          body: SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.cloud_off_outlined, size: 42),
                    const SizedBox(height: 12),
                    Text(_profileError!, textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: () => _activateUser(_user!),
                      child: const Text('Try again'),
                    ),
                    TextButton(
                      onPressed: () => SupabaseRuntime.client?.auth.signOut(),
                      child: const Text('Sign out on this device'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      }
      final profile = _profile;
      if (profile == null) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      if (!profile.setupCompleted) {
        return ProfileSetupScreen(
          profile: profile,
          initialLanguage: _locale.languageCode,
          onComplete: _completeProfileSetup,
        );
      }
      return AppShell(
        locale: _locale,
        onLocaleChanged: _setLocale,
        userName: _userName,
        onUserNameChanged: _setUserName,
        dob: _dob,
        onDobChanged: _setDob,
        accountMode: profile.accountMode,
        guestMode: false,
        locationEnabled: _localState.locationEnabled,
        onLocationEnabledChanged: _setLocationEnabled,
        onAccountSignIn: null,
        accessibilityTextScale: _accessibilityTextScale,
        onAccessibilityTextScaleChanged: _setAccessibilityTextScale,
      );
    }
    if (_showGuestAccountChoices) {
      return AccountChoiceScreen(
        onBack: () => setState(() => _showGuestAccountChoices = false),
        onSignUpRegular: () => unawaited(_beginSignUp('regular')),
        onSignUpCaregiver: () => unawaited(_beginSignUp('caregiver')),
        onSignIn: () => unawaited(_beginSignIn()),
        onGuest: () => setState(() => _showGuestAccountChoices = false),
      );
    }
    if (_createAccountChoice != null) {
      return SignInScreen(
        creatingAccount: _createAccountChoice!,
        accountMode: _localState.pendingSignupMode ?? _localState.accountMode,
        initialError: _signupError,
        onBack: () => setState(() {
          _createAccountChoice = null;
          _signupError = null;
        }),
      );
    }
    if (_localState.isGuest && !_onboarded) {
      return ProfileSetupScreen(
        profile: UserProfile(
          id: 'guest',
          displayName: _userName,
          birthday: _localState.birthday,
          preferredLanguage: _locale.languageCode,
          setupCompleted: false,
          accountMode: 'regular',
        ),
        initialLanguage: _locale.languageCode,
        saveLocallyOnly: true,
        onComplete: _completeGuestProfileSetup,
      );
    }
    if (_onboarded) {
      return AppShell(
        locale: _locale,
        onLocaleChanged: _setLocale,
        userName: _userName,
        onUserNameChanged: _setUserName,
        dob: _dob,
        onDobChanged: _setDob,
        accountMode: _localState.accountMode,
        guestMode: _localState.isGuest,
        locationEnabled: _localState.locationEnabled,
        onLocationEnabledChanged: _setLocationEnabled,
        onCreateAccount: _openGuestAccountChoices,
        onAccountSignIn: null,
        accessibilityTextScale: _accessibilityTextScale,
        onAccessibilityTextScaleChanged: _setAccessibilityTextScale,
      );
    }
    if (!_languageSelected) {
      return LanguageSelectionScreen(
        locale: _locale,
        onLocaleChanged: _setLocale,
        onContinue: () {
          _languageSelected = true;
          _localState = LocalAppState(
            setupComplete: _localState.setupComplete,
            languageSelected: true,
            displayName: _localState.displayName,
            languageCode: _locale.languageCode,
            birthday: _localState.birthday,
            textScale: _accessibilityTextScale,
            locationEnabled: _localState.locationEnabled,
            isGuest: _localState.isGuest,
            accountMode: _localState.accountMode,
            pendingSignupMode: _localState.pendingSignupMode,
          );
          unawaited(_localStore.save(_localState));
          setState(() {});
        },
      );
    }
    if (_createAccountChoice == null) {
      return AccountChoiceScreen(
        onBack: () {
          setState(() {
            _languageSelected = false;
            _createAccountChoice = null;
            _localState = LocalAppState(
              setupComplete: _localState.setupComplete,
              languageSelected: false,
              displayName: _localState.displayName,
              languageCode: _locale.languageCode,
              birthday: _localState.birthday,
              textScale: _accessibilityTextScale,
              locationEnabled: _localState.locationEnabled,
              isGuest: _localState.isGuest,
              accountMode: _localState.accountMode,
              pendingSignupMode: null,
            );
          });
          unawaited(_localStore.save(_localState));
        },
        onSignUpRegular: () => unawaited(_beginSignUp('regular')),
        onSignUpCaregiver: () => unawaited(_beginSignUp('caregiver')),
        onSignIn: () => unawaited(_beginSignIn()),
        onGuest: () => unawaited(_beginGuest()),
      );
    }
    return const SizedBox.shrink();
  }

  void _setAccessibilityTextScale(double value) {
    final next = value.clamp(0.8, 1.5).toDouble();
    setState(() => _accessibilityTextScale = next);
    _localState = LocalAppState(
      setupComplete: _onboarded,
      languageSelected: _languageSelected,
      displayName: _userName,
      languageCode: _locale.languageCode,
      birthday: _localState.birthday,
      textScale: next,
      locationEnabled: _localState.locationEnabled,
      isGuest: _localState.isGuest,
      accountMode: _localState.accountMode,
      pendingSignupMode: _localState.pendingSignupMode,
    );
    unawaited(_localStore.save(_localState));
  }

  void _openGuestAccountChoices() {
    setState(() {
      _showGuestAccountChoices = true;
      _createAccountChoice = null;
      _signupError = null;
    });
  }

  void _completeGuestProfileSetup(UserProfile profile) {
    final birthday = profile.birthday;
    final next = LocalAppState(
      setupComplete: true,
      languageSelected: true,
      displayName: profile.displayName,
      languageCode: profile.preferredLanguage,
      birthday: birthday,
      textScale: _accessibilityTextScale,
      locationEnabled: _localState.locationEnabled,
      isGuest: true,
      accountMode: 'regular',
    );
    setState(() {
      _localState = next;
      _onboarded = true;
      _languageSelected = true;
      _userName = profile.displayName;
      _locale = Locale(profile.preferredLanguage);
      _dob = birthday == null
          ? null
          : PartialDateOfBirth(
              year: birthday.year,
              month: birthday.month,
              day: birthday.day,
            );
    });
    unawaited(_localStore.save(next));
  }

  Future<void> _beginSignUp(String mode) async {
    final next = LocalAppState(
      setupComplete: _localState.setupComplete,
      languageSelected: _localState.languageSelected,
      displayName: _localState.displayName,
      languageCode: _localState.languageCode,
      birthday: _localState.birthday,
      textScale: _localState.textScale,
      locationEnabled: _localState.locationEnabled,
      isGuest: _localState.isGuest,
      accountMode: mode,
      pendingSignupMode: mode,
      pendingSignupStartedAt: DateTime.now().toUtc(),
    );
    await _localStore.save(next);
    if (!mounted) return;
    setState(() {
      _signupError = null;
      _localState = next;
      _createAccountChoice = true;
      _showGuestAccountChoices = false;
    });
  }

  Future<void> _beginSignIn() async {
    final next = LocalAppState(
      setupComplete: _localState.setupComplete,
      languageSelected: _localState.languageSelected,
      displayName: _localState.displayName,
      languageCode: _localState.languageCode,
      birthday: _localState.birthday,
      textScale: _localState.textScale,
      locationEnabled: _localState.locationEnabled,
      isGuest: _localState.isGuest,
      accountMode: _localState.accountMode,
      pendingSignupMode: null,
    );
    await _localStore.save(next);
    if (!mounted) return;
    setState(() {
      _signupError = null;
      _localState = next;
      _createAccountChoice = false;
      _showGuestAccountChoices = false;
    });
  }

  Future<void> _beginGuest() async {
    final next = LocalAppState(
      setupComplete: false,
      languageSelected: true,
      displayName: _localState.displayName,
      languageCode: _locale.languageCode,
      birthday: _localState.birthday,
      textScale: _accessibilityTextScale,
      locationEnabled: _localState.locationEnabled,
      accountMode: 'regular',
      isGuest: true,
    );
    await _localStore.save(next);
    if (!mounted) return;
    setState(() {
      _localState = next;
      _languageSelected = true;
      _onboarded = false;
      _userName = next.displayName;
      _signupError = null;
      _createAccountChoice = null;
    });
  }
}

class _AccessibilityTextScaler extends TextScaler {
  const _AccessibilityTextScaler(this.base, this.factor);

  final TextScaler base;
  final double factor;

  @override
  double scale(double fontSize) =>
      (base.scale(fontSize) - 1).clamp(0.0, double.infinity).toDouble() *
      factor;

  @override
  double get textScaleFactor => scale(14) / 14;

  @override
  bool operator ==(Object other) =>
      other is _AccessibilityTextScaler &&
      other.base == base &&
      other.factor == factor;

  @override
  int get hashCode => Object.hash(_AccessibilityTextScaler, base, factor);
}

class _PhonePortraitTextScaler extends TextScaler {
  const _PhonePortraitTextScaler(this.base);

  final TextScaler base;

  @override
  double scale(double fontSize) =>
      (base.scale(fontSize) - 3).clamp(0.0, double.infinity).toDouble();

  @override
  double get textScaleFactor => scale(14) / 14;

  @override
  bool operator ==(Object other) =>
      other is _PhonePortraitTextScaler && other.base == base;

  @override
  int get hashCode => Object.hash(_PhonePortraitTextScaler, base);
}
