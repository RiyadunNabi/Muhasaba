import 'package:geolocator/geolocator.dart';
import 'package:life_tracker/core/errors/failure.dart';
import 'package:life_tracker/features/prayer/domain/location_service.dart';

/// Android/device implementation of [LocationService] using `geolocator`.
class GeolocatorLocationService implements LocationService {
  const GeolocatorLocationService();

  @override
  Future<GeoCoordinates> getCurrentCoordinates() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      throw const ValidationFailure(
        'Location services are turned off. Enable GPS or pick a city below.',
      );
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied) {
      throw const ValidationFailure(
        'Location permission denied. Pick a city or enter coordinates manually.',
      );
    }
    if (permission == LocationPermission.deniedForever) {
      throw const ValidationFailure(
        'Location permission is permanently denied in system settings. '
        'Pick a city or enter coordinates manually.',
      );
    }

    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.low,
          timeLimit: Duration(seconds: 15),
        ),
      );
      return GeoCoordinates(latitude: pos.latitude, longitude: pos.longitude);
    } catch (e) {
      // Fallback to cached last known position if fresh fix times out indoors.
      final last = await Geolocator.getLastKnownPosition();
      if (last != null) {
        return GeoCoordinates(
          latitude: last.latitude,
          longitude: last.longitude,
        );
      }
      throw ValidationFailure(
        'Could not get GPS fix. Try picking a city preset below.',
        cause: e,
      );
    }
  }
}
