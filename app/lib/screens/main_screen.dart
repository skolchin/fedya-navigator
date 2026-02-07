import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:video_player/video_player.dart';
import '../location_utils.dart';
import '../gpx_parser.dart';
import '../arrow_widget.dart';
import 'startup_screen.dart';

class MainScreen extends StatefulWidget {
  /// Normal navigation mode constructor
  const MainScreen({
    super.key,
    required this.routePoints,
    required this.targetLocation,
    required this.startLocation,
  }) : _isDemoMode = false,
        introText = '',
        _trackPoints = null;

  /// Demo mode constructor
  MainScreen.demoMode({
    super.key,
    required List<TrackPoint> trackPoints,
    required this.introText,
  })  : _isDemoMode = true,
        routePoints = trackPoints.map((p) => p.location).toList(),
        targetLocation = trackPoints.last.location,
        startLocation = trackPoints.first.location,
        _trackPoints = trackPoints;

  final bool _isDemoMode;
  final List<LatLng> routePoints;
  final LatLng targetLocation;
  final LatLng startLocation;
  final String introText;
  final List<TrackPoint>? _trackPoints;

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
  bool _showIntroOverlay = true;
  int _currentTrackIndex = 0;
  List<int> _timeDeltas = [];
  double _currentHeading = 0;  // Bearing in degrees toward next point
  List<TrackPoint>? get _trackPoints => widget._trackPoints;
  
  // Video mode
  bool _hasVideoFile = false;
  VideoPlayerController? _videoController;
  Timer? _videoTimer;

  @override
  void initState() {
    super.initState();
    _currentLocation = widget.startLocation;
    
    if (widget._isDemoMode && _trackPoints != null) {
      _timeDeltas = GpxParser.calculateTimeDeltas(_trackPoints!);
      
      // Enable video mode by default for demo
      _hasVideoFile = true;
      _currentMode = 'Video';
      
      // Hide intro after 3 seconds and start demo
      Future.delayed(const Duration(seconds: 3), () {
        if (mounted) {
          setState(() {
            _showIntroOverlay = false;
            // Set initial heading from first track point
            if (_trackPoints!.isNotEmpty) {
              _currentHeading = _trackPoints!.first.bearing;
            }
          });
          
          _startVideoMode();
        }
      });
    } else {
      _startLocationSimulation();
    }
  }

  Future<void> _startVideoMode() async {
    if (_trackPoints == null || _trackPoints!.isEmpty) return;

    try {
      // Use asset for video playback
      _videoController = VideoPlayerController.asset('assets/tracks/demo_5fps.mp4');
      await _videoController!.initialize();
      setState(() {});
      
      // Listen for video completion
      _videoController!.addListener(() {
        if (!_videoController!.value.isPlaying && _videoController!.value.position == _videoController!.value.duration) {
          // Video finished - mark destination as reached
          if (!_destinationReached && mounted) {
            setState(() {
              _destinationReached = true;
              _currentTrackIndex = _trackPoints!.length - 1;
              _currentLocation = _trackPoints!.last.location;
            });
            _showDestinationReachedDialog();
          }
        }
      });
      
      _videoController!.play();
      
      // Poll video position every 200ms
      _videoTimer = Timer.periodic(
        const Duration(milliseconds: 200),
        (_) {
          if (!mounted || _videoController == null) return;
          if (_destinationReached) {
            _videoTimer?.cancel();
            return;
          }
          
          final position = _videoController!.value.position;
          final currentSeconds = position.inMilliseconds / 1000.0;
          
          // Find current track point based on video time
          int newIndex = 0;
          for (int i = 0; i < _trackPoints!.length; i++) {
            if (_trackPoints![i].secondsFromStart <= currentSeconds) {
              newIndex = i;
            } else {
              break;
            }
          }

          if (newIndex >= _trackPoints!.length - 1) {
            // Reached the end - set to last point
            _currentTrackIndex = _trackPoints!.length - 1;
            _currentLocation = _trackPoints!.last.location;
            _destinationReached = true;
            _videoController!.pause();
            _showDestinationReachedDialog();
            return;
          }

          // Update location and heading
          setState(() {
            _currentTrackIndex = newIndex;
            _currentLocation = _trackPoints![newIndex].location;
            
            // Use bearing from track point (stored in <ele>)
            if (newIndex < _trackPoints!.length) {
              _currentHeading = _trackPoints![newIndex].bearing;
            }
          });
          
          debugPrint('Video mode: currentTrackIndex: $_currentTrackIndex, videoPosition: ${position.inSeconds}s');
        },
      );
    } catch (e) {
      // Fall back to path mode if video fails
      _startDemoSimulation();
    }
  }

