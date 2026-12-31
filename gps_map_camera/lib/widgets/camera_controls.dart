import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

import '../models/geo_location_data.dart';

class CameraTopBar extends StatelessWidget {
  const CameraTopBar({
    super.key,
    required this.flashMode,
    required this.onToggleFlash,
    required this.locationState,
    required this.locationData,
    required this.onTapGpsStatus,
    required this.onOpenSettings,
    required this.onRefreshLocation,
    this.isRefreshingLocation = false,
    this.showGpsBadge = true,
  });

  final FlashMode flashMode;
  final VoidCallback onToggleFlash;
  final LocationAccessState locationState;
  final GeoLocationData locationData;
  final VoidCallback onTapGpsStatus;
  final VoidCallback onOpenSettings;
  final VoidCallback onRefreshLocation;
  final bool isRefreshingLocation;
  final bool showGpsBadge;

  @override
  Widget build(BuildContext context) {
    final (flashIcon, flashLabel, flashActive) = switch (flashMode) {
      FlashMode.off => (Icons.flash_off_rounded, 'OFF', false),
      FlashMode.auto => (Icons.flash_auto_rounded, 'AUTO', true),
      FlashMode.always => (Icons.flash_on_rounded, 'ON', true),
      FlashMode.torch => (Icons.highlight_rounded, 'TORCH', true),
    };

    return Row(
      children: [
        _GlassIconButton(
          icon: flashIcon,
          tooltip: 'Flash: $flashLabel',
          active: flashActive,
          onTap: onToggleFlash,
          badgeText: flashLabel == 'OFF' ? null : flashLabel,
        ),
        const SizedBox(width: 8),
        if (showGpsBadge)
          Expanded(
            child: Center(
              child: _GpsStatusPill(
                locationState: locationState,
                locationData: locationData,
                isRefreshing: isRefreshingLocation,
                onTap: onTapGpsStatus,
              ),
            ),
          )
        else
          const Spacer(),
        const SizedBox(width: 8),
        _GlassIconButton(
          icon: Icons.my_location_rounded,
          tooltip: 'Perbarui lokasi',
          onTap: onRefreshLocation,
        ),
        const SizedBox(width: 8),
        _GlassIconButton(
          icon: Icons.settings_rounded,
          tooltip: 'Pengaturan',
          onTap: onOpenSettings,
        ),
      ],
    );
  }
}

class _GpsStatusPill extends StatelessWidget {
  const _GpsStatusPill({
    required this.locationState,
    required this.locationData,
    required this.isRefreshing,
    required this.onTap,
  });

  final LocationAccessState locationState;
  final GeoLocationData locationData;
  final bool isRefreshing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (Color dotColor, String label) = switch (locationState) {
      LocationAccessState.serviceDisabled => (
        const Color(0xFFEF4444),
        'GPS Mati',
      ),
      LocationAccessState.permissionDenied ||
      LocationAccessState.permissionDeniedForever => (
        const Color(0xFFF59E0B),
        'Izin Lokasi',
      ),
      LocationAccessState.error => (
        const Color(0xFFEF4444),
        'GPS Error',
      ),
      LocationAccessState.initializing => (
        const Color(0xFF60A5FA),
        'Mencari GPS',
      ),
      LocationAccessState.ready => switch (locationData.accuracyLevel) {
        GpsAccuracyLevel.high => (
          const Color(0xFF22C55E),
          locationData.formattedAccuracy,
        ),
        GpsAccuracyLevel.medium => (
          const Color(0xFFF59E0B),
          locationData.formattedAccuracy,
        ),
        GpsAccuracyLevel.low => (
          const Color(0xFFEF4444),
          locationData.formattedAccuracy,
        ),
        GpsAccuracyLevel.unknown => (
          const Color(0xFF60A5FA),
          locationData.hasCoordinates ? 'GPS Aktif' : 'Mencari GPS',
        ),
      },
    };

    return Material(
      color: Colors.black.withValues(alpha: 0.56),
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.16),
              width: 0.8,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isRefreshing)
                SizedBox(
                  width: 9,
                  height: 9,
                  child: CircularProgressIndicator(
                    strokeWidth: 1.5,
                    color: dotColor,
                  ),
                )
              else
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: dotColor,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: dotColor.withValues(alpha: 0.65),
                        blurRadius: 6,
                      ),
                    ],
                  ),
                ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              if (locationData.isOffline &&
                  locationState == LocationAccessState.ready) ...[
                const SizedBox(width: 6),
                const Icon(
                  Icons.wifi_off_rounded,
                  size: 13,
                  color: Color(0xFFFFB74D),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _GlassIconButton extends StatelessWidget {
  const _GlassIconButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.active = false,
    this.badgeText,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  final String? badgeText;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: active
            ? const Color(0xFFF59E0B).withValues(alpha: 0.25)
            : Colors.black.withValues(alpha: 0.56),
        shape: const CircleBorder(),
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: active
                    ? const Color(0xFFFBBF24)
                    : Colors.white.withValues(alpha: 0.16),
                width: 0.9,
              ),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Icon(
                  icon,
                  size: 20,
                  color: active ? const Color(0xFFFDE68A) : Colors.white,
                ),
                if (badgeText != null)
                  Positioned(
                    bottom: 4,
                    child: Text(
                      badgeText!,
                      style: const TextStyle(
                        color: Color(0xFFFDE68A),
                        fontSize: 6.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class CameraBottomBar extends StatelessWidget {
  const CameraBottomBar({
    super.key,
    required this.isCapturing,
    required this.canSwitchCamera,
    required this.onCapture,
    required this.onSwitchCamera,
    required this.onOpenGallery,
    this.lastPhotoPath,
  });

  final bool isCapturing;
  final bool canSwitchCamera;
  final VoidCallback onCapture;
  final VoidCallback onSwitchCamera;
  final VoidCallback onOpenGallery;
  final String? lastPhotoPath;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Left: Last captured photo / gallery shortcut.
          GestureDetector(
            onTap: onOpenGallery,
            child: Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.35),
                  width: 1.4,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: lastPhotoPath != null && File(lastPhotoPath!).existsSync()
                  ? Image.file(
                      File(lastPhotoPath!),
                      fit: BoxFit.cover,
                    )
                  : const Icon(
                      Icons.photo_library_outlined,
                      color: Colors.white,
                      size: 24,
                    ),
            ),
          ),

          // Center: Main shutter button.
          GestureDetector(
            onTap: isCapturing ? null : onCapture,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              width: 78,
              height: 78,
              padding: const EdgeInsets.all(5),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: Colors.white.withValues(alpha: isCapturing ? 0.5 : 1),
                  width: 3.5,
                ),
              ),
              child: Container(
                decoration: BoxDecoration(
                  color: isCapturing ? Colors.white60 : Colors.white,
                  shape: BoxShape.circle,
                ),
                child: isCapturing
                    ? const Center(
                        child: SizedBox(
                          width: 28,
                          height: 28,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.8,
                            color: Color(0xFF0D1117),
                          ),
                        ),
                      )
                    : null,
              ),
            ),
          ),

          // Right: Switch front/back camera.
          GestureDetector(
            onTap: canSwitchCamera && !isCapturing ? onSwitchCamera : null,
            child: Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.12),
                shape: BoxShape.circle,
                border: Border.all(
                  color: Colors.white.withValues(
                    alpha: canSwitchCamera ? 0.3 : 0.12,
                  ),
                  width: 1.2,
                ),
              ),
              child: Icon(
                Icons.cameraswitch_rounded,
                color: canSwitchCamera ? Colors.white : Colors.white38,
                size: 25,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
