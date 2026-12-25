import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smriti/core/services/device_location_service.dart';
import 'package:smriti/core/services/weather_service.dart';
import 'package:smriti/core/theme/app_theme.dart';
import 'package:smriti/features/home/home_screen.dart';

class _DeniedLocation implements DeviceLocationService {
  @override
  Future<DeviceCoordinates> currentCoordinates() async {
    throw LocationPermissionDeniedException();
  }
}

void main() {
  testWidgets(
    'compact home keeps the companion beside the greeting without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(660, 1980);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(
            body: HomeScreen(
              userName: 'Friend',
              initialWeather: WeatherSnapshot(
                temperatureCelsius: 20,
                condition: 'Clear',
                locationName: 'Home',
                weatherCode: 0,
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      final image = tester.getRect(find.bySemanticsLabel('Smriti companion'));
      final greeting = tester.getRect(find.textContaining('Friend!'));
      expect(image.left, lessThan(greeting.left));
      expect(image.right, lessThanOrEqualTo(greeting.left));
    },
  );

  testWidgets('location settings guidance stays in a muted icon tooltip', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: HomeScreen(deviceLocationService: _DeniedLocation()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('Allow location access in device settings.'),
      findsNothing,
    );
    expect(
      find.byTooltip('Allow location access in device settings.'),
      findsOneWidget,
    );
    final weatherIcon = tester.widget<Icon>(
      find.byIcon(Icons.wb_sunny_outlined),
    );
    expect(weatherIcon.color, AppTheme.ink.withValues(alpha: 0.45));
    expect(tester.takeException(), isNull);
  });
}
