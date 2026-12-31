import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:image/image.dart' as img;
import 'package:native_exif/native_exif.dart';
import 'package:path_provider/path_provider.dart';

import '../models/geo_location_data.dart';
import '../utils/date_time_formatter.dart';

class ComposedPhotoResult {
  const ComposedPhotoResult({
    required this.filePath,
    required this.fileSizeBytes,
    required this.width,
    required this.height,
    required this.exifEmbedded,
  });

  final String filePath;
  final int fileSizeBytes;
  final int width;
  final int height;
  final bool exifEmbedded;
}

class WatermarkComposer {
  WatermarkComposer._();

  /// Captures a `RepaintBoundary` containing the photo + watermark overlay,
  /// encodes it as a crisp JPEG in a background isolate, saves it to a temp
  /// file, and optionally embeds EXIF GPS + timestamp metadata.
  static Future<ComposedPhotoResult> captureAndSave({
    required GlobalKey boundaryKey,
    required DateTime capturedAt,
    GeoLocationData? location,
    bool embedExif = true,
    double maxLongEdge = 2160,
    int jpegQuality = 92,
  }) async {
    await WidgetsBinding.instance.endOfFrame;

    final context = boundaryKey.currentContext;
    if (context == null || !context.mounted) {
      throw StateError('Watermark render boundary is not attached.');
    }

    final renderObject = context.findRenderObject();
    if (renderObject is! RenderRepaintBoundary) {
      throw StateError('Target render object is not a RenderRepaintBoundary.');
    }

    final size = renderObject.size;
    if (size.isEmpty) {
      throw StateError('Watermark render boundary has zero size.');
    }

    final longEdge = math.max(size.width, size.height);
    final computedRatio = (maxLongEdge / longEdge).clamp(1.5, 4.0);

    final ui.Image image = await renderObject.toImage(
      pixelRatio: computedRatio,
    );
    final int width = image.width;
    final int height = image.height;

    final byteData = await image.toByteData(
      format: ui.ImageByteFormat.rawRgba,
    );
    image.dispose();

    if (byteData == null) {
      throw StateError('Failed to extract pixels from composed image.');
    }

    final rawBytes = byteData.buffer.asUint8List();

    // Encode RGBA -> JPEG off the UI thread for responsive capture (< 2-3s).
    final jpegBytes = await Isolate.run<Uint8List>(() {
      final decoded = img.Image.fromBytes(
        width: width,
        height: height,
        bytes: rawBytes.buffer,
        numChannels: 4,
        order: img.ChannelOrder.rgba,
      );
      return Uint8List.fromList(img.encodeJpg(decoded, quality: jpegQuality));
    });

    final tempDir = await getTemporaryDirectory();
    final stamp = capturedAt.millisecondsSinceEpoch;
    final outputPath = '${tempDir.path}/gps_map_camera_$stamp.jpg';
    final outputFile = File(outputPath);
    await outputFile.writeAsBytes(jpegBytes, flush: true);

    var exifEmbedded = false;
    if (embedExif && (Platform.isAndroid || Platform.isIOS)) {
      exifEmbedded = await _tryWriteExif(
        filePath: outputPath,
        capturedAt: capturedAt,
        location: location,
      );
    }

    return ComposedPhotoResult(
      filePath: outputPath,
      fileSizeBytes: jpegBytes.length,
      width: width,
      height: height,
      exifEmbedded: exifEmbedded,
    );
  }

  static Future<bool> _tryWriteExif({
    required String filePath,
    required DateTime capturedAt,
    GeoLocationData? location,
  }) async {
    Exif? exif;
    try {
      exif = await Exif.fromPath(filePath);
      final exifTime = WatermarkDateFormatter.formatExifTimestamp(capturedAt);
      final attrs = <String, Object>{
        'DateTime': exifTime,
        'DateTimeOriginal': exifTime,
        'DateTimeDigitized': exifTime,
      };

      if (location != null && location.hasCoordinates) {
        final lat = location.latitude!;
        final lng = location.longitude!;
        final utc = capturedAt.toUtc();
        attrs['GPSLatitude'] = lat;
        attrs['GPSLongitude'] = lng;
        attrs['GPSDateStamp'] = WatermarkDateFormatter.formatExifGpsDate(utc);
        attrs['GPSTimeStamp'] = WatermarkDateFormatter.formatExifGpsTime(utc);
        attrs['GPSProcessingMethod'] = 'GPS';
        if (location.altitudeMeters != null) {
          attrs['GPSAltitude'] = location.altitudeMeters!.abs();
          attrs['GPSAltitudeRef'] = location.altitudeMeters! < 0 ? '1' : '0';
        }
      }

      await exif.writeAttributes(attrs);
      return true;
    } catch (_) {
      return false;
    } finally {
      try {
        await exif?.close();
      } catch (_) {
        // Ignore close error.
      }
    }
  }
}
