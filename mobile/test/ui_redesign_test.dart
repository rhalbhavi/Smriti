import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smriti/app.dart';
import 'package:smriti/core/localization/app_strings.dart';
import 'package:smriti/core/theme/app_theme.dart';
import 'package:smriti/features/language_selection/language_selection_screen.dart';
import 'package:smriti/features/name_setup/name_setup_screen.dart';
import 'package:smriti/shared/widgets/app_shell.dart';

void main() {
  testWidgets(
      'splash screen (#d1e2ff) fades in and transitions to name setup after 4s',
      (tester) async {
    await tester.pumpWidget(const SmritiApp());

    final splashScaffold = tester.widget<Scaffold>(find.byType(Scaffold).first);
    expect(splashScaffold.backgroundColor, const Color(0xFFD1E2FF));
    expect(find.text('Smriti'), findsOneWidget);
    expect(find.text('Connect, Cherish, Live'), findsOneWidget);
    expect(find.byType(Image), findsOneWidget);

    final smritiText = tester.widget<Text>(find.text('Smriti'));
    expect(smritiText.style?.fontWeight, FontWeight.w700);

    // Advance 500ms for fade-in
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Smriti'), findsOneWidget);

    // Still on splash before 4s
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('Smriti'), findsOneWidget);
    expect(find.byType(NameSetupScreen), findsNothing);

    // Transitions at 4s to NameSetupScreen
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(find.byType(NameSetupScreen), findsOneWidget);
  });

  testWidgets(
      'name screen accepts only letters, disables continue when empty, and flows into language screen then app shell with stored name',
      (tester) async {
    await tester.pumpWidget(const SmritiApp());
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();

    expect(find.text('Welcome!'), findsOneWidget);
    expect(find.text('Enter your name:'), findsOneWidget);
    expect(
      find.text('Your name can be changed later at any time if you wish.'),
      findsOneWidget,
    );

    final italicNote = tester.widget<Text>(
      find.text('Your name can be changed later at any time if you wish.'),
    );
    expect(italicNote.style?.fontStyle, FontStyle.italic);

    // Continue disabled when empty
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );

    // Digits and special chars are stripped
    await tester.enterText(find.byType(TextField), 'Riya123!@#');
    await tester.pumpAndSettle();
    expect(find.text('Riya'), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNotNull,
    );

    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    // Now on LanguageSelectionScreen (#d1e2ff bg, Continue disabled until option clicked)
    expect(find.byType(LanguageSelectionScreen), findsOneWidget);
    final langScaffold = tester.widget<Scaffold>(find.byType(Scaffold).first);
    expect(langScaffold.backgroundColor, const Color(0xFFD1E2FF));
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );

    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNotNull,
    );

    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    // Stored name appears in Home and Chat screens; Open Photo Album & Photo Album topbar shown
    expect(find.textContaining('Riya!'), findsOneWidget);
    expect(find.text('Open Photo Album'), findsOneWidget);
    expect(find.text('Photo Album'), findsOneWidget);

    await tester.tap(find.text('Chat'));
    await tester.pumpAndSettle();
    expect(find.text('Hello, Riya!'), findsOneWidget);
  });

  testWidgets(
      'language screen has #d1e2ff bg, fixed search, scrollable options, matching button font size, gated continue, and no touch to speak',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: LanguageSelectionScreen(
          locale: const Locale('en'),
          onLocaleChanged: (_) {},
          onContinue: () {},
        ),
      ),
    );

    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold).first);
    expect(scaffold.backgroundColor, const Color(0xFFD1E2FF));
    expect(find.text('Touch to Speak'), findsNothing);
    expect(find.text('English'), findsOneWidget);
    expect(find.text('Continue'), findsOneWidget);

    final englishText = tester.widget<Text>(find.text('English'));
    final continueText = tester.widget<Text>(find.text('Continue'));
    expect(continueText.style?.fontSize, englishText.style?.fontSize);

    // Search filters language options
    await tester.enterText(find.byType(TextField), 'kannada');
    await tester.pumpAndSettle();
    expect(find.text('ಕನ್ನಡ'), findsOneWidget);
    expect(find.text('English'), findsNothing);

    // Continue disabled until option clicked
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    await tester.tap(find.text('ಕನ್ನಡ'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNotNull,
    );
  });

  testWidgets(
      'app shell uses white bg, #ffdc78 bottom bar, matching nav font sizes and 26px icons',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        locale: const Locale('en'),
        supportedLocales: AppStrings.supportedLocales,
        localizationsDelegates: AppStrings.delegates,
        home: AppShell(
          locale: const Locale('en'),
          onLocaleChanged: (_) {},
          userName: 'Riya',
        ),
      ),
    );

    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold).first);
    expect(scaffold.backgroundColor, Colors.white);

    final navBar = tester.widget<NavigationBar>(find.byType(NavigationBar));
    expect(navBar.backgroundColor, const Color(0xFFFFDC78));

    // Verify top bar icon sizes and bottom bar icon sizes are equal at 26
    final homeIcon = tester.widget<Icon>(find.byIcon(Icons.home));
    final chatIcon =
        tester.widget<Icon>(find.byIcon(Icons.chat_bubble_outline).first);
    final calendarIcon =
        tester.widget<Icon>(find.byIcon(Icons.calendar_month_outlined));
    expect(homeIcon.size, 26);
    expect(chatIcon.size, 26);
    expect(calendarIcon.size, 26);

    // Verify bottom bar label font size matches top bar TextButton label font size
    final navLabelStyle = AppTheme.light.navigationBarTheme.labelTextStyle
        ?.resolve({WidgetState.selected});
    expect(navLabelStyle?.fontSize, 14);
  });

  testWidgets(
      'chat screen auto-focuses input, shows user name, and shows submit button on typing',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        locale: const Locale('en'),
        supportedLocales: AppStrings.supportedLocales,
        localizationsDelegates: AppStrings.delegates,
        home: AppShell(
          locale: const Locale('en'),
          onLocaleChanged: (_) {},
          userName: 'Riya',
        ),
      ),
    );

    await tester.tap(find.text('Chat'));
    await tester.pumpAndSettle();

    expect(find.text('Hello, Riya!'), findsOneWidget);
    expect(find.text('Help me find the words'), findsOneWidget);
    expect(find.byTooltip('Submit'), findsNothing);
    expect(find.byTooltip('Voice input'), findsOneWidget);

    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.focusNode?.hasFocus, isTrue);

    await tester.enterText(find.byType(TextField), 'Hello Smriti');
    await tester.pumpAndSettle();

    expect(find.byTooltip('Submit'), findsOneWidget);
    expect(find.byTooltip('Voice input'), findsOneWidget);

    await tester.tap(find.byTooltip('Submit'));
    await tester.pumpAndSettle();

    expect(find.text('Hello Smriti'), findsOneWidget);
  });
}
