import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../location_utils.dart';
import 'main_screen.dart';

class ChooseTargetScreen extends StatefulWidget {
  const ChooseTargetScreen({super.key});

  @override
  State<ChooseTargetScreen> createState() => _ChooseTargetScreenState();
}

class _ChooseTargetScreenState extends State<ChooseTargetScreen> {
  LatLng _currentLocation = LocationService.defaultLocation;
  LatLng? targetLocation;
  final MapController _mapController = MapController();
  bool _isLoading = true;
  bool _isRouting = false;
  String _errorMessage = '';

  @override
  void initState() {
    super.initState();
    _initializeLocation();
  }

  Future<void> _initializeLocation() async {
    final location = await LocationService.getCurrentLocation();
    if (mounted) {
      setState(() {
        _currentLocation = location;
        _isLoading = false;
      });
      // Move map to current location
      _mapController.move(_currentLocation, 16.0);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: LocationService.defaultLocation,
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
                    point: _currentLocation,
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
          // Loading overlay
          if (_isLoading)
            ColoredBox(
              color: Colors.black.withValues(alpha: 0.5),
              child: const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(color: Colors.white),
                    SizedBox(height: 16),
                    Text(
                      'Getting your location...',
                      style: TextStyle(color: Colors.white, fontSize: 16),
                    ),
                  ],
                ),
              ),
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
                  onPressed: targetLocation == null || _isRouting || _isLoading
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
      final routePoints = await LocationService.fetchWalkingRoute(
        start: _currentLocation,
        end: targetLocation!,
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
            startLocation: _currentLocation,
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
}
