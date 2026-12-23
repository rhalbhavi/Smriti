import 'package:flutter/material.dart';

import 'core/localization/app_strings.dart';
import 'core/theme/app_theme.dart';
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
  Locale _locale = const Locale('en');
  String _userName = '';
  PartialDateOfBirth? _dob;
  bool _phonePortrait = false;
  bool _splashDone = false;
  bool _nameEntered = false;
  bool _onboarded = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _phonePortrait = _currentViewIsPhonePortrait();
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
    super.dispose();
  }

  void _setLocale(Locale locale) => setState(() => _locale = locale);
  void _setUserName(String name) => setState(() => _userName = name);
  void _setDob(PartialDateOfBirth? dob) => setState(() => _dob = dob);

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
      home: !_splashDone
          ? SplashScreen(
              onFinished: () => setState(() => _splashDone = true),
            )
          : !_nameEntered
              ? NameSetupScreen(
                  initialName: _userName,
                  initialDob: _dob,
                  onContinue: (name, dob) => setState(() {
                    _userName = name;
                    _dob = dob;
                    _nameEntered = true;
                  }),
                )
              : !_onboarded
                  ? LanguageSelectionScreen(
                      locale: _locale,
                      onLocaleChanged: _setLocale,
                      onContinue: () => setState(() => _onboarded = true),
                      onBack: () => setState(() {
                        _onboarded = false;
                        _nameEntered = false;
                      }),
                    )
                  : AppShell(
                      locale: _locale,
                      onLocaleChanged: _setLocale,
                      userName: _userName,
                      onUserNameChanged: _setUserName,
                      dob: _dob,
                      onDobChanged: _setDob,
                    ),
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
