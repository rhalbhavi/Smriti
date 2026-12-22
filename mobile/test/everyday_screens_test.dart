import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smriti/features/calendar/calendar_screen.dart';
import 'package:smriti/features/reminders/reminders_screen.dart';

void main() {
  testWidgets('reminder can be added and marked complete', (tester) async {
    await tester
        .pumpWidget(const MaterialApp(home: Scaffold(body: RemindersScreen())));
    await tester.tap(find.text('Add reminder'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Call my son');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Call my son'), findsOneWidget);
    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();
    expect(find.text('Completed'), findsOneWidget);
  });

  testWidgets('calendar allows creating a dated event', (tester) async {
    await tester
        .pumpWidget(const MaterialApp(home: Scaffold(body: CalendarScreen())));
    await tester.tap(find.text('Add event'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Dentist appointment');
    await tester.tap(find.text('Choose date'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose time'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Dentist appointment'), findsOneWidget);
  });
}
