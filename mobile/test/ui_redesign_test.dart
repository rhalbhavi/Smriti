import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smriti/app.dart';
import 'package:smriti/core/audio/offline_tts_player.dart';
import 'package:smriti/core/localization/app_strings.dart';
import 'package:smriti/core/models/everyday_records.dart';
import 'package:smriti/core/services/missed_call_service.dart';
import 'package:smriti/core/services/weather_service.dart';
import 'package:smriti/core/theme/app_theme.dart';
import 'package:smriti/features/home/home_screen.dart';
import 'package:smriti/features/language_selection/language_selection_screen.dart';
import 'package:smriti/features/name_setup/name_setup_screen.dart';
import 'package:smriti/features/talk/talk_screen.dart';
import 'package:smriti/shared/widgets/app_shell.dart';
import 'package:smriti/shared/widgets/global_voice_control.dart';

class _FakeTtsPlayer implements TtsPlayer {
  final List<String> spokenTexts = [];
  int stopCount = 0;
  VoidCallback? onComplete;

  @override
  void setHandlers({
    VoidCallback? onComplete,
    VoidCallback? onCancel,
    VoidCallback? onError,
  }) {
    this.onComplete = onComplete;
  }

  @override
  Future<void> setLanguage(String languageCode) async {}

  @override
  Future<void> setSpeechRate(double rate) async {}

  @override
  Future<void> speak(String text) async {
    spokenTexts.add(text);
  }

  @override
  Future<void> stop() async {
    stopCount++;
  }

  @override
  void dispose() {}
}

class _FakeMissedCallService implements MissedCallService {
  const _FakeMissedCallService(this.result);
  final MissedCallFetchResult result;

  @override
  Future<MissedCallFetchResult> loadLatestMissedCall({
    required List<ContactRecord> contacts,
  }) async => result;
}

class _FakeWeatherClient implements WeatherClient {
  @override
  Future<CitySearchResult?> resolveCoordinates({
    required double latitude,
    required double longitude,
  }) async => const CitySearchResult(
    name: 'Bengaluru',
    regionLabel: 'Karnataka, India',
    latitude: 12.97,
    longitude: 77.59,
  );

  @override
  Future<WeatherSnapshot?> fetchCurrentWeather({
    required double latitude,
    required double longitude,
    required String locationName,
  }) async => WeatherSnapshot(
    temperatureCelsius: 28,
    condition: 'Partly cloudy',
    locationName: locationName,
    weatherCode: 2,
  );
}

