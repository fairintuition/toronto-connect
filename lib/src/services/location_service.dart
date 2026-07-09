import 'dart:math';
import 'package:geolocator/geolocator.dart';

class LocationService {
  // Default coordinates: Union Station, Toronto
  static const double defaultLatitude = 43.6453;
  static const double defaultLongitude = -79.3806;

  // Retrieve user's current position (with fallback to default if permission denied or unavailable)
  Future<Position> getCurrentLocation() async {
    bool serviceEnabled;
    LocationPermission permission;

    try {
      serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        return _getDefaultPosition();
      }

      permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          return _getDefaultPosition();
        }
      }

      if (permission == LocationPermission.deniedForever) {
        return _getDefaultPosition();
      }

      // If permissions are granted, fetch current position with a timeout
      return await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.medium,
      ).timeout(const Duration(seconds: 5), onTimeout: () => _getDefaultPosition());
    } catch (_) {
      return _getDefaultPosition();
    }
  }

  // Create a mock Position object for defaults
  Position _getDefaultPosition() {
    return Position(
      latitude: defaultLatitude,
      longitude: defaultLongitude,
      timestamp: DateTime.now(),
      accuracy: 0.0,
      altitude: 0.0,
      heading: 0.0,
      speed: 0.0,
      speedAccuracy: 0.0,
      altitudeAccuracy: 0.0,
      headingAccuracy: 0.0,
    );
  }

  // Calculate distance in kilometers using the Haversine formula
  double calculateDistance(double startLat, double startLng, double endLat, double endLng) {
    const double earthRadius = 6371.0; // In kilometers

    double dLat = _toRadians(endLat - startLat);
    double dLng = _toRadians(endLng - startLng);

    double a = sin(dLat / 2) * sin(dLat / 2) +
        cos(_toRadians(startLat)) *
            cos(_toRadians(endLat)) *
            sin(dLng / 2) *
            sin(dLng / 2);

    double c = 2 * atan2(sqrt(a), sqrt(1 - a));
    return earthRadius * c;
  }

  double _toRadians(double degree) {
    return degree * pi / 180;
  }

  // Sorting helper: Rank places by proximity
  List<T> rankByProximity<T>({
    required List<T> items,
    required double userLat,
    required double userLng,
    required double? Function(T) getLat,
    required double? Function(T) getLng,
  }) {
    List<T> sortedList = List.from(items);
    sortedList.sort((a, b) {
      double? latA = getLat(a);
      double? lngA = getLng(a);
      double? latB = getLat(b);
      double? lngB = getLng(b);

      if (latA == null || lngA == null) return 1; // Put nulls at the end
      if (latB == null || lngB == null) return -1;

      double distA = calculateDistance(userLat, userLng, latA, lngA);
      double distB = calculateDistance(userLat, userLng, latB, lngB);

      return distA.compareTo(distB);
    });
    return sortedList;
  }
}
