import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smriti/features/memories/memories_screen.dart';

void main() {
  testWidgets('user can create and search a memory', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: MemoriesScreen())),
    );
    await tester.tap(find.text('Add memory'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.widgetWithText(TextField, 'Title'), 'Mysore trip');
    await tester.enterText(find.widgetWithText(TextField, 'Story or note'),
        'We visited the palace together.');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Mysore trip'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'palace');
    await tester.pumpAndSettle();
    expect(find.text('Mysore trip'), findsOneWidget);
  });
}
