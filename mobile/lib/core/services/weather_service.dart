import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

@immutable
class WeatherSnapshot {
  const WeatherSnapshot({
    required this.temperatureCelsius,
    required this.condition,
    required this.locationName,
    required this.weatherCode,
  });

  final int temperatureCelsius;
  final String condition;
  final String locationName;
  final int weatherCode;
}

@immutable
class CitySearchResult {
  const CitySearchResult({
    required this.name,
    required this.regionLabel,
    required this.latitude,
    required this.longitude,
  });

  final String name;
  final String regionLabel;
  final double latitude;
  final double longitude;
}

abstract class WeatherClient {
  Future<CitySearchResult?> resolveCoordinates(
      {required double latitude, required double longitude});
  Future<WeatherSnapshot?> fetchCurrentWeather({
    required double latitude,
    required double longitude,
    required String locationName,
  });
}

/// Live weather client backed by Open-Meteo (keyless, requires explicit city
/// selection or permissioned device coordinates; never uses hardcoded demo coordinates).
class OpenMeteoWeatherClient implements WeatherClient {
  OpenMeteoWeatherClient({http.Client? httpClient})
      : _httpClient = httpClient ?? http.Client();

  final http.Client _httpClient;

  @override
  Future<CitySearchResult?> resolveCoordinates(
      {required double latitude, required double longitude}) async {
    final uri = Uri.https('geocoding-api.open-meteo.com', '/v1/reverse', {
      'latitude': latitude.toString(),
      'longitude': longitude.toString(),
      'language': 'en',
      'format': 'json',
    });
    final json = await _getJson(uri);
    final results = json?['results'];
    if (results is! List ||
        results.isEmpty ||
        results.first is! Map<String, dynamic>) {
      return null;
    }
    final item = results.first as Map<String, dynamic>;
    final name = item['name'];
    if (name is! String || name.isEmpty) return null;
    return CitySearchResult(
        name: name,
        regionLabel: [item['admin1'], item['country']]
            .whereType<String>()
            .where((value) => value.isNotEmpty)
            .join(', '),
        latitude: latitude,
        longitude: longitude);
  }

  @override
  Future<WeatherSnapshot?> fetchCurrentWeather({
    required double latitude,
    required double longitude,
    required String locationName,
  }) async {
    final uri = Uri.https('api.open-meteo.com', '/v1/forecast', {
      'latitude': latitude.toString(),
      'longitude': longitude.toString(),
      'current': 'temperature_2m,weather_code',
      'timezone': 'auto',
    });
    final json = await _getJson(uri);
    final current = json?['current'];
    if (current is! Map<String, dynamic>) return null;
    final temp = current['temperature_2m'];
    final code = current['weather_code'];
    if (temp is! num || code is! num) return null;
    final wmo = code.toInt();
    return WeatherSnapshot(
      temperatureCelsius: temp.round(),
      condition: conditionForWmoCode(wmo),
      locationName: locationName,
      weatherCode: wmo,
    );
  }

  Future<Map<String, dynamic>?> _getJson(Uri uri) async {
    try {
      final response =
          await _httpClient.get(uri).timeout(const Duration(seconds: 6));
      if (response.statusCode != 200) return null;
      final decoded = jsonDecode(response.body);
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  static String conditionForWmoCode(int code) => switch (code) {
        0 => 'Clear sky',
        1 || 2 => 'Partly cloudy',
        3 => 'Overcast',
        45 || 48 => 'Foggy',
        51 || 53 || 55 || 56 || 57 => 'Drizzle',
        61 || 63 || 65 || 66 || 67 => 'Rain',
        71 || 73 || 75 || 77 => 'Snow',
        80 || 81 || 82 => 'Rain showers',
        85 || 86 => 'Snow showers',
        95 || 96 || 99 => 'Thunderstorm',
        _ => 'Mild',
      };
}
