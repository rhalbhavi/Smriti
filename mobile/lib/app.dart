import 'package:flutter/material.dart';

import 'core/localization/app_strings.dart';
import 'core/theme/app_theme.dart';
import 'features/language_selection/language_selection_screen.dart';
import 'features/name_setup/name_setup_screen.dart';
import 'features/splash/splash_screen.dart';
import 'shared/widgets/app_shell.dart';

class SmritiApp extends StatefulWidget {
  const SmritiApp({super.key});

  @override
  State<SmritiApp> createState() => _SmritiAppState();
}

class _SmritiAppState extends State<SmritiApp> {
  Locale _locale = const Locale('en');
  String _userName = '';
  bool _splashDone = false;
  bool _nameEntered = false;
  bool _onboarded = false;

  void _setLocale(Locale locale) => setState(() => _locale = locale);
  void _setUserName(String name) => setState(() => _userName = name);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Smriti',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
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
                  onContinue: (name) => setState(() {
                    _userName = name;
                    _nameEntered = true;
                  }),
                )
              : !_onboarded
                  ? LanguageSelectionScreen(
                      locale: _locale,
                      onLocaleChanged: _setLocale,
                      onContinue: () => setState(() => _onboarded = true),
                    )
                  : AppShell(
                      locale: _locale,
                      onLocaleChanged: _setLocale,
                      userName: _userName,
                      onUserNameChanged: _setUserName,
                    ),
    );
  }
}
