import 'package:flutter_test/flutter_test.dart';
import 'package:automated_dashboard/screens/payroll/location_service.dart';

void main() {
  group('EDP Factory Geofence Location Tests', () {
    test('Exact factory coordinates have 0 distance and are inside geofence', () {
      final distance = calculateDistanceMeters(
        kEdpFactoryLatitude,
        kEdpFactoryLongitude,
        kEdpFactoryLatitude,
        kEdpFactoryLongitude,
      );
      expect(distance, closeTo(0.0, 0.001));
      expect(distance <= kEdpFactoryRadiusMeters, isTrue);
    });

    test('Coordinates within 350m radius are recognized as inside factory', () {
      // Small offset ~100m north (1 degree latitude is ~111,000m -> 0.0009 is ~100m)
      final latOffset = kEdpFactoryLatitude + 0.0009;
      final distance = calculateDistanceMeters(
        latOffset,
        kEdpFactoryLongitude,
        kEdpFactoryLatitude,
        kEdpFactoryLongitude,
      );
      expect(distance, lessThan(kEdpFactoryRadiusMeters));
      expect(distance, greaterThan(50.0));
    });

    test('Coordinates outside 350m radius (e.g. remote or home location) are rejected', () {
      // 0.01 deg latitude is ~1.11 km away
      final remoteLat = kEdpFactoryLatitude + 0.01;
      final distance = calculateDistanceMeters(
        remoteLat,
        kEdpFactoryLongitude,
        kEdpFactoryLatitude,
        kEdpFactoryLongitude,
      );
      expect(distance, greaterThan(kEdpFactoryRadiusMeters));
      expect(distance, closeTo(1110.0, 50.0));
    });

    test('Far remote location (e.g. 15 km away) is strictly rejected', () {
      // Remote location: ~13-15 km away
      final dist = calculateDistanceMeters(
        13.0827,
        80.2707,
        kEdpFactoryLatitude,
        kEdpFactoryLongitude,
      );
      expect(dist, greaterThan(10000.0)); // > 10 km
      expect(dist <= kEdpFactoryRadiusMeters, isFalse);
    });

    test('GeofenceResult formats meters and kilometers cleanly', () {
      const resultMeters = GeofenceResult(
        status: LocationStatus.verified,
        isInside: true,
        distanceMeters: 145.4,
        message: 'EDP Factory Verified',
      );
      expect(resultMeters.formattedDistance, '145 m');

      const resultKm = GeofenceResult(
        status: LocationStatus.outOfRange,
        isInside: false,
        distanceMeters: 4500.0,
        message: 'Outside EDP Factory',
      );
      expect(resultKm.formattedDistance, '4.5 km');
    });

    test('LocationService checks location and returns valid GeofenceResult', () async {
      final service = LocationService();
      final res = await service.checkLocation();
      expect(res, isNotNull);
      expect(res.status, anyOf(LocationStatus.verified, LocationStatus.unsupported, LocationStatus.outOfRange));
    });
  });
}
