import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smriti/core/models/everyday_records.dart';
import 'package:smriti/features/contacts/my_contacts_screen.dart';

void main() {
  testWidgets('a contact birthday is listed from the shared person record',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: MyContactsScreen(
          contacts: [
            ContactRecord(name: 'Riya', birthday: DateTime(1990, 5, 12)),
          ],
        ),
      ),
    ));
    expect(find.text('Riya'), findsOneWidget);
    await tester.tap(find.text('Birthdays'));
    await tester.pumpAndSettle();
    expect(find.text('Riya'), findsOneWidget);
  });
}
