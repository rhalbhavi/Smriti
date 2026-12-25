import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smriti/core/localization/app_strings.dart';
import 'package:smriti/features/music/music_screen.dart';
import 'package:smriti/features/photos/photos_screen.dart';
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
          home: AppShell(locale: Locale('en'), onLocaleChanged: _ignoreLocale),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      if (find.text('Use your location?').evaluate().isNotEmpty) {
        await tester.tap(find.text('Not now'));
        await tester.pump();
      }

      expect(find.text('Chat'), findsOneWidget);
      expect(find.text('Dashboard'), findsOneWidget);
      expect(find.text('Settings'), findsOneWidget);
      expect(find.byTooltip('My Contacts'), findsOneWidget);
      expect(find.text('Calendar'), findsNothing);
      expect(find.byTooltip('Reminders'), findsOneWidget);
      expect(find.byTooltip('Gallery'), findsOneWidget);
      expect(find.byTooltip('Music'), findsOneWidget);
      expect(find.text('Family'), findsNothing);
      expect(find.text('Settings'), findsOneWidget);
      expect(find.text('Touch to Speak'), findsNothing);
      expect(find.bySemanticsLabel('Touch to Speak'), findsOneWidget);
      expect(find.text('Missed Call'), findsNothing);

      await tester.tap(find.byTooltip('Gallery'));
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(PhotosScreen), findsOneWidget);
      expect(find.text('Touch to Speak'), findsNothing);

      await tester.tap(find.byTooltip('Music'));
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(MusicScreen), findsOneWidget);
    },
  );

  testWidgets('wide landscape uses a sidebar and floating voice control', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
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
        home: AppShell(locale: Locale('en'), onLocaleChanged: _ignoreLocale),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    if (find.text('Use your location?').evaluate().isNotEmpty) {
      await tester.tap(find.text('Not now'));
      await tester.pump();
    }
    expect(find.byTooltip('Collapse sidebar'), findsOneWidget);
    expect(find.text('Recent Chats'), findsOneWidget);
    expect(find.text('Dashboard'), findsOneWidget);
    expect(find.text('Touch to Speak'), findsOneWidget);
    expect(find.text('Chat'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

void _ignoreLocale(Locale locale) {}
