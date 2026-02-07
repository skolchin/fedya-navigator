import 'dart:math' as math;
import 'package:flutter/services.dart';
import 'package:xml/xml.dart';
import 'package:latlong2/latlong.dart';

/// Represents a track point from GPX file
class TrackPoint {
  TrackPoint({
    required this.location,
    required this.secondsFromStart,
    this.bearing = 0,  // Heading in degrees (0-360), stored in <ele> element
  });
  final LatLng location;
  final int secondsFromStart;
  final double bearing;  // Bearing in degrees for arrow direction
}

/// Parses GPX file and returns list of track points
/// Also extracts intro text from a companion file
class GpxParser {
  /// Parse GPX file and return list of track points
  static Future<List<TrackPoint>> parseGpxFile(String gpxPath) async {
    final content = await rootBundle.loadString(gpxPath);
    return parseGpxContent(content);
  }

  /// Parse GPX XML content directly
  static List<TrackPoint> parseGpxContent(String gpxContent) {
    // Remove namespace declarations to simplify parsing
    final cleanedContent = gpxContent.replaceAll(
      RegExp(r'\s+xmlns(:\w+)?="[^"]*"'),
      '',
    );
    
    final document = XmlDocument.parse(cleanedContent);
    final trackPoints = <TrackPoint>[];

    // Find all trkpt elements
    final trkpts = document.findAllElements('trkpt');

    // Parse first point time to calculate relative times
    int? baseSeconds;

    for (final trkpt in trkpts) {
      final lat = double.parse(trkpt.getAttribute('lat')!);
      final lon = double.parse(trkpt.getAttribute('lon')!);
      
      // Extract time and calculate seconds from start
      final timeElement = trkpt.getElement('time');
      int secondsFromStart = 0;
      
      if (timeElement != null) {
        final timeStr = timeElement.innerText.trim();
        if (timeStr.isNotEmpty) {
          final time = DateTime.parse(timeStr);
          final totalSeconds = time.hour * 3600 + time.minute * 60 + time.second;
          
          baseSeconds ??= totalSeconds;
          secondsFromStart = totalSeconds - baseSeconds;
        }
      }

      // Extract bearing from <ele> element (elevation stores bearing in degrees)
      final eleElement = trkpt.getElement('ele');
      double bearing = 0;
      if (eleElement != null) {
        final eleStr = eleElement.innerText.trim();
        if (eleStr.isNotEmpty) {
          bearing = double.parse(eleStr);
        }
      }

      trackPoints.add(TrackPoint(
        location: LatLng(lat, lon),
        secondsFromStart: secondsFromStart,
        bearing: bearing,
      ));
    }

    return trackPoints;
  }

  /// Load intro text from file
  static Future<String> loadIntroText(String introPath) async {
    try {
      return await rootBundle.loadString(introPath);
    } catch (e) {
      return '';
    }
  }

  /// Calculate time deltas between consecutive track points
  static List<int> calculateTimeDeltas(List<TrackPoint> points) {
    final deltas = <int>[];
    for (int i = 0; i < points.length - 1; i++) {
      deltas.add(points[i + 1].secondsFromStart - points[i].secondsFromStart);
    }
    return deltas;
  }
}

/// Calculate bearing (heading) from current location to target location
/// Returns bearing in degrees (0 = North, 90 = East, 180 = South, 270 = West)
double calculateBearing(LatLng from, LatLng to) {
  final lat1 = from.latitude * math.pi / 180;
  final lat2 = to.latitude * math.pi / 180;
  final lonDelta = (to.longitude - from.longitude) * math.pi / 180;

  final x = math.sin(lonDelta) * math.cos(lat2);
  final y = math.cos(lat1) * math.sin(lat2) - math.sin(lat1) * math.cos(lat2) * math.cos(lonDelta);
  
  final bearing = math.atan2(x, y) * 180 / math.pi;
  return (bearing + 360) % 360;  // Normalize to 0-360
}
