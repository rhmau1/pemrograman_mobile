import 'dart:async';

import 'package:geolocator/geolocator.dart';

import '../models/geo_location_data.dart';

class LocationService {
  StreamSubscription<Position>? _positionSub;
  StreamSubscription<ServiceStatus>? _serviceStatusSub;

  /// Checks whether location service is enabled and requests runtime permission.
  Future<LocationAccessState> ensureAccess() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      return LocationAccessState.serviceDisabled;
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }

    return switch (permission) {
      LocationPermission.always ||
      LocationPermission.whileInUse => LocationAccessState.ready,
      LocationPermission.denied => LocationAccessState.permissionDenied,
      LocationPermission.deniedForever =>
        LocationAccessState.permissionDeniedForever,
      LocationPermission.unableToDetermine => LocationAccessState.error,
    };
  }

  /// Gets the quickest cached position for immediate display.
  Future<Position?> getLastKnownPosition() async {
    try {
      return await Geolocator.getLastKnownPosition();
    } catch (_) {
      return null;
    }
  }

  /// Requests a fresh high-accuracy GPS fix.
  Future<Position?> getCurrentFreshPosition() async {
    try {
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.best,
          timeLimit: Duration(seconds: 15),
        ),
      );
    } catch (_) {
      return null;
    }
  }

  /// Gets the quickest available position (last known first, then fresh fix).
  Future<Position?> getInitialPosition() async {
    final lastKnown = await getLastKnownPosition();
    if (lastKnown != null) {
      return lastKnown;
    }
    return getCurrentFreshPosition();
  }

  Stream<Position> watchPosition() {
    return Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.best,
        distanceFilter: 2,
      ),
    );
  }

  Stream<ServiceStatus> watchServiceStatus() {
    return Geolocator.getServiceStatusStream();
  }

  double distanceMeters(
    double startLat,
    double startLng,
    double endLat,
    double endLng,
  ) {
    return Geolocator.distanceBetween(startLat, startLng, endLat, endLng);
  }

  Future<bool> openLocationSettings() => Geolocator.openLocationSettings();

  Future<bool> openAppSettings() => Geolocator.openAppSettings();

  Future<void> dispose() async {
    await _positionSub?.cancel();
    await _serviceStatusSub?.cancel();
    _positionSub = null;
    _serviceStatusSub = null;
  }
}