void main() {
  testWidgets(
    'splash screen (#e2edff) fades in and transitions to name setup after 4s',
    (tester) async {
      await tester.pumpWidget(const SmritiApp());

      final splashScaffold = tester.widget<Scaffold>(
        find.byType(Scaffold).first,
      );
      expect(splashScaffold.backgroundColor, const Color(0xFFE2EDFF));
      expect(find.text('Smriti'), findsOneWidget);
      expect(find.text('Connect, Cherish, Live'), findsOneWidget);
      expect(find.byType(Image), findsOneWidget);

      final smritiText = tester.widget<Text>(find.text('Smriti'));
      expect(smritiText.style?.fontWeight, FontWeight.w700);
      expect(smritiText.style?.fontSize, 38);

      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Smriti'), findsOneWidget);

      await tester.pump(const Duration(seconds: 3));
      expect(find.text('Smriti'), findsOneWidget);
      expect(find.byType(NameSetupScreen), findsNothing);

      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(find.byType(NameSetupScreen), findsOneWidget);
    },
  );

  testWidgets(
    'name screen (#e2edff) accepts only letters, supports optional partial DOB, and flows into language screen then app shell',
    (tester) async {
      await tester.pumpWidget(const SmritiApp());
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();

      final nameScaffold = tester.widget<Scaffold>(find.byType(Scaffold).first);
      expect(nameScaffold.backgroundColor, const Color(0xFFE2EDFF));
      expect(find.text('Welcome!'), findsOneWidget);
      expect(find.text('Enter your name:'), findsOneWidget);
      expect(
        find.text('Your name can be changed later at any time if you wish.'),
        findsOneWidget,
      );
      expect(
        find.text('Choose your Date of Birth (optional)'),
        findsNWidgets(2),
      );

      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );

      await tester.enterText(find.byType(TextField), 'Riya123!@#');
      await tester.pumpAndSettle();
      expect(find.text('Riya'), findsOneWidget);

      await tester.tap(find.text('Choose your Date of Birth (optional)').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButtonFormField<int?>).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('May').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('14'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Date of Birth: 14 May'), findsOneWidget);

      expect(find.text('Select your location (optional)'), findsNothing);

      await tester.ensureVisible(find.text('Continue'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      expect(find.byType(LanguageSelectionScreen), findsOneWidget);
      final langScaffold = tester.widget<Scaffold>(find.byType(Scaffold).first);
      expect(langScaffold.backgroundColor, const Color(0xFFE2EDFF));
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );

      await tester.tap(find.text('English'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Riya!'), findsNWidgets(2));
      expect(find.text('Gallery'), findsOneWidget);

      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      expect(find.text('Riya'), findsOneWidget);
      expect(find.text('14 May'), findsOneWidget);
      expect(find.text('India'), findsNothing);

      for (
        var attempt = 0;
        attempt < 20 && find.text('Chat').evaluate().isEmpty;
        attempt++
      ) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.tap(find.text('Chat').first);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Hello, Riya!'), findsOneWidget);
    },
  );

  testWidgets(
    'app shell uses #e2edff outer bg, white main content area, #ffdc78 bottom bar, equal topbar spacing, and exclusive bar selection',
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
      expect(scaffold.backgroundColor, const Color(0xFFE2EDFF));

      final contentWhiteFinder = find.byWidgetPredicate(
        (w) => w is ColoredBox && w.color == Colors.white,
      );
      expect(contentWhiteFinder, findsWidgets);

      final navBar = tester.widget<NavigationBar>(find.byType(NavigationBar));
      expect(navBar.backgroundColor, const Color(0xFFFFDC78));

      // White main content container extends all the way down to the bottom bar,
      // and GlobalVoiceControl sits centered without spanning the full content width.
      final whiteRect = tester.getRect(contentWhiteFinder.first);
      final navRect = tester.getRect(find.byType(NavigationBar));
      final voiceRect = tester.getRect(find.byType(GlobalVoiceControl));
      expect(whiteRect.bottom, closeTo(navRect.top, 0.5));
      expect(voiceRect.width, lessThan(whiteRect.width));

      // Submitting chat from Home navigates directly to Chat screen with message + sidebar thread
      await tester.enterText(find.byType(TextField), 'Check in from home');
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Submit'));
      await tester.pumpAndSettle();

      expect(find.text('Recent'), findsOneWidget);
      expect(find.text('Check in from home'), findsNWidgets(2));

      // Clicking a topbar option clears bottom bar selected styling and highlights only that topbar option
      await tester.tap(find.text('Reminders').first);
      await tester.pumpAndSettle();

      final navTheme = tester.widget<NavigationBarTheme>(
        find.byType(NavigationBarTheme),
      );
      expect(navTheme.data.indicatorColor, Colors.transparent);
      expect(find.byIcon(Icons.home), findsNothing);
    },
  );

  testWidgets(
    'home screen shows two Quick Access cards and recent music beside weather',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      const contacts = [
        ContactRecord(
          name: 'Riya',
          relationship: 'Grand-Niece',
          relationshipConfirmed: true,
          phone: '+91 98765 43210',
        ),
        ContactRecord(
          name: 'Aarav',
          relationship: 'Neighbor',
          relationshipConfirmed: false,
          phone: '+91 90000 11111',
        ),
      ];

      final rel = findConfirmedRelationship(
        contacts: contacts,
        callerName: 'Riya',
      );
      final unconfirmedRel = findConfirmedRelationship(
        contacts: contacts,
        callerName: 'Aarav',
      );
      expect(rel, 'Grand-Niece');
      expect(unconfirmedRel, isNull);

      final fakeMissed = _FakeMissedCallService(
        MissedCallFetchResult(
          status: MissedCallAccessStatus.available,
          latestMissedCall: MissedCallRecord(
            callerName: 'Riya',
            phone: '+91 98765 43210',
            timestamp: DateTime(2026, 12, 22, 10, 30),
            confirmedRelationship: rel,
          ),
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          locale: const Locale('en'),
          supportedLocales: AppStrings.supportedLocales,
          localizationsDelegates: AppStrings.delegates,
          home: Scaffold(
            body: HomeScreen(
              userName: 'Anjali',
              contacts: contacts,
              reminders: const [ReminderRecord(text: 'Drink water')],
              lastPlayedTrack: const MusicTrackRecord(
                title: 'Lag Ja Gale',
                artist: 'Lata Mangeshkar',
              ),
              weatherClient: _FakeWeatherClient(),
              initialWeather: const WeatherSnapshot(
                temperatureCelsius: 28,
                condition: 'Partly cloudy',
                locationName: 'Bengaluru',
                weatherCode: 2,
              ),
              missedCallService: fakeMissed,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();

      // Quick Access contains only the requested two cards.
      expect(find.text('Quick Access'), findsOneWidget);
      expect(find.text('Events & Reminders'), findsOneWidget);
      expect(find.text('Small Moments'), findsOneWidget);
      expect(find.text('My Music'), findsNothing);
      expect(find.text('Lag Ja Gale'), findsOneWidget);
      expect(find.text('Lata Mangeshkar'), findsOneWidget);
      expect(find.text('Drink water'), findsOneWidget);
      expect(find.text('Missed Call'), findsNothing);
      expect(find.text('Recent Photo'), findsNothing);

      // Compact weather sits beside the greeting (no standalone Weather card).
      expect(find.text('28° · Partly cloudy'), findsOneWidget);
      expect(find.text('Bengaluru'), findsOneWidget);
      final greetingRect = tester.getRect(find.textContaining('Anjali!').first);
      final weatherRect = tester.getRect(find.text('28° · Partly cloudy'));
      expect(weatherRect.left, greaterThan(greetingRect.left));

      expect(find.text('Coming Up · Today'), findsNothing);
      expect(find.text('Nothing scheduled'), findsNothing);

      expect(find.text('News'), findsNothing);
      expect(find.text('Choose photos'), findsOneWidget);
      expect(find.bySemanticsLabel('Scenery photo placeholder'), findsNothing);
    },
  );

  testWidgets('mobile Home keeps the two Quick Access cards in one row', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(
          body: HomeScreen(
            initialWeather: WeatherSnapshot(
              temperatureCelsius: 22,
              condition: 'Clear sky',
              locationName: 'Home',
              weatherCode: 0,
            ),
            missedCallService: _FakeMissedCallService(
              MissedCallFetchResult(
                status: MissedCallAccessStatus.available,
                latestMissedCall: MissedCallRecord(callerName: 'A friend'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    Finder cardFor(String title) =>
        find.ancestor(of: find.text(title), matching: find.byType(Card)).first;
    final events = tester.getRect(cardFor('Events & Reminders'));
    final smallMoments = tester.getRect(cardFor('Small Moments'));

    expect(smallMoments.top, events.top);
    expect(smallMoments.left, greaterThan(events.right));
    expect(events.height, smallMoments.height);
    expect(find.text('Missed Call'), findsNothing);
    expect(find.text('My Music'), findsNothing);
  });

  testWidgets('home screen keeps greeting and weather in one compact row', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        locale: const Locale('en'),
        supportedLocales: AppStrings.supportedLocales,
        localizationsDelegates: AppStrings.delegates,
        home: const Scaffold(
          body: HomeScreen(
            userName: 'Anjali',
            initialWeather: WeatherSnapshot(
              temperatureCelsius: 28,
              condition: 'Partly cloudy',
              locationName: 'Bengaluru',
              weatherCode: 2,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    final greetingRect = tester.getRect(find.textContaining('Anjali!').first);
    final weatherRect = tester.getRect(find.text('28° · Partly cloudy'));
    expect(weatherRect.left, greaterThan(greetingRect.left));
    expect(weatherRect.top, lessThan(greetingRect.bottom));
  });

  testWidgets(
    'chat screen starts with empty recent sidebar, rectangular New chat button, and adds submitted chat to Recent',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(body: TalkScreen(userName: 'Riya')),
        ),
      );
      await tester.pump(const Duration(seconds: 1));

      expect(find.text('Recent'), findsOneWidget);
      expect(find.text('No recent chats yet'), findsOneWidget);
      expect(find.text('New chat'), findsNWidgets(2));

      await tester.enterText(find.byType(TextField), 'Hello Smriti');
      await tester.pump();
      await tester.tap(find.byTooltip('Submit'));
      await tester.pump();

      expect(find.text('No recent chats yet'), findsNothing);
      expect(find.text('Hello Smriti'), findsNWidgets(2));

      await tester.tap(find.text('New chat').last);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Hello, Riya!'), findsOneWidget);
    },
  );

  testWidgets(
    'response box volume icon plays offline TTS, toggles to pause, stops immediately, and replays from beginning',
    (tester) async {
      final fakeTts = _FakeTtsPlayer();
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: TalkScreen(userName: 'Riya', ttsPlayer: fakeTts),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 1));

      await tester.enterText(find.byType(TextField), 'Hi');
      await tester.pump();
      await tester.tap(find.byTooltip('Submit'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      await tester.tap(find.byTooltip('Read aloud'));
      await tester.pump();
      expect(fakeTts.spokenTexts, [
        'I cannot answer that on this device yet. Open-ended chat needs an optional on-device model, which is not installed.',
      ]);
      expect(find.byIcon(Icons.pause), findsOneWidget);

      final stopsBeforePause = fakeTts.stopCount;
      await tester.tap(find.byTooltip('Pause audio'));
      await tester.pump();
      expect(fakeTts.stopCount, stopsBeforePause + 1);
      expect(find.byIcon(Icons.volume_up_outlined), findsOneWidget);

      await tester.tap(find.byTooltip('Read aloud'));
      await tester.pump();
      expect(fakeTts.spokenTexts.length, 2);
    },
  );
}
