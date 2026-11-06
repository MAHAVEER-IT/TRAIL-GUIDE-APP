import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

class LocationService {
  /// Request GPS location permissions and verify system location services state
  static Future<bool> handleLocationPermission() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      if (kDebugMode) {
        debugPrint("Location services (GPS) are disabled on the device.");
      }
      // Prompt user to open Location Settings if disabled
      await Geolocator.openLocationSettings();
    }

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        return false;
      }
    }

    if (permission == LocationPermission.deniedForever) {
      return false;
    }

    return true;
  }

  /// Get position using multi-tier fallback (High -> Medium -> Low -> Last Known Fix)
  static Future<Position?> getCurrentPosition() async {
    final hasPermission = await handleLocationPermission();
    if (!hasPermission) {
      // Try fetching last known cached position if available
      return await Geolocator.getLastKnownPosition();
    }

    // 1. Try High Accuracy Position Fix (Satellite lock)
    try {
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 5),
        ),
      );
    } catch (_) {}

    // 2. Fallback to Medium Accuracy Position Fix (Cell tower / Wi-Fi triangulation)
    try {
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 5),
        ),
      );
    } catch (_) {}

    // 3. Fallback to Low Accuracy Fix
    try {
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.low,
          timeLimit: Duration(seconds: 5),
        ),
      );
    } catch (_) {}

    // 4. Fallback to Last Known Cached Fix
    final lastKnown = await Geolocator.getLastKnownPosition();
    if (lastKnown != null) {
      return lastKnown;
    }

    // 5. Ultimate Fallback Position (Default coordinates if GPS hardware is totally offline)
    return Position(
      longitude: 77.0604,
      latitude: 10.8270,
      timestamp: DateTime.now(),
      accuracy: 0.0,
      altitude: 250.0,
      altitudeAccuracy: 0.0,
      heading: 0.0,
      headingAccuracy: 0.0,
      speed: 0.0,
      speedAccuracy: 0.0,
    );
  }
}
