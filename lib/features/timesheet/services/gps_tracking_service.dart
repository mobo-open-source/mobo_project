import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

/// GPS location data with address info.
class LocationData {
  /// Latitude in decimal degrees.
  final double latitude;
  /// Longitude in decimal degrees.
  final double longitude;
  /// Display string for the position (formatted coordinates, not a reverse-geocoded address).
  final String address;
  /// When the location was captured; defaults to the construction time.
  final DateTime timestamp;

  LocationData({
    required this.latitude,
    required this.longitude,
    required this.address,
    DateTime? timestamp,
  }) : timestamp = timestamp ?? DateTime.now();
}

/// Service for handling GPS work tracking.
class GpsTrackingService {
  GpsTrackingService._();
  static GpsTrackingService _instance = GpsTrackingService._();
  /// Shared singleton instance.
  static GpsTrackingService get instance => _instance;

  /// Replaces the singleton with [mock]; for tests only.
  @visibleForTesting
  static void setInstanceForTesting(GpsTrackingService mock) {
    _instance = mock;
  }

  /// Check if location services are enabled and permissions are granted.
  Future<bool> isLocationAvailable() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return false;

    LocationPermission permission = await Geolocator.checkPermission();
    return permission == LocationPermission.always ||
        permission == LocationPermission.whileInUse;
  }

  /// Request location permissions from the user.
  Future<bool> requestPermission() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return false;

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) return false;
    }

    if (permission == LocationPermission.deniedForever) return false;

    return true;
  }

  /// Get current location data.
  Future<LocationData?> getCurrentLocation() async {
    try {
      final hasPermission = await requestPermission();
      if (!hasPermission) return null;

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 10),
        ),
      );

      // Create a simple address string from coordinates
      final address = '${position.latitude.toStringAsFixed(4)}°, '
          '${position.longitude.toStringAsFixed(4)}°';

      return LocationData(
        latitude: position.latitude,
        longitude: position.longitude,
        address: address,
      );
    } catch (e) {
      return null;
    }
  }

  /// Get a human-readable location string.
  String formatLocation(double lat, double lng) {
    String latDir = lat >= 0 ? 'N' : 'S';
    String lngDir = lng >= 0 ? 'E' : 'W';
    return '${lat.abs().toStringAsFixed(4)}° $latDir, '
        '${lng.abs().toStringAsFixed(4)}° $lngDir';
  }
}
