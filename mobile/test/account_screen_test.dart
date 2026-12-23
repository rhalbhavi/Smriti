import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smriti/features/auth/account_screen.dart';
import 'package:smriti/features/auth/sign_in_screen.dart';

void main() {
  testWidgets('guest account clearly stays local and can start sign-in',
      (tester) async {
    var tapped = false;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: AccountScreen(onSignInTap: () => tapped = true))));
    await tester.pumpAndSettle();
    expect(find.text('Guest mode'), findsOneWidget);
    expect(find.textContaining('does not sync across devices'), findsOneWidget);
    await tester.tap(find.text('Create an account or sign in'));
    expect(tapped, isTrue);
  });

  testWidgets('sign-in screen offers guest mode without fake OTP success',
      (tester) async {
    var guest = false;
    await tester.pumpWidget(MaterialApp(
      home: SignInScreen(onContinueAsGuest: () => guest = true),
    ));
    expect(
        find.text(
            'Phone sign-in is unavailable until this build is configured with Supabase.'),
        findsOneWidget);
    expect(find.text('Send one-time code'), findsOneWidget);
    expect(
        tester
            .widget<FilledButton>(find.ancestor(
              of: find.text('Send one-time code'),
              matching: find.byType(FilledButton),
            ))
            .onPressed,
        isNull);
    await tester.drag(find.byType(ListView), const Offset(0, -420));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Continue as Guest'));
    await tester.tap(find.text('Continue as Guest'));
    expect(guest, isTrue);
  });
}
