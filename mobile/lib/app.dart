import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/data/supabase_runtime.dart';
import 'core/localization/app_strings.dart';
import 'core/models/user_profile.dart';
import 'core/services/guest_data_migration_service.dart';
import 'core/services/local_app_state_store.dart';
import 'core/services/profile_repository.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/profile_setup_screen.dart';
import 'features/auth/sign_in_screen.dart';
import 'features/language_selection/language_selection_screen.dart';
import 'features/name_setup/name_setup_screen.dart';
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
  final _guestMigration = GuestDataMigrationService();
  StreamSubscription<AuthState>? _authSubscription;
  Locale _locale = const Locale('en');
  String _userName = '';
  PartialDateOfBirth? _dob;
  bool _phonePortrait = false;
  bool _splashDone = false;
  bool _bootReady = false;
  bool _guestMode = false;
  bool _showGuestSignIn = false;
  bool _nameEntered = false;
  bool _onboarded = false;
  bool _profileBusy = false;
  User? _user;
  UserProfile? _profile;
  String? _profileError;
  LocalAppState _localState = const LocalAppState();
  String? _activatingUserId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _phonePortrait = _currentViewIsPhonePortrait();
    unawaited(_bootstrap());
  }

  Future<void> _bootstrap() async {
    _localState = await _localStore.load();
    _guestMode = _localState.isGuest;
    _nameEntered = _localState.setupComplete;
    _onboarded = _localState.setupComplete;
    _userName = _localState.displayName;
    _locale = Locale(_localState.languageCode);
    if (mounted) setState(() {});
    final client = SupabaseRuntime.client;
    if (client != null) {
      _authSubscription = client.auth.onAuthStateChange.listen(
        (state) => unawaited(_handleAuthState(state)),
      );
      final user = client.auth.currentUser;
      if (user != null) await _activateUser(user, migrateGuest: _guestMode);
    }
    if (mounted) setState(() => _bootReady = true);
  }

  Future<void> _handleAuthState(AuthState state) async {
    final user = state.session?.user;
    if (user != null) {
      await _activateUser(user, migrateGuest: _guestMode);
      return;
    }
    if (state.event == AuthChangeEvent.signedOut) {
      _user = null;
      _profile = null;
      _guestMode = false;
      _nameEntered = false;
      _onboarded = false;
      _localState = const LocalAppState();
      await _localStore.save(_localState);
      if (mounted) setState(() {});
    }
  }

  Future<void> _activateUser(User user, {required bool migrateGuest}) async {
    if (_activatingUserId == user.id && _profile != null) return;
    _activatingUserId = user.id;
    if (mounted) {
      setState(() {
        _user = user;
        _profileBusy = true;
        _profileError = null;
      });
    }
    try {
      if (migrateGuest) await _guestMigration.migrateToCurrentAccount();
      final profile = await _profiles.loadOrCreate(user);
      if (!mounted) return;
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
      _guestMode = false;
      _nameEntered = profile.setupCompleted;
      _onboarded = profile.setupCompleted;
      _localState = LocalAppState(
        isGuest: false,
        setupComplete: profile.setupCompleted,
        displayName: profile.displayName,
        languageCode: profile.preferredLanguage,
        birthday: profile.birthday,
      );
      await _localStore.save(_localState);
    } catch (_) {
      if (mounted) {
        setState(() => _profileError =
            'Your sign-in worked, but Smriti could not load your profile. Check the connection or account database setup and try again.');
      }
    } finally {
      _activatingUserId = null;
      if (mounted) setState(() => _profileBusy = false);
    }
  }

  @override
  void didChangeMetrics() {
    final next = _currentViewIsPhonePortrait();
    if (next != _phonePortrait && mounted) {
      setState(() => _phonePortrait = next);
    }
  }

  bool _currentViewIsPhonePortrait() {
    final views = WidgetsBinding.instance.platformDispatcher.views;
    if (views.isEmpty) return false;
    final view = views.first;
    if (view.devicePixelRatio == 0) return false;
    final size = view.physicalSize / view.devicePixelRatio;
    return size.height > size.width && size.shortestSide < 600;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _authSubscription?.cancel();
    super.dispose();
  }

  void _setLocale(Locale locale) {
    setState(() => _locale = locale);
    if (_user != null && _profile != null) {
      unawaited(() async {
        try {
          _profile = await _profiles.updateBasics(
              current: _profile!, language: locale.languageCode);
        } catch (_) {}
      }());
    } else if (_guestMode) {
      _localState = LocalAppState(
        isGuest: true,
        setupComplete: _onboarded,
        displayName: _userName,
        languageCode: locale.languageCode,
        birthday: _localState.birthday,
      );
      unawaited(_localStore.save(_localState));
    }
  }

  void _setUserName(String name) {
    setState(() => _userName = name);
    if (_user != null && _profile != null) {
      unawaited(() async {
        try {
          _profile = await _profiles.updateBasics(
              current: _profile!, displayName: name);
        } catch (_) {}
      }());
    } else if (_guestMode) {
      _saveGuestState(setupComplete: _onboarded, displayName: name);
    }
  }

  void _setDob(PartialDateOfBirth? dob) {
    setState(() => _dob = dob);
    if (_user != null && _profile != null) {
      unawaited(() async {
        try {
          _profile = dob?.year == null
              ? await _profiles.updateBasics(
                  current: _profile!, clearBirthday: true)
              : await _profiles.updateBasics(
                  current: _profile!,
                  birthday: DateTime(dob!.year!, dob.month ?? 1, dob.day ?? 1),
                );
        } catch (_) {}
      }());
    } else if (_guestMode) {
      _saveGuestState(
        setupComplete: _onboarded,
        birthday: dob?.year == null
            ? null
            : DateTime(dob!.year!, dob.month ?? 1, dob.day ?? 1),
      );
    }
  }

  void _saveGuestState({
    required bool setupComplete,
    String? displayName,
    DateTime? birthday,
  }) {
    _localState = LocalAppState(
      isGuest: true,
      setupComplete: setupComplete,
      displayName: displayName ?? _userName,
      languageCode: _locale.languageCode,
      birthday: birthday ?? _localState.birthday,
    );
    unawaited(_localStore.save(_localState));
  }

  Future<void> _continueAsGuest() async {
    _showGuestSignIn = false;
    _guestMode = true;
    _localState = LocalAppState(
      isGuest: true,
      setupComplete: _localState.setupComplete,
      displayName: _localState.displayName,
      languageCode: _localState.languageCode,
      birthday: _localState.birthday,
    );
    await _localStore.save(_localState);
    if (mounted) {
      setState(() {
        _nameEntered = _localState.setupComplete;
        _onboarded = _localState.setupComplete;
        _userName = _localState.displayName;
        _locale = Locale(_localState.languageCode);
      });
    }
  }

  void _openGuestSignIn() => setState(() => _showGuestSignIn = true);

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
      _nameEntered = true;
      _onboarded = true;
    });
    _localState = LocalAppState(
      isGuest: false,
      setupComplete: true,
      displayName: profile.displayName,
      languageCode: profile.preferredLanguage,
      birthday: profile.birthday,
    );
    unawaited(_localStore.save(_localState));
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Smriti',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light.copyWith(
        visualDensity: _phonePortrait
            ? const VisualDensity(horizontal: -0.5, vertical: -0.5)
            : VisualDensity.standard,
      ),
      builder: (context, child) {
        final media = MediaQuery.of(context);
        return MediaQuery(
          data: media.copyWith(
            textScaler: _phonePortrait
                ? _PhonePortraitTextScaler(media.textScaler)
                : media.textScaler,
          ),
          child: child ?? const SizedBox.shrink(),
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
      if (_profileError != null) {
        return Scaffold(
          body: SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.cloud_off_outlined, size: 42),
                  const SizedBox(height: 12),
                  Text(_profileError!, textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: () => _activateUser(_user!, migrateGuest: false),
                    child: const Text('Try again'),
                  ),
                  TextButton(
                    onPressed: () => SupabaseRuntime.client?.auth.signOut(),
                    child: const Text('Sign out on this device'),
                  ),
                ]),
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
        onAccountSignIn: null,
      );
    }
    if (_guestMode && _showGuestSignIn) {
      return SignInScreen(onContinueAsGuest: _continueAsGuest);
    }
    if (!_guestMode) {
      return SignInScreen(onContinueAsGuest: _continueAsGuest);
    }
    if (!_nameEntered) {
      return NameSetupScreen(
        initialName: _userName,
        initialDob: _dob,
        onContinue: (name, dob) {
          setState(() {
            _userName = name;
            _dob = dob;
            _nameEntered = true;
          });
          _saveGuestState(
            setupComplete: false,
            displayName: name,
            birthday: dob?.year == null
                ? null
                : DateTime(dob!.year!, dob.month ?? 1, dob.day ?? 1),
          );
        },
      );
    }
    if (!_onboarded) {
      return LanguageSelectionScreen(
        locale: _locale,
        onLocaleChanged: _setLocale,
        onContinue: () {
          setState(() => _onboarded = true);
          _saveGuestState(setupComplete: true);
        },
        onBack: () => setState(() {
          _onboarded = false;
          _nameEntered = false;
        }),
      );
    }
    return AppShell(
      locale: _locale,
      onLocaleChanged: _setLocale,
      userName: _userName,
      onUserNameChanged: _setUserName,
      dob: _dob,
      onDobChanged: _setDob,
      onAccountSignIn: _openGuestSignIn,
    );
  }
}

class _PhonePortraitTextScaler extends TextScaler {
  const _PhonePortraitTextScaler(this.base);

  final TextScaler base;

  @override
  double scale(double fontSize) =>
      (base.scale(fontSize) - 2).clamp(0.0, double.infinity).toDouble();

  @override
  double get textScaleFactor => scale(14) / 14;

  @override
  bool operator ==(Object other) =>
      other is _PhonePortraitTextScaler && other.base == base;

  @override
  int get hashCode => Object.hash(_PhonePortraitTextScaler, base);
}
