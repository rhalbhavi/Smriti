import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smriti/core/models/everyday_records.dart';
import 'package:smriti/features/reminders/reminders_screen.dart';

void main() {
  testWidgets('reminder can be added and marked complete', (tester) async {
    await tester
        .pumpWidget(const MaterialApp(home: Scaffold(body: RemindersScreen())));
    await tester.tap(find.text('Add Reminder').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Call my son');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Call my son'), findsWidgets);
    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();
    expect(find.text('Completed'), findsOneWidget);
  });

  testWidgets('a birthday reminder is configured to repeat every year',
      (tester) async {
    await tester
        .pumpWidget(const MaterialApp(home: Scaffold(body: RemindersScreen())));
    await tester.tap(find.text('Add Reminder').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Mum birthday');
    await tester.tap(find.byType(DropdownButtonFormField<ReminderKind>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Birthday').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('Mum birthday'), findsWidgets);
    expect(find.textContaining('Every year'), findsOneWidget);
  });

  testWidgets('selecting a weekday shows its scheduled reminder',
      (tester) async {
    final today = DateTime.now();
    final monday = DateTime(today.year, today.month, today.day)
        .subtract(Duration(days: today.weekday - DateTime.monday));
    final mondayReminder = ReminderRecord(
      id: 'monday',
      text: 'Monday appointment',
      kind: ReminderKind.appointment,
      scheduledAt: DateTime(monday.year, monday.month, monday.day, 9),
    );
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: RemindersScreen(reminders: [mondayReminder]),
      ),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(
        ValueKey('week-day-${monday.year}-${monday.month}-${monday.day}')));
    await tester.pumpAndSettle();

    expect(find.text('Monday appointment'), findsOneWidget);
  });
}
