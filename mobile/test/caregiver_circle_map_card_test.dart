import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smriti/features/family/caregiver_circle_map_card.dart';

void main() {
  testWidgets('shows a clear state when the caregiver has no Circle', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CaregiverCircleMapCard(
            people: const [],
            locations: const [],
            onRefresh: () async {},
          ),
        ),
      ),
    );

    expect(find.text('Circle Map'), findsOneWidget);
    expect(find.text('No accepted Circle connections'), findsOneWidget);
    expect(find.text('No Circle members are available.'), findsOneWidget);
  });
}
