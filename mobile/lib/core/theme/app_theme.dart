import 'package:flutter/material.dart';

abstract final class AppTheme {
  static const ink = Color(0xFF2B2623);
  static const onboardingBlue = Color(0xFFD1E2FF);
  static const bottomBarGold = Color(0xFFFFDC78);
  static const goldHover = Color(0xFFF3C84B);
  static const goldSoft = Color(0xFFFFF4D2);
  static const cardBorder = Color(0xFFE6E2D8);
  static const lavender = Color(0xFFE9E3F8);
  static const peach = Color(0xFFFFE7D9);
  static const green = Color(0xFFE2F0E7);
  static const canvas = Colors.white;
  static const double standardIconSize = 26;
  static const double navBarFontSize = 14;
  static const double buttonFontSize = 18;

  static const _buttonTextStyle = TextStyle(
    fontSize: buttonFontSize,
    fontWeight: FontWeight.w600,
  );

  static ThemeData get light => ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: canvas,
        hoverColor: bottomBarGold.withValues(alpha: 0.25),
        highlightColor: bottomBarGold.withValues(alpha: 0.35),
        splashColor: bottomBarGold.withValues(alpha: 0.30),
        colorScheme: ColorScheme.fromSeed(
          seedColor: bottomBarGold,
          brightness: Brightness.light,
          surface: canvas,
          onSurface: ink,
          primary: bottomBarGold,
          onPrimary: ink,
          secondaryContainer: goldSoft,
          onSecondaryContainer: ink,
          outline: cardBorder,
        ),
        iconTheme: const IconThemeData(color: ink, size: standardIconSize),
        appBarTheme: const AppBarTheme(
          backgroundColor: canvas,
          foregroundColor: ink,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          iconTheme: IconThemeData(color: ink, size: standardIconSize),
        ),
        textTheme: const TextTheme(
          headlineMedium: TextStyle(
            fontSize: 30,
            height: 1.2,
            fontWeight: FontWeight.w700,
            color: ink,
          ),
          titleLarge: TextStyle(
            fontSize: 22,
            height: 1.25,
            fontWeight: FontWeight.w700,
            color: ink,
          ),
          bodyLarge: TextStyle(fontSize: 18, height: 1.45, color: ink),
          bodyMedium: TextStyle(fontSize: 16, height: 1.45, color: ink),
        ),
        cardTheme: CardThemeData(
          elevation: 0,
          color: Colors.white,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
            side: const BorderSide(color: cardBorder),
          ),
        ),
        listTileTheme: const ListTileThemeData(
          iconColor: ink,
          textColor: ink,
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          prefixIconColor: ink,
          suffixIconColor: ink,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: cardBorder),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: cardBorder),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: goldHover, width: 2),
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: ButtonStyle(
            backgroundColor: WidgetStateProperty.resolveWith((states) {
              if (states.contains(WidgetState.disabled)) {
                return bottomBarGold.withValues(alpha: 0.45);
              }
              if (states.contains(WidgetState.hovered) ||
                  states.contains(WidgetState.pressed)) {
                return goldHover;
              }
              return bottomBarGold;
            }),
            foregroundColor: WidgetStateProperty.resolveWith((states) {
              if (states.contains(WidgetState.disabled)) {
                return ink.withValues(alpha: 0.45);
              }
              return ink;
            }),
            iconColor: const WidgetStatePropertyAll(ink),
            iconSize: const WidgetStatePropertyAll(standardIconSize),
            textStyle: const WidgetStatePropertyAll(_buttonTextStyle),
            overlayColor: WidgetStatePropertyAll(ink.withValues(alpha: 0.08)),
            minimumSize: const WidgetStatePropertyAll(Size(56, 56)),
            shape: const WidgetStatePropertyAll(StadiumBorder()),
          ),
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: bottomBarGold,
            foregroundColor: ink,
            iconColor: ink,
            iconSize: standardIconSize,
            textStyle: _buttonTextStyle,
            elevation: 0,
            minimumSize: const Size(56, 56),
            shape: const StadiumBorder(),
          ).copyWith(
            overlayColor: const WidgetStatePropertyAll(goldHover),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            foregroundColor: ink,
            iconColor: ink,
            iconSize: standardIconSize,
            textStyle: _buttonTextStyle,
            side: const BorderSide(color: cardBorder, width: 1.5),
            minimumSize: const Size(56, 52),
            shape: const StadiumBorder(),
          ).copyWith(
            overlayColor:
                WidgetStatePropertyAll(bottomBarGold.withValues(alpha: 0.30)),
          ),
        ),
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(
            foregroundColor: ink,
            iconColor: ink,
            iconSize: standardIconSize,
            textStyle: _buttonTextStyle,
          ).copyWith(
            overlayColor:
                WidgetStatePropertyAll(bottomBarGold.withValues(alpha: 0.30)),
          ),
        ),
        iconButtonTheme: IconButtonThemeData(
          style: IconButton.styleFrom(
            foregroundColor: ink,
            iconSize: standardIconSize,
            hoverColor: bottomBarGold.withValues(alpha: 0.30),
            highlightColor: bottomBarGold.withValues(alpha: 0.45),
          ),
        ),
        tabBarTheme: TabBarThemeData(
          labelColor: ink,
          unselectedLabelColor: ink.withValues(alpha: 0.65),
          indicatorColor: goldHover,
          overlayColor:
              WidgetStatePropertyAll(bottomBarGold.withValues(alpha: 0.25)),
        ),
        navigationBarTheme: NavigationBarThemeData(
          height: 72,
          backgroundColor: bottomBarGold,
          surfaceTintColor: Colors.transparent,
          indicatorColor: Colors.white,
          overlayColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.pressed)) {
              return Colors.white.withValues(alpha: 0.60);
            }
            if (states.contains(WidgetState.hovered)) {
              return Colors.white.withValues(alpha: 0.40);
            }
            return null;
          }),
          iconTheme: const WidgetStatePropertyAll(
            IconThemeData(color: ink, size: standardIconSize),
          ),
          labelTextStyle: WidgetStateProperty.resolveWith((states) {
            return TextStyle(
              fontSize: navBarFontSize,
              fontWeight: states.contains(WidgetState.selected)
                  ? FontWeight.w600
                  : FontWeight.w500,
              color: ink,
            );
          }),
        ),
      );
}
