import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';

/// 3D-looking arrow widget pointing in the given direction
class DirectionArrow extends StatelessWidget {
  const DirectionArrow({
    super.key,
    required this.bearing,
    this.size = 80,
  });

  /// Bearing in degrees (0 = North, 90 = East, 180 = South, 270 = West)
  final double bearing;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Transform.rotate(
      angle: bearing * math.pi / 180,
      child: CustomPaint(
        size: Size(size, size),
        painter: _ArrowPainter(),
      ),
    );
  }
}

/// Custom painter for 3D arrow shape
class _ArrowPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    // Draw 3D arrow pointing upward using ui.Path
    final centerX = size.width / 2;
    final bottomY = size.height * 0.85;
    final topY = size.height * 0.15;
    final arrowWidth = size.width * 0.5;
    final arrowPointWidth = size.width * 0.25;

    // Main arrow body
    final path = ui.Path()
      ..moveTo(centerX - arrowWidth / 2, bottomY)
      ..lineTo(centerX + arrowWidth / 2, bottomY)
      ..lineTo(centerX + arrowWidth / 2, topY + size.height * 0.2)
      ..lineTo(centerX + arrowPointWidth, topY + size.height * 0.2)
      ..lineTo(centerX, topY)
      ..lineTo(centerX - arrowPointWidth, topY + size.height * 0.2)
      ..lineTo(centerX - arrowWidth / 2, topY + size.height * 0.2)
      ..close();

    // Fill with gradient effect
    canvas.drawPath(
      path,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: 0.4),
            Colors.white.withValues(alpha: 0.1),
          ],
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height)),
    );

    // Draw outline
    canvas.drawPath(
      path,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );

    // Draw 3D side effect
    // final sidePath = ui.Path()
    //   ..moveTo(centerX + arrowWidth / 2, bottomY)
    //   ..lineTo(centerX + arrowWidth / 2 + 8, bottomY + 6)
    //   ..lineTo(centerX + arrowWidth / 2 + 8, topY + size.height * 0.2 + 6)
    //   ..lineTo(centerX + arrowWidth / 2, topY + size.height * 0.2)
    //   ..close();
    // canvas.drawPath(
    //   sidePath,
    //   Paint()..color = Colors.blue.shade900.withValues(alpha: 0.5),
    // );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
