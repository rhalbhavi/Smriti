import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smriti/features/settings/settings_screen.dart';

void main() {
  testWidgets('guest settings adds Create an account and runs its action', (
    tester,
  ) async {
    var opened = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SettingsScreen(
            locale: const Locale('en'),
            onLocaleChanged: (_) {},
            onAccountTap: () {},
            showCreateAccount: true,
            onCreateAccountTap: () => opened = true,
          ),
        ),
      ),
    );

    expect(find.text('Create an account'), findsOneWidget);
    expect(
      find.text('Keep your progress and sync across devices'),
      findsOneWidget,
    );
    await tester.tap(find.text('Create an account'));
    expect(opened, isTrue);
  });

  testWidgets('regular settings do not add the guest upgrade option', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SettingsScreen(
            locale: const Locale('en'),
            onLocaleChanged: (_) {},
            onAccountTap: () {},
          ),
        ),
      ),
    );

    expect(find.text('Create an account'), findsNothing);
  });
}
