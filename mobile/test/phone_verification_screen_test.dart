import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smriti/core/localization/app_strings.dart';
import 'package:smriti/features/auth/phone_verification_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  testWidgets('mandatory verification requires a valid mobile number', (
    tester,
  ) async {
    final user = User.fromJson({
      'id': 'account-id',
      'app_metadata': <String, dynamic>{},
      'user_metadata': <String, dynamic>{},
      'aud': 'authenticated',
      'created_at': DateTime.utc(2026).toIso8601String(),
    });
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        supportedLocales: AppStrings.supportedLocales,
        localizationsDelegates: AppStrings.delegates,
        home: PhoneVerificationScreen(user: user!, onVerified: (_) {}),
      ),
    );

    expect(find.text('Verify your phone number'), findsOneWidget);
    expect(find.textContaining('Your privacy matters'), findsOneWidget);
    final sendButton = find.ancestor(
      of: find.text('Send verification code'),
      matching: find.byType(FilledButton),
    );
    expect(tester.widget<FilledButton>(sendButton).onPressed, isNull);

    await tester.enterText(find.byType(TextField).first, '9876543210');
    await tester.pump();
    expect(tester.widget<FilledButton>(sendButton).onPressed, isNotNull);
  });
}
