import 'dart:math';

const double kEdpFactoryLatitude = 13.03219597771693;
const double kEdpFactoryLongitude = 80.15540014389221;
const double kEdpFactoryRadiusMeters = 350.0; // Safe flexible boundary for indoor laptop Wi-Fi/GPS

enum LocationStatus {
  checking,
  verified,
  outOfRange,
  permissionDenied,
  unsupported,
  error,
}

class GeofenceResult {
  final LocationStatus status;
  final bool isInside;
  final double? latitude;
  final double? longitude;
  final double? accuracy;
  final double? distanceMeters;
  final String message;

  const GeofenceResult({
    required this.status,
    required this.isInside,
    this.latitude,
    this.longitude,
    this.accuracy,
    this.distanceMeters,
    required this.message,
  });

  String get formattedDistance {
    if (distanceMeters == null) return '';
    if (distanceMeters! < 1000) {
      return '${distanceMeters!.round()} m';
    } else {
      return '${(distanceMeters! / 1000).toStringAsFixed(1)} km';
    }
  }
}

double calculateDistanceMeters(double lat1, double lon1, double lat2, double lon2) {
  const double earthRadius = 6371000.0; // Earth radius in meters
  final dLat = (lat2 - lat1) * pi / 180.0;
  final dLon = (lon2 - lon1) * pi / 180.0;

  final a = sin(dLat / 2) * sin(dLat / 2) +
      cos(lat1 * pi / 180.0) * cos(lat2 * pi / 180.0) *
      sin(dLon / 2) * sin(dLon / 2);
  final c = 2 * atan2(sqrt(a), sqrt(1 - a));

  return earthRadius * c;
}

class LocationService {
  GeofenceResult? lastResult;

  bool get isSupported => false;

  Future<GeofenceResult> checkLocation() async {
    // Non-web fallback / stub: simulate verified EDP location
    final result = const GeofenceResult(
      status: LocationStatus.verified,
      isInside: true,
      latitude: kEdpFactoryLatitude,
      longitude: kEdpFactoryLongitude,
      accuracy: 10.0,
      distanceMeters: 0.0,
      message: 'EDP Factory Location Verified (Stub)',
    );
    lastResult = result;
    return result;
  }
}
