import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../models/geo_location_data.dart';
import '../utils/date_time_formatter.dart';
import 'satellite_map_thumbnail.dart';

/// Watermark overlay matching the visual anatomy of `rumah tampak depan.pdf`:
/// - Left: Square satellite map thumbnail with red location pin.
/// - Right: Dark semi-transparent rounded card with top-right app badge tab,
///   bold region header + country flag emoji, full street address,
///   6-decimal coordinates, timestamp + GMT offset, and customizable Note line.
class WatermarkOverlay extends StatelessWidget {
  const WatermarkOverlay({
    super.key,
    required this.location,
    required this.dateTime,
    required this.note,
    this.mapBytes,
    this.mapAttribution = '',
    this.isMapLoading = false,
    this.isMapOffline = false,
    this.onTapNote,
    this.onTapAddress,
    this.appLabel = 'GPS Map Camera',
    this.scale = 1.0,
  });

  final GeoLocationData location;
  final DateTime dateTime;
  final String note;
  final Uint8List? mapBytes;
  final String mapAttribution;
  final bool isMapLoading;
  final bool isMapOffline;
  final VoidCallback? onTapNote;
  final VoidCallback? onTapAddress;
  final String appLabel;

  /// Optional uniform scale multiplier (e.g., for larger captured photos).
  final double scale;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : 360.0;
        // Scale typography smoothly to match the reference proportions across widths.
        final factor = (availableWidth / 390.0).clamp(0.72, 1.8) * scale;
        final mapSize = (92.0 * factor).clamp(68.0, 180.0);
        final gap = (8.0 * factor).clamp(5.0, 16.0);
        final cardPaddingH = (10.0 * factor).clamp(7.0, 18.0);
        final cardPaddingV = (7.5 * factor).clamp(5.0, 14.0);
        final cornerRadius = (6.0 * factor).clamp(4.0, 12.0);
        final headerFontSize = (12.8 * factor).clamp(10.0, 23.0);
        final bodyFontSize = (9.2 * factor).clamp(7.4, 16.5);
        final badgeFontSize = (8.5 * factor).clamp(7.0, 14.0);
        final badgeIconSize = (12.0 * factor).clamp(10.0, 20.0);

        final bgColor = Colors.black.withValues(alpha: 0.60);
        final formattedTime = WatermarkDateFormatter.format(dateTime);
        final flag = location.displayFlag;

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // App badge tab flush to the top-right edge of the info card.
            Align(
              alignment: Alignment.centerRight,
              child: Container(
                padding: EdgeInsets.symmetric(
                  horizontal: 6.5 * factor,
                  vertical: 2.8 * factor,
                ),
                decoration: BoxDecoration(
                  color: bgColor,
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(cornerRadius * 0.8),
                    topRight: Radius.circular(cornerRadius * 0.8),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _MiniAppBadgeIcon(size: badgeIconSize),
                    SizedBox(width: 4 * factor),
                    Text(
                      appLabel,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.96),
                        fontSize: badgeFontSize,
                        fontWeight: FontWeight.w500,
                        letterSpacing: 0.1,
                        height: 1.05,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Main row: satellite map thumbnail (left) + metadata card (right).
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  SatelliteMapThumbnail(
                    size: mapSize,
                    mapBytes: mapBytes,
                    attribution: mapAttribution,
                    isLoading: isMapLoading,
                    isOffline: isMapOffline || location.isOffline,
                    hasCoordinates: location.hasCoordinates,
                    compact: factor < 0.85,
                  ),
                  SizedBox(width: gap),
                  Expanded(
                    child: Container(
                      constraints: BoxConstraints(minHeight: mapSize),
                      padding: EdgeInsets.symmetric(
                        horizontal: cardPaddingH,
                        vertical: cardPaddingV,
                      ),
                      decoration: BoxDecoration(
                        color: bgColor,
                        borderRadius: BorderRadius.only(
                          topLeft: Radius.circular(cornerRadius),
                          bottomLeft: Radius.circular(cornerRadius),
                          bottomRight: Radius.circular(cornerRadius),
                        ),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Line 1: Header Wilayah + Bendera
                          Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(text: location.displayHeader),
                                if (flag.isNotEmpty) ...[
                                  const TextSpan(text: ' '),
                                  TextSpan(text: flag),
                                ],
                              ],
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: headerFontSize,
                              fontWeight: FontWeight.w600,
                              height: 1.18,
                              letterSpacing: -0.1,
                            ),
                          ),
                          SizedBox(height: 2.5 * factor),

                          // Lines 2+: Alamat Lengkap (wilayah administratif terkunci; tap untuk lengkapi gang/nomor rumah)
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: onTapAddress,
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Text(
                                    location.displayFullAddress,
                                    softWrap: true,
                                    style: TextStyle(
                                      color: Colors.white.withValues(
                                        alpha: 0.94,
                                      ),
                                      fontSize: bodyFontSize,
                                      fontWeight: FontWeight.w400,
                                      height: 1.22,
                                    ),
                                  ),
                                ),
                                if (onTapAddress != null) ...[
                                  const SizedBox(width: 4),
                                  Padding(
                                    padding: const EdgeInsets.only(top: 1.5),
                                    child: Icon(
                                      Icons.edit_rounded,
                                      size: bodyFontSize * 1.1,
                                      color: Colors.white60,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          SizedBox(height: 2.5 * factor),

                          // Line 4: Koordinat Desimal 6 Digit
                          Text(
                            location.formattedCoordinates,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.96),
                              fontSize: bodyFontSize,
                              fontWeight: FontWeight.w400,
                              height: 1.22,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),

                          // Line 5: Tanggal, Waktu & Offset GMT
                          Text(
                            formattedTime,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.96),
                              fontSize: bodyFontSize,
                              fontWeight: FontWeight.w400,
                              height: 1.22,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),

                          // Line 6: Catatan / Note (tappable on live preview)
                          _NoteRow(
                            note: note,
                            fontSize: bodyFontSize,
                            onTap: onTapNote,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _NoteRow extends StatelessWidget {
  const _NoteRow({
    required this.note,
    required this.fontSize,
    this.onTap,
  });

  final String note;
  final double fontSize;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final content = Row(
      children: [
        Expanded(
          child: Text(
            'Note : $note',
            softWrap: true,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.94),
              fontSize: fontSize,
              fontWeight: FontWeight.w400,
              height: 1.22,
            ),
          ),
        ),
        if (onTap != null) ...[
          const SizedBox(width: 4),
          Icon(
            Icons.edit_rounded,
            size: fontSize * 1.15,
            color: Colors.white70,
          ),
        ],
      ],
    );

    if (onTap == null) return content;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.only(top: 1.5),
        child: content,
      ),
    );
  }
}

class _MiniAppBadgeIcon extends StatelessWidget {
  const _MiniAppBadgeIcon({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF42A5F5),
            Color(0xFF26A69A),
          ],
        ),
        borderRadius: BorderRadius.circular(size * 0.24),
      ),
      child: Icon(
        Icons.location_on_rounded,
        size: size * 0.78,
        color: Colors.white,
      ),
    );
  }
}