  void _startDemoSimulation() {
    if (_trackPoints == null || _trackPoints!.isEmpty) return;

    void moveToNextPoint() {
      // Prevent re-entrant calls
      if (_destinationReached) return;

      // Cancel any existing timer
      _locationTimer?.cancel();

      // Check if we've reached the last point (BEFORE incrementing)
      if (_currentTrackIndex >= _trackPoints!.length - 1) {
        _destinationReached = true;
        if (mounted) {
          _showDestinationReachedDialog();
        }
        return;
      }

      // Move to next point
      setState(() {
        _currentTrackIndex = _currentTrackIndex + 1;
        _currentLocation = _trackPoints![_currentTrackIndex].location;
        
        // Use bearing from track point
        _currentHeading = _trackPoints![_currentTrackIndex].bearing;
      });

      // Schedule next move based on time delta
      if (_currentTrackIndex < _timeDeltas.length && _timeDeltas[_currentTrackIndex] > 0) {
        final nextDelay = Duration(milliseconds: _timeDeltas[_currentTrackIndex] * 1000);
        debugPrint('currentTrackIndex: $_currentTrackIndex, nextDelay: $nextDelay');
        _locationTimer = Timer(nextDelay, moveToNextPoint);
      } else if (_currentTrackIndex < _trackPoints!.length - 1) {
        // If delta is 0, move to next point immediately
        moveToNextPoint();
      } else {
        // We've reached the end
        _destinationReached = true;
        if (mounted) {
          _showDestinationReachedDialog();
        }
      }
    }

    // Set initial heading from first track point
    if (_trackPoints!.isNotEmpty) {
      _currentHeading = _trackPoints!.first.bearing;
    }
    
    // Start the sequence
    moveToNextPoint();
  }

  void _startLocationSimulation() {
    debugPrint('Path mode: _startLocationSimulation called');
    const double walkingSpeedMps = 10000 / 3600; // meters per second
    const int tickIntervalMs = 500;
    const double distancePerTick = walkingSpeedMps * tickIntervalMs / 1000;

    // Calculate initial heading toward first waypoint
    if (widget.routePoints.length > 1) {
      _currentHeading = calculateBearing(
        _currentLocation,
        widget.routePoints[1]
      );
    }

    _locationTimer = Timer.periodic(
      const Duration(milliseconds: tickIntervalMs),
      (_) {
        if (_destinationReached) {
          debugPrint('Path mode: destination reached, timer callback returning');
          return;
        }

        debugPrint('Path mode: tick - waypointIndex: $_currentWaypointIndex, currentLocation: $_currentLocation');
        
        if (_currentWaypointIndex >= widget.routePoints.length - 1) {
          _destinationReached = true;
          _showDestinationReachedDialog();
          return;
        }

        LatLng targetPoint = widget.routePoints[_currentWaypointIndex + 1];
        double distToWaypoint = LocationService.calculateDistance(_currentLocation, targetPoint);
        debugPrint('Path mode: targetPoint: $targetPoint, distToWaypoint: $distToWaypoint, distancePerTick: $distancePerTick');
        
        while (distToWaypoint < distancePerTick && _currentWaypointIndex < widget.routePoints.length - 2) {
          _currentWaypointIndex++;
          targetPoint = widget.routePoints[_currentWaypointIndex + 1];
          distToWaypoint = LocationService.calculateDistance(_currentLocation, targetPoint);
          debugPrint('Path mode: skipping to next waypoint: $_currentWaypointIndex');
        }

        if (distToWaypoint < distancePerTick) {
          _destinationReached = true;
          _currentLocation = widget.routePoints.last;
          _showDestinationReachedDialog();
          setState(() {});
          return;
        }

        final progress = distancePerTick / distToWaypoint;
        
        final newLat = _currentLocation.latitude + 
            (targetPoint.latitude - _currentLocation.latitude) * progress;
        final newLng = _currentLocation.longitude + 
            (targetPoint.longitude - _currentLocation.longitude) * progress;
        
        setState(() {
          _currentLocation = LatLng(newLat, newLng);
          debugPrint('Path mode: moved to: $_currentLocation');
          // Update heading toward next waypoint
          if (_currentWaypointIndex < widget.routePoints.length - 1) {
            _currentHeading = calculateBearing(
              _currentLocation,
              widget.routePoints[_currentWaypointIndex + 1]
            );
          }
        });
      },
    );
  }

