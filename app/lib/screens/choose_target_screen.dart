import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:http/http.dart' as http;
import 'main_screen.dart';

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

// Create global HTTP client with proper User-Agent
final OsmHttpClient _httpClient = OsmHttpClient();

class ChooseTargetScreen extends StatefulWidget {
  const ChooseTargetScreen({super.key});

  @override
  State<ChooseTargetScreen> createState() => _ChooseTargetScreenState();
}

class _ChooseTargetScreenState extends State<ChooseTargetScreen> {
  static const LatLng currentLocation = LatLng(55.722654, 37.569315);
  
  LatLng? targetLocation;
  final MapController _mapController = MapController();
  bool _isRouting = false;
  String _errorMessage = '';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: currentLocation,
              initialZoom: 16.0,
              onTap: (tapPosition, point) {
                setState(() {
                  targetLocation = point;
                  _errorMessage = '';
                });
              },
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'FedyaNavigator/1.0',
              ),
              MarkerLayer(
                markers: [
                  Marker(
                    point: currentLocation,
                    width: 40,
                    height: 40,
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.blue,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 3),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.3),
                            blurRadius: 5,
                            spreadRadius: 2,
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.location_on,
                        color: Colors.white,
                        size: 28,
                      ),
                    ),
                  ),
                  if (targetLocation != null)
                    Marker(
                      point: targetLocation!,
                      width: 40,
                      height: 40,
                      child: Container(
                        decoration: BoxDecoration(
                          color: Colors.red,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 3),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.3),
                              blurRadius: 5,
                              spreadRadius: 2,
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.flag,
                          color: Colors.white,
                          size: 28,
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
          Positioned(
            top: 50,
            left: 16,
            child: SafeArea(
              child: FloatingActionButton.small(
                onPressed: () => Navigator.pop(context),
                backgroundColor: Colors.white,
                child: const Icon(Icons.arrow_back),
              ),
            ),
          ),
          Positioned(
            top: 50,
            left: 0,
            right: 0,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.7),
                  borderRadius: BorderRadius.circular(25),
                ),
                child: Text(
                  targetLocation == null
                      ? 'Tap on the map to place target'
                      : 'Target placed!',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
          ),
          if (_errorMessage.isNotEmpty)
            Positioned(
              top: 100,
              left: 16,
              right: 16,
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.red.withValues(alpha: 0.9),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.error, color: Colors.white),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _errorMessage,
                        style: const TextStyle(color: Colors.white),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          Positioned(
            bottom: 30,
            left: 0,
            right: 0,
            child: Center(
              child: SizedBox(
                width: 200,
                height: 56,
                child: ElevatedButton(
                  onPressed: targetLocation == null || _isRouting
                      ? null
                      : _plotRoute,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: targetLocation != null
                        ? const Color(0xFF4CAF50)
                        : Colors.grey,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(28),
                    ),
                    elevation: 4,
                  ),
                  child: _isRouting
                      ? const SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : const Text(
                          'GO!',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _plotRoute() async {
    if (targetLocation == null) return;

    setState(() {
      _isRouting = true;
      _errorMessage = '';
    });

    try {
      // Use OSRM API for real walking routing
      final routePoints = await _fetchWalkingRoute(
        currentLocation,
        targetLocation!,
      );

      if (!mounted) return;

      if (routePoints.isEmpty) {
        setState(() {
          _errorMessage = 'No walking route found. Please try a different destination.';
          _isRouting = false;
        });
        return;
      }

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (context) => MainScreen(
            routePoints: routePoints,
            targetLocation: targetLocation!,
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _errorMessage = 'Error plotting route: $e';
        _isRouting = false;
      });
    }
  }

  /// Fetches walking route from OSRM public API
  /// Uses the free public OSRM server at router.project-osrm.org
  Future<List<LatLng>> _fetchWalkingRoute(
    LatLng start,
    LatLng end,
  ) async {
    // OSRM API endpoint for walking routes
    final coordinates = '${start.longitude},${start.latitude};${end.longitude},${end.latitude}';
    final url = Uri.parse(
      'https://router.project-osrm.org/route/v1/foot/$coordinates?overview=full&geometries=geojson',
    );

    // Use custom HTTP client with User-Agent
    final response = await _httpClient.get(url);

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
}
