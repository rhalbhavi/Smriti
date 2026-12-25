import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

class DeviceCoordinates {
  const DeviceCoordinates(this.latitude, this.longitude);
  final double latitude;
  final double longitude;
}

abstract interface class DeviceLocationService {
  Future<DeviceCoordinates> currentCoordinates();
}

class GeolocatorDeviceLocationService implements DeviceLocationService {
  const GeolocatorDeviceLocationService();

  @override
  Future<DeviceCoordinates> currentCoordinates() async {
    final position = await currentPosition();
    return DeviceCoordinates(position.latitude, position.longitude);
  }

  Future<Position> currentPosition() async {
    if (kIsWeb) {
      // Calling getCurrentPosition directly from the user's Continue tap lets
      // the browser show its native site-location permission prompt.
      try {
        final position = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.low,
            timeLimit: Duration(seconds: 12),
          ),
        );
        return position;
      } on PermissionDeniedException {
        throw LocationPermissionDeniedException();
      }
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied) {
      throw LocationPermissionDeniedException();
    }
    if (permission == LocationPermission.deniedForever) {
      throw LocationPermissionPermanentlyDeniedException();
    }
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw LocationServiceDisabledException();
    }
    final position = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.low,
        timeLimit: Duration(seconds: 12),
      ),
    );
    return position;
  }
}

class LocationServiceDisabledException implements Exception {}

class LocationPermissionDeniedException implements Exception {}

class LocationPermissionPermanentlyDeniedException implements Exception {}
