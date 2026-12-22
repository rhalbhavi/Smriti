import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smriti/features/auth/account_screen.dart';

void main() {
  testWidgets('unconfigured account clearly remains in local mode',
      (tester) async {
    await tester
        .pumpWidget(const MaterialApp(home: Scaffold(body: AccountScreen())));
    expect(
        find.textContaining('Cloud account is not configured'), findsOneWidget);
    expect(find.textContaining('local session mode'), findsOneWidget);
  });
}
