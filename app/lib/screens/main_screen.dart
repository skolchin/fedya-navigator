import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../location_utils.dart';
import 'choose_target_screen.dart';

class MainScreen extends StatefulWidget {
  const MainScreen({
    super.key,
    required this.routePoints,
    required this.targetLocation,
    required this.startLocation,
  });

  final List<LatLng> routePoints;
  final LatLng targetLocation;
  final LatLng startLocation;

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  _MainScreenState() : _currentLocation = LocationService.defaultLocation;

  String _currentMode = 'Path';
  LatLng _currentLocation;
  int _currentWaypointIndex = 0;
  Timer? _locationTimer;
  bool _destinationReached = false;

  @override
  void initState() {
    super.initState();
    _currentLocation = widget.startLocation;
    _startLocationSimulation();
  }

  @override
  void dispose() {
    _locationTimer?.cancel();
    super.dispose();
  }

  void _startLocationSimulation() {
    const double walkingSpeedMps = 10000 / 3600; // meters per second
    const int tickIntervalMs = 500;
    const double distancePerTick = walkingSpeedMps * tickIntervalMs / 1000;

    _locationTimer = Timer.periodic(
      const Duration(milliseconds: tickIntervalMs),
      (_) {
        if (_destinationReached) return;

        if (_currentWaypointIndex >= widget.routePoints.length - 1) {
          _destinationReached = true;
          _showDestinationReachedDialog();
          return;
        }

        // Find the next waypoint that is farther than distancePerTick
        LatLng targetPoint = widget.routePoints[_currentWaypointIndex + 1];
        double distToWaypoint = LocationService.calculateDistance(_currentLocation, targetPoint);
        
        // Skip waypoints that are within our movement distance
        while (distToWaypoint < distancePerTick && _currentWaypointIndex < widget.routePoints.length - 2) {
          _currentWaypointIndex++;
          targetPoint = widget.routePoints[_currentWaypointIndex + 1];
          distToWaypoint = LocationService.calculateDistance(_currentLocation, targetPoint);
        }

        // Check if we're close enough to final destination
        if (distToWaypoint < distancePerTick) {
          _destinationReached = true;
          _currentLocation = widget.routePoints.last;
          _showDestinationReachedDialog();
          setState(() {});
          return;
        }

        // Calculate progress ratio (how far we move along the vector to target)
        final progress = distancePerTick / distToWaypoint;
        
        // Interpolate position toward target waypoint
        final newLat = _currentLocation.latitude + 
            (targetPoint.latitude - _currentLocation.latitude) * progress;
        final newLng = _currentLocation.longitude + 
            (targetPoint.longitude - _currentLocation.longitude) * progress;
        
        setState(() {
          _currentLocation = LatLng(newLat, newLng);
        });
      },
    );
  }

  void _showDestinationReachedDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.check_circle, color: Colors.green, size: 32),
            SizedBox(width: 12),
            Text('Destination Reached!'),
          ],
        ),
        content: const Text(
          'Congratulations! You have reached your destination.',
          style: TextStyle(fontSize: 16),
        ),
        actions: [
          ElevatedButton(
            onPressed: () {
              Navigator.of(context).pop();
              _goToChooseTarget();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF4CAF50),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  void _goToChooseTarget() {
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (context) => const ChooseTargetScreen()),
      (route) => false,
    );
  }

  Future<bool?> _showCancelDialog() async {
    return showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cancel Navigation?'),
        content: const Text('Are you sure you want to stop navigation?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Continue'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Cancel', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }

  void _cancelNavigation() {
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (context) => const ChooseTargetScreen()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) {
          final dialogResult = await _showCancelDialog();
          if (dialogResult ?? false) {
            _cancelNavigation();
          }
        }
      },
      child: Scaffold(
        body: Stack(
          children: [
            FlutterMap(
              options: MapOptions(
                initialCenter: _currentLocation,
                initialZoom: 17.0,
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'FedyaNavigator/1.0',
                ),
                PolylineLayer(
                  polylines: [
                    Polyline(
                      points: widget.routePoints,
                      strokeWidth: 5,
                      color: Colors.blue.withValues(alpha: 0.7),
                    ),
                  ],
                ),
                MarkerLayer(
                  markers: [
                    Marker(
                      point: widget.targetLocation,
                      width: 40,
                      height: 40,
                      child: Container(
                        decoration: BoxDecoration(
                          color: Colors.red,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 3),
                        ),
                        child: const Icon(Icons.flag, color: Colors.white, size: 28),
                      ),
                    ),
                  ],
                ),
                MarkerLayer(
                  markers: [
                    Marker(
                      point: _currentLocation,
                      width: 40,
                      height: 40,
                      child: Container(
                        decoration: BoxDecoration(
                          color: Colors.green,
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
                          Icons.navigation,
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
              left: 0,
              right: 0,
              child: Center(
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(25),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.2),
                        blurRadius: 10,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _buildModeButton('Path', Icons.route),
                      _buildModeButton('Video', Icons.videocam),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              top: 50,
              right: 16,
              child: SafeArea(
                child: FloatingActionButton.small(
                  onPressed: _destinationReached
                      ? _goToChooseTarget
                      : () async {
                          final result = await _showCancelDialog();
                          if (result ?? false) {
                            _cancelNavigation();
                          }
                        },
                  backgroundColor: Colors.white,
                  child: const Icon(Icons.close, color: Colors.red),
                ),
              ),
            ),
            Positioned(
              bottom: 100,
              left: 16,
              right: 16,
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.95),
                  borderRadius: BorderRadius.circular(15),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.1),
                      blurRadius: 10,
                      spreadRadius: 2,
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Navigating to destination',
                      style: TextStyle(
                        fontSize: 14,
                        color: Colors.grey[600],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${LocationService.calculateDistance(_currentLocation, widget.targetLocation).toStringAsFixed(0)}m remaining',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Waypoint $_currentWaypointIndex / ${widget.routePoints.length - 1}',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey[600],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildModeButton(String mode, IconData icon) {
    final isSelected = _currentMode == mode;
    return GestureDetector(
      onTap: () {
        if (mode == 'Video') {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Video mode coming soon!'),
            ),
          );
        } else {
          setState(() => _currentMode = mode);
        }
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF667eea) : Colors.transparent,
          borderRadius: BorderRadius.circular(25),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              color: isSelected ? Colors.white : Colors.grey[600],
              size: 20,
            ),
            const SizedBox(width: 8),
            Text(
              mode,
              style: TextStyle(
                color: isSelected ? Colors.white : Colors.grey[600],
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