  void _showDestinationReachedDialog() {
    _videoController?.pause();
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
              _goToStartup();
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

  void _goToStartup() {
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (context) => const StartupScreen()),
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
      MaterialPageRoute(builder: (context) => const StartupScreen()),
      (route) => false,
    );
  }

  @override
  void dispose() {
    _locationTimer?.cancel();
    _videoTimer?.cancel();
    _videoController?.dispose();
    super.dispose();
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
      child: Stack(
        children: [
          Scaffold(
            body: Stack(
              children: [
                // OSM Map - only shown in Path mode
                if (_currentMode == 'Path')
                  _buildMap(),
                
                // Video player - only shown in Video mode
                if (_currentMode == 'Video')
                  _buildVideoPlayer(),
                
                // Close button
                Positioned(
                  top: 50,
                  right: 16,
                  child: SafeArea(
                    child: FloatingActionButton.small(
                      onPressed: _destinationReached
                          ? _goToStartup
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
                
                // 3D Direction arrow at bottom center (with perspective) - moved higher
                if (_currentMode == 'Video' && !_destinationReached)
                  Positioned(
                    bottom: 200,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: Transform(
                        transform: Matrix4.identity()
                          ..setEntry(3, 2, 0.001)
                          ..rotateX(-0.3),
                        alignment: Alignment.bottomCenter,
                        child: DirectionArrow(bearing: _currentHeading),
                      ),
                    ),
                  ),
                
                // Distance banner below arrow - transparent with black text (show in Path mode and Video mode)
                if (!_destinationReached)
                  Positioned(
                    bottom: 160,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.7),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          '${LocationService.calculateDistance(_currentLocation, widget.targetLocation).toStringAsFixed(0)} meters to destination',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: Colors.black,
                          ),
                        ),
                      ),
                    ),
                  ),
                
                // Demo mode banner - left side of screen, red text, rounded
                if (widget._isDemoMode)
                  Positioned(
                    top: 50,
                    left: 16,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.8),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Text(
                        'Demo mode',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: Colors.red,
                        ),
                      ),
                    ),
                  ),
                
                // Mode selector
                Positioned(
                  top: 50,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.9),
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
                          _buildModeButton('Video', Icons.videocam, disabled: !_hasVideoFile),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          // Intro overlay for demo mode
          if (widget._isDemoMode && _showIntroOverlay)
            Positioned(
              top: 200,
              left: 16,
              right: 16,
              child: Center(
                child: Text(
                  widget.introText,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                    shadows: [
                      Shadow(
                        offset: Offset(1, 1),
                        blurRadius: 3,
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildMap() {
    return FlutterMap(
      options: MapOptions(
        initialCenter: _currentLocation,
        initialZoom: 18.0,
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
        // Start marker
        MarkerLayer(
          markers: [
            Marker(
              point: widget.startLocation,
              width: 40,
              height: 40,
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.blue,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 3),
                ),
                child: const Icon(Icons.flag, color: Colors.white, size: 24),
              ),
            ),
          ],
        ),
        // Target/End marker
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
        // Current location marker
        MarkerLayer(
          markers: [
            Marker(
              point: _currentLocation,
              width: 40,
              height: 40,
              child: Transform.rotate(
                angle: _currentHeading * math.pi / 180,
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
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildVideoPlayer() {
    if (_videoController == null || !_videoController!.value.isInitialized) {
      return const ColoredBox(
        color: Colors.black,
        child: Center(
          child: CircularProgressIndicator(color: Colors.white),
        ),
      );
    }

    return SizedBox.expand(
      child: FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(
          width: _videoController!.value.size.width,
          height: _videoController!.value.size.height,
          child: VideoPlayer(_videoController!),
        ),
      ),
    );
  }

  Widget _buildModeButton(String mode, IconData icon, {bool disabled = false}) {
    final isSelected = _currentMode == mode;
    return GestureDetector(
      onTap: () {
        if (disabled) return;
        
        if (mode == 'Video') {
          if (_hasVideoFile) {
            // Switch to video mode - cancel demo timer first
            _locationTimer?.cancel();
            _currentMode = 'Video';
            setState(() {});
            _startVideoMode();
          }
        } else {
          // Switch to path mode - cancel video first
          _videoTimer?.cancel();
          _videoController?.pause();
          _currentMode = 'Path';
          setState(() {});
          _startDemoSimulation();
        }
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        decoration: BoxDecoration(
          color: (isSelected && !disabled) ? const Color(0xFF667eea) : (disabled ? Colors.grey[400] : Colors.transparent),
          borderRadius: BorderRadius.circular(25),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              color: isSelected ? Colors.white : (disabled ? Colors.grey[600] : Colors.grey[600]),
              size: 20,
            ),
            const SizedBox(width: 8),
            Text(
              mode,
              style: TextStyle(
                color: isSelected ? Colors.white : (disabled ? Colors.grey[600] : Colors.grey[600]),
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
