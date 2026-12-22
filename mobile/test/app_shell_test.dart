import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smriti/core/localization/app_strings.dart';
import 'package:smriti/shared/widgets/app_shell.dart';

void main() {
  testWidgets(
    'shell exposes three primary destinations and direct top bar shortcuts',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          locale: Locale('en'),
          supportedLocales: AppStrings.supportedLocales,
          localizationsDelegates: AppStrings.delegates,
          home: AppShell(
            locale: Locale('en'),
            onLocaleChanged: _ignoreLocale,
          ),
        ),
      );

      expect(find.byType(NavigationDestination), findsNWidgets(3));
      expect(find.text('My Contacts'), findsOneWidget);
      expect(find.text('Calendar'), findsOneWidget);
      expect(find.text('Reminders'), findsOneWidget);
      expect(find.text('Photo Album'), findsOneWidget);
      expect(find.text('Settings'), findsOneWidget);
      expect(find.text('Touch to Speak'), findsOneWidget);
      expect(find.text('A little space in your day'), findsOneWidget);

      await tester.tap(find.text('Photo Album'));
      await tester.pumpAndSettle();
      expect(find.text('People & Faces'), findsOneWidget);
      expect(find.text('Albums'), findsOneWidget);
      expect(find.text('Touch to Speak'), findsOneWidget);
    },
  );
}

void _ignoreLocale(Locale locale) {}
