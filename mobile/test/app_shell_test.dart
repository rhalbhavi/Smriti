import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smriti/core/localization/app_strings.dart';
import 'package:smriti/shared/widgets/app_shell.dart';

void main() {
  testWidgets(
    'shell exposes three primary destinations and direct top bar shortcuts',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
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
      await tester.pump();
      expect(find.text('Use your location?'), findsOneWidget);
      await tester.tap(find.text('Not now'));
      await tester.pump();

      expect(find.text('Chat'), findsNWidgets(2));
      expect(find.text('My Contacts'), findsOneWidget);
      expect(find.text('Calendar'), findsNothing);
      expect(find.byTooltip('Reminders'), findsOneWidget);
      expect(find.byTooltip('Photos'), findsOneWidget);
      expect(find.byTooltip('Music'), findsOneWidget);
      expect(find.text('Family'), findsNothing);
      expect(find.byTooltip('Settings'), findsOneWidget);
      expect(find.text('Touch to Speak'), findsOneWidget);
      expect(find.byIcon(Icons.chat_bubble_outline), findsOneWidget);
      expect(find.text('Missed Call'), findsNothing);

      await tester.tap(find.byTooltip('Photos'));
      await tester.pumpAndSettle();
      expect(find.text('People & Faces'), findsOneWidget);
      expect(find.text('Albums'), findsOneWidget);
      expect(find.text('Touch to Speak'), findsOneWidget);

      await tester.tap(find.byTooltip('Music'));
      await tester.pumpAndSettle();
      expect(find.text('Music playback and playlists are not connected yet.'),
          findsOneWidget);
    },
  );
}

void _ignoreLocale(Locale locale) {}
