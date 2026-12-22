import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smriti/features/contacts/my_contacts_screen.dart';

void main() {
  testWidgets('a contact birthday is listed from the shared person record',
      (tester) async {
    await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: MyContactsScreen())));
    await tester.tap(find.text('Add contact'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Riya');
    await tester.tap(find.text('Add birthday (optional)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Riya'), findsOneWidget);
    await tester.tap(find.text('Birthdays'));
    await tester.pumpAndSettle();
    expect(find.text('Riya'), findsOneWidget);
  });
}
