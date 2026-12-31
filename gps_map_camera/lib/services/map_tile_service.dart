import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;

import '../models/camera_settings.dart';

class StaticMapResult {
  const StaticMapResult({
    this.imageBytes,
    required this.attribution,
    this.isOffline = false,
  });

  final Uint8List? imageBytes;
  final String attribution;
  final bool isOffline;
}

/// Composes crisp static map thumbnail bytes from free tile servers
/// (no API key or billing required):
/// - **Satelit**: Esri World Imagery
/// - **Peta Jalan**: OpenStreetMap
/// - **Topografi**: OpenTopoMap
///
/// Renders into pure image bytes (never a PlatformView) so `RepaintBoundary`
/// always captures it cleanly in the final watermarked photo.
class MapTileService {
  MapTileService({http.Client? httpClient})
    : _httpClient = httpClient ?? http.Client();

  final http.Client _httpClient;

  static const int _tileSize = 256;
  static const int _outputSize = 320;
  static const int _defaultZoom = 17;

  Uint8List? _cachedBytes;
  String? _cachedKey;
  String _cachedAttribution = 'Esri';

  void clearCache() {
    _cachedBytes = null;
    _cachedKey = null;
  }

  /// Builds the tile URL for a given map type and slippy-map coordinates.
  String tileUrl(MapTypeMode mapType, int z, int x, int y) {
    return switch (mapType) {
      MapTypeMode.satellite =>
        'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/$z/$y/$x',
      MapTypeMode.roadmap => 'https://tile.openstreetmap.org/$z/$x/$y.png',
      MapTypeMode.terrain => 'https://tile.opentopomap.org/$z/$x/$y.png',
    };
  }

  Future<StaticMapResult> fetchThumbnail({
    required double latitude,
    required double longitude,
    required MapTypeMode mapType,
    int zoom = _defaultZoom,
  }) async {
    // Quantize cache key (~10m grid) to avoid redundant tile downloads.
    final key =
        '${latitude.toStringAsFixed(4)}_${longitude.toStringAsFixed(4)}_${mapType.name}_$zoom';

    if (_cachedKey == key && _cachedBytes != null) {
      return StaticMapResult(
        imageBytes: _cachedBytes,
        attribution: _cachedAttribution,
      );
    }

    try {
      final bytes = await _stitchTiles(
        latitude: latitude,
        longitude: longitude,
        mapType: mapType,
        zoom: zoom,
      );
      if (bytes != null) {
        _cachedKey = key;
        _cachedBytes = bytes;
        _cachedAttribution = switch (mapType) {
          MapTypeMode.satellite => 'Esri',
          MapTypeMode.roadmap => '© OSM',
          MapTypeMode.terrain => '© OpenTopo',
        };
        return StaticMapResult(
          imageBytes: bytes,
          attribution: _cachedAttribution,
        );
      }
    } catch (_) {
      // Fall through to offline placeholder below.
    }

    return const StaticMapResult(
      imageBytes: null,
      attribution: '',
      isOffline: true,
    );
  }

  Future<Uint8List?> _stitchTiles({
    required double latitude,
    required double longitude,
    required MapTypeMode mapType,
    required int zoom,
  }) async {
    final maxTileIndex = (1 << zoom) - 1;
    final worldPixelX = _lonToWorldX(longitude, zoom);
    final worldPixelY = _latToWorldY(latitude, zoom);

    final half = _outputSize / 2.0;
    final topLeftX = worldPixelX - half;
    final topLeftY = worldPixelY - half;
    final bottomRightX = worldPixelX + half;
    final bottomRightY = worldPixelY + half;

    final startTileX = (topLeftX / _tileSize).floor();
    final endTileX = (bottomRightX / _tileSize).floor();
    final startTileY = (topLeftY / _tileSize).floor().clamp(0, maxTileIndex);
    final endTileY = (bottomRightY / _tileSize).floor().clamp(0, maxTileIndex);

    final canvas = img.Image(width: _outputSize, height: _outputSize);
    img.fill(canvas, color: img.ColorRgb8(28, 36, 42));

    var loadedCount = 0;
    final requests = <Future<void>>[];

    for (var tx = startTileX; tx <= endTileX; tx++) {
      for (var ty = startTileY; ty <= endTileY; ty++) {
        final wrappedX = ((tx % (maxTileIndex + 1)) + (maxTileIndex + 1)) %
            (maxTileIndex + 1);
        final url = tileUrl(mapType, zoom, wrappedX, ty);
        final dstX = (tx * _tileSize - topLeftX).round();
        final dstY = (ty * _tileSize - topLeftY).round();

        requests.add(() async {
          try {
            final res = await _httpClient
                .get(
                  Uri.parse(url),
                  headers: const {'User-Agent': 'GPSMapCameraFlutter/1.0'},
                )
                .timeout(const Duration(seconds: 7));
            if (res.statusCode == 200 && res.bodyBytes.isNotEmpty) {
              final tileImg = img.decodeImage(res.bodyBytes);
              if (tileImg != null) {
                img.compositeImage(canvas, tileImg, dstX: dstX, dstY: dstY);
                loadedCount++;
              }
            }
          } catch (_) {
            // Skip individual tile failure.
          }
        }());
      }
    }

    await Future.wait(requests);
    if (loadedCount == 0) return null;

    return Uint8List.fromList(img.encodeJpg(canvas, quality: 90));
  }

  static double _lonToWorldX(double lon, int zoom) {
    final scale = (1 << zoom) * _tileSize;
    return ((lon + 180.0) / 360.0) * scale;
  }

  static double _latToWorldY(double lat, int zoom) {
    final clampedLat = lat.clamp(-85.05112878, 85.05112878);
    final latRad = clampedLat * math.pi / 180.0;
    final scale = (1 << zoom) * _tileSize;
    final merc = math.log(math.tan(latRad) + 1 / math.cos(latRad));
    return (1.0 - merc / math.pi) / 2.0 * scale;
  }
}
