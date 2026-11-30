/// Geographic coordinates returned by [LocationService].
class GeoCoordinates {
  const GeoCoordinates({required this.latitude, required this.longitude});

  final double latitude;
  final double longitude;
}

/// Pure domain contract for fetching the user's device location.
abstract interface class LocationService {
  Future<GeoCoordinates> getCurrentCoordinates();
}
