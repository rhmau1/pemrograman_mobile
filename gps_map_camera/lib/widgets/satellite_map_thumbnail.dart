import 'dart:typed_data';

import 'package:flutter/material.dart';

/// Pure-Flutter square satellite map thumbnail with a red location pin.
///
/// Uses decoded image bytes (never a PlatformView) so `RepaintBoundary`
/// always captures it crisply in the final watermarked photo.
class SatelliteMapThumbnail extends StatelessWidget {
  const SatelliteMapThumbnail({
    super.key,
    required this.size,
    this.mapBytes,
    this.attribution = '',
    this.isLoading = false,
    this.isOffline = false,
    this.hasCoordinates = false,
    this.compact = false,
  });

  final double size;
  final Uint8List? mapBytes;
  final String attribution;
  final bool isLoading;
  final bool isOffline;
  final bool hasCoordinates;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final radius = (size * 0.045).clamp(2.5, 6.0);
    final pinSize = (size * 0.34).clamp(20.0, 44.0);

    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: const Color(0xFF1B242B),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.22),
            width: 0.8,
          ),
          borderRadius: BorderRadius.circular(radius),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (mapBytes != null)
              Image.memory(
                mapBytes!,
                fit: BoxFit.cover,
                gaplessPlayback: true,
                filterQuality: FilterQuality.high,
              )
            else
              _OfflineGridPlaceholder(
                isOffline: isOffline,
                isLoading: isLoading && hasCoordinates,
                compact: compact,
              ),

            // Subtle vignette so the pin and attribution pop nicely.
            if (mapBytes != null)
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.transparent,
                      Colors.black.withValues(alpha: 0.36),
                    ],
                    stops: const [0.62, 1.0],
                  ),
                ),
              ),

            // Subtle directional accuracy cone behind the red pin (matches reference).
            if (mapBytes != null || hasCoordinates)
              Center(
                child: CustomPaint(
                  size: Size(size * 0.55, size * 0.55),
                  painter: _AccuracyGlowPainter(),
                ),
              ),

            // Red location pin centered on the coordinate point.
            if (mapBytes != null || hasCoordinates)
              Center(
                child: Transform.translate(
                  offset: Offset(0, -pinSize * 0.38),
                  child: _RedMapPin(size: pinSize),
                ),
              ),

            // Bottom attribution pill (like "Google" logo in reference PDF).
            if (mapBytes != null && attribution.isNotEmpty)
              Positioned(
                left: 3,
                right: 3,
                bottom: size * 0.035,
                child: Text(
                  attribution,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: (size * 0.145).clamp(8.0, 18.0),
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.2,
                    height: 1.0,
                    shadows: const [
                      Shadow(
                        color: Colors.black,
                        blurRadius: 4,
                      ),
                      Shadow(
                        color: Colors.black87,
                        blurRadius: 2,
                      ),
                    ],
                  ),
                ),
              ),

            // Offline badge in corner when showing placeholder with GPS coordinates.
            if (mapBytes == null && isOffline)
              Positioned(
                left: 4,
                right: 4,
                bottom: 4,
                child: Text(
                  'OFFLINE',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: const Color(0xFFFFB74D),
                    fontSize: (size * 0.105).clamp(7.5, 12.0),
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.7,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _OfflineGridPlaceholder extends StatelessWidget {
  const _OfflineGridPlaceholder({
    required this.isOffline,
    required this.isLoading,
    required this.compact,
  });

  final bool isOffline;
  final bool isLoading;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _MapGridPainter(),
      child: Center(
        child: isLoading && !isOffline
            ? SizedBox(
                width: compact ? 16 : 22,
                height: compact ? 16 : 22,
                child: const CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white70,
                ),
              )
            : null,
      ),
    );
  }
}

class _MapGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final bg = Paint()..color = const Color(0xFF1F2B34);
    canvas.drawRect(Offset.zero & size, bg);

    final grid = Paint()
      ..color = Colors.white.withValues(alpha: 0.08)
      ..strokeWidth = 1;

    final step = size.width / 5;
    for (var i = 1; i < 5; i++) {
      final pos = step * i;
      canvas.drawLine(Offset(pos, 0), Offset(pos, size.height), grid);
      canvas.drawLine(Offset(0, pos), Offset(size.width, pos), grid);
    }

    final diag = Paint()
      ..color = const Color(0xFF4FC3F7).withValues(alpha: 0.14)
      ..strokeWidth = 2.0;
    canvas.drawLine(
      Offset(0, size.height * 0.72),
      Offset(size.width, size.height * 0.25),
      diag,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _AccuracyGlowPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final halo = Paint()
      ..color = const Color(0xFF2979FF).withValues(alpha: 0.28);
    canvas.drawCircle(center, size.width * 0.28, halo);

    final dot = Paint()
      ..color = const Color(0xFF448AFF).withValues(alpha: 0.72);
    canvas.drawCircle(center, size.width * 0.09, dot);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _RedMapPin extends StatelessWidget {
  const _RedMapPin({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(size * 0.76, size),
      painter: _RedMapPinPainter(),
    );
  }
}

class _RedMapPinPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final shadow = Paint()
      ..color = Colors.black.withValues(alpha: 0.45)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.2);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w / 2, h * 0.94),
        width: w * 0.46,
        height: h * 0.12,
      ),
      shadow,
    );

    final pinPath = Path()
      ..moveTo(w * 0.5, h * 0.95)
      ..cubicTo(w * 0.5, h * 0.95, w * 0.08, h * 0.57, w * 0.08, h * 0.36)
      ..arcToPoint(
        Offset(w * 0.92, h * 0.36),
        radius: Radius.circular(w * 0.42),
        clockwise: true,
      )
      ..cubicTo(w * 0.92, h * 0.57, w * 0.5, h * 0.95, w * 0.5, h * 0.95)
      ..close();

    final fill = Paint()..color = const Color(0xFFE53935);
    canvas.drawPath(pinPath, fill);

    final outline = Paint()
      ..color = const Color(0xFFB71C1C)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    canvas.drawPath(pinPath, outline);

    final innerDot = Paint()..color = const Color(0xFF7F0000);
    canvas.drawCircle(Offset(w * 0.5, h * 0.36), w * 0.16, innerDot);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
