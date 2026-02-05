import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

/// Custom HTTP client that adds proper User-Agent header for OSM compliance
class OsmHttpClient extends http.BaseClient {
  final _inner = http.Client();

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    // Add User-Agent as required by OSM tile usage policy
    request.headers['User-Agent'] = 'FedyaNavigator/1.0 (Android; skolchin@gmail.com)';
    return _inner.send(request);
  }
}

/// Global HTTP client with proper User-Agent
final OsmHttpClient osmHttpClient = OsmHttpClient();

/// Service class for location and routing operations
class LocationService {
  /// Default location (Moscow, Russia) used as fallback
  static const defaultLocation = LatLng(55.722654, 37.569315);

  /// Determines if location services are enabled on the device
  static Future<bool> isLocationServiceEnabled() {
    return Geolocator.isLocationServiceEnabled();
  }

  /// Checks if location permission is granted
  static Future<LocationPermission> checkPermission() {
    return Geolocator.checkPermission();
  }

  /// Requests location permission from the user
  static Future<LocationPermission> requestPermission() {
    return Geolocator.requestPermission();
  }

  /// Gets the current GPS location with automatic fallback to default
  /// if GPS is unavailable or times out
  static Future<LatLng> getCurrentLocation({
    Duration timeout = const Duration(seconds: 10),
  }) async {
    try {
      // Check if location services are enabled
      final serviceEnabled = await isLocationServiceEnabled();
      if (!serviceEnabled) {
        return defaultLocation;
      }

      // Check and request permission if needed
      var permission = await checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await requestPermission();
      }

      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return defaultLocation;
      }

      // Get current position with timeout
      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: timeout,
      );

      return LatLng(position.latitude, position.longitude);
    } catch (e) {
      // Any error (timeout, permission denied, etc.) falls back to default
      return defaultLocation;
    }
  }

  /// Streams real-time location updates for navigation
  /// Useful for real-time routing scenarios
  static Stream<LatLng> streamLocation() async* {
    try {
      // Check permissions first
      var permission = await checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await requestPermission();
      }

      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        // Yield default location and return if no permission
        yield defaultLocation;
        return;
      }

      const locationSettings = LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 10, // Update every 10 meters
      );

      await for (final position in Geolocator.getPositionStream(
        locationSettings: locationSettings,
      )) {
        yield LatLng(position.latitude, position.longitude);
      }
    } catch (e) {
      // On any error, yield default location
      yield defaultLocation;
    }
  }

  /// Fetches walking route from OSRM public API
  /// Uses the free public OSRM server at router.project-osrm.org
  static Future<List<LatLng>> fetchWalkingRoute({
    required LatLng start,
    required LatLng end,
  }) async {
    // OSRM API endpoint for walking routes
    final coordinates = '${start.longitude},${start.latitude};${end.longitude},${end.latitude}';
    final url = Uri.parse(
      'https://router.project-osrm.org/route/v1/foot/$coordinates?overview=full&geometries=geojson',
    );

    // Use custom HTTP client with User-Agent
    final response = await osmHttpClient.get(url);

    if (response.statusCode != 200) {
      throw Exception('Failed to fetch route: HTTP ${response.statusCode}');
    }

    final data = json.decode(response.body);

    // Check for OSRM error response
    if (data['code'] != 'Ok') {
      throw Exception(data['message'] ?? 'Routing failed');
    }

    // Extract route geometry from OSRM response
    final route = data['routes'][0];
    final geometry = route['geometry']['coordinates'] as List;

    // Convert GeoJSON coordinates to LatLng
    final points = <LatLng>[];
    for (final coord in geometry) {
      // GeoJSON uses [longitude, latitude] order
      points.add(LatLng(coord[1] as double, coord[0] as double));
    }

    return points;
  }

  /// Calculates distance between two points in meters using Haversine formula
  static double calculateDistance(LatLng from, LatLng to) {
    const earthRadius = 6371000; // meters
    final dLat = _toRadians(to.latitude - from.latitude);
    final dLon = _toRadians(to.longitude - from.longitude);
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_toRadians(from.latitude)) *
            math.cos(_toRadians(to.latitude)) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return earthRadius * c;
  }

  static double _toRadians(double degree) {
    return degree * math.pi / 180;
  }
}
