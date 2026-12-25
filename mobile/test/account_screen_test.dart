import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smriti/core/theme/app_theme.dart';
import 'package:smriti/features/auth/account_choice_screen.dart';
import 'package:smriti/features/auth/account_screen.dart';
import 'package:smriti/features/auth/sign_in_screen.dart';

void main() {
  testWidgets(
    'account choices include local Guest Mode with requested colors',
    (tester) async {
      var enteredGuest = false;
      await tester.pumpWidget(
        MaterialApp(
          home: AccountChoiceScreen(
            onBack: () {},
            onSignUpRegular: () {},
            onSignUpCaregiver: () {},
            onSignIn: () {},
            onGuest: () => enteredGuest = true,
          ),
        ),
      );

      expect(find.text('Log in as Guest'), findsOneWidget);
      expect(_buttonColor(tester, 'Log in as Guest'), AppTheme.bottomBarGold);
      expect(
        _buttonColor(tester, 'Log in to existing account'),
        AppTheme.onboardingBlue,
      );
      expect(
        _buttonColor(tester, 'Sign Up as Regular User'),
        AppTheme.lavender,
      );
      expect(_buttonColor(tester, 'Sign Up as Caregiver'), AppTheme.lavender);

      await tester.tap(find.text('Log in as Guest'));
      expect(enteredGuest, isTrue);
    },
  );

  testWidgets('account screen does not expose Guest Mode', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: AccountScreen())),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Guest'), findsNothing);
  });

  testWidgets(
    'sign-in screen requires a configured provider and has no guest path',
    (tester) async {
      await tester.pumpWidget(const MaterialApp(home: SignInScreen()));
      expect(
        find.text(
          'Phone sign-in is unavailable until this build is configured with Supabase.',
        ),
        findsOneWidget,
      );
      expect(find.text('Send SMS code'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.ancestor(
                of: find.text('Send SMS code'),
                matching: find.byType(FilledButton),
              ),
            )
            .onPressed,
        isNull,
      );
      expect(find.textContaining('Guest'), findsNothing);
    },
  );

  testWidgets('account creation offers phone, Google, and Apple choices', (
    tester,
  ) async {
    var returned = false;
    await tester.pumpWidget(
      MaterialApp(
        home: SignInScreen(
          creatingAccount: true,
          onBack: () => returned = true,
        ),
      ),
    );

    expect(find.text('Create your Smriti account'), findsOneWidget);
    expect(find.text('Send SMS code'), findsOneWidget);
    expect(find.text('Continue with Google'), findsOneWidget);
    expect(find.text('Continue with Apple'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.arrow_back));
    expect(returned, isTrue);
  });
}

Color? _buttonColor(WidgetTester tester, String label) => tester
    .widget<FilledButton>(
      find
          .ancestor(of: find.text(label), matching: find.byType(FilledButton))
          .first,
    )
    .style
    ?.backgroundColor
    ?.resolve({});
