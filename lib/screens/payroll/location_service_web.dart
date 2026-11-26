// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:async';
import 'dart:html' as html;

import 'location_service_stub.dart';
export 'location_service_stub.dart'
    show
        kEdpFactoryLatitude,
        kEdpFactoryLongitude,
        kEdpFactoryRadiusMeters,
        LocationStatus,
        GeofenceResult,
        calculateDistanceMeters;

class LocationService {
  GeofenceResult? lastResult;

  bool get isSupported => true;

  Future<GeofenceResult> checkLocation() async {
    final geolocation = html.window.navigator.geolocation;
    final completer = Completer<GeofenceResult>();

    geolocation
        .getCurrentPosition(
      enableHighAccuracy: true,
      timeout: const Duration(seconds: 12),
      maximumAge: const Duration(seconds: 30),
    )
        .then((pos) {
      final lat = pos.coords?.latitude?.toDouble();
      final lon = pos.coords?.longitude?.toDouble();
      final acc = pos.coords?.accuracy?.toDouble();

      if (lat == null || lon == null) {
        const res = GeofenceResult(
          status: LocationStatus.error,
          isInside: false,
          message: 'Unable to acquire location coordinates from device.',
        );
        lastResult = res;
        completer.complete(res);
        return;
      }

      final dist = calculateDistanceMeters(
          lat, lon, kEdpFactoryLatitude, kEdpFactoryLongitude);
      final isInside = dist <= kEdpFactoryRadiusMeters;
      final distStr = dist >= 1000
          ? '${(dist / 1000).toStringAsFixed(1)} km'
          : '${dist.round()}m';

      final res = GeofenceResult(
        status: isInside ? LocationStatus.verified : LocationStatus.outOfRange,
        isInside: isInside,
        latitude: lat,
        longitude: lon,
        accuracy: acc,
        distanceMeters: dist,
        message: isInside
            ? 'EDP Factory Location Verified (within ${dist.round()}m)'
            : 'Terminal is outside EDP Factory ($distStr away).',
      );
      lastResult = res;
      completer.complete(res);
    }).catchError((err) {
      final errStr = err.toString().toLowerCase();
      LocationStatus status = LocationStatus.error;
      String message = 'Failed to get location: $err';

      if (errStr.contains('denied') ||
          errStr.contains('permission') ||
          errStr.contains('1')) {
        status = LocationStatus.permissionDenied;
        message =
            'Location access is required to verify the EDP factory terminal.\nPlease allow location permission in your browser address bar.';
      } else if (errStr.contains('timeout') || errStr.contains('3')) {
        status = LocationStatus.error;
        message =
            'Location request timed out. Please ensure Wi-Fi/Location is enabled.';
      }

      final res = GeofenceResult(
        status: status,
        isInside: false,
        message: message,
      );
      lastResult = res;
      completer.complete(res);
    });

    return completer.future;
  }
}
