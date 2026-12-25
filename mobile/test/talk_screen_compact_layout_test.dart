import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smriti/core/theme/app_theme.dart';
import 'package:smriti/features/talk/talk_screen.dart';

void main() {
  testWidgets('chat sidebar stays within a narrow phone viewport', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(660, 1980);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(body: TalkScreen(userName: 'Friend')),
      ),
    );
    expect(tester.takeException(), isNull, reason: 'initial layout');
    await tester.pump(const Duration(seconds: 1));
    expect(tester.takeException(), isNull, reason: 'chat prompt layout');
    await tester.tap(find.byTooltip('Open recent chats'));
    await tester.pump();

    expect(tester.takeException(), isNull, reason: 'sidebar layout');
    expect(find.byTooltip('Close sidebar'), findsOneWidget);
  });
}
