import 'dart:io';

import 'package:flutter/services.dart';
import 'package:gal/gal.dart';
import 'package:permission_handler/permission_handler.dart';

class AlbumPhoto {
  const AlbumPhoto({
    required this.id,
    required this.uri,
    required this.path,
    required this.name,
    required this.capturedAt,
    required this.sizeBytes,
  });

  final int id;
  final String uri;
  final String path;
  final String name;
  final DateTime capturedAt;
  final int sizeBytes;
}

class GallerySaveResult {
  const GallerySaveResult({
    required this.success,
    required this.message,
    this.permissionDenied = false,
  });

  final bool success;
  final String message;
  final bool permissionDenied;
}

class GalleryService {
  static const MethodChannel _channel = MethodChannel(
    'com.example.gps_map_camera/gallery',
  );

  Future<GallerySaveResult> saveImageFile(
    String filePath, {
    required String albumName,
  }) async {
    try {
      final hasAccess = await Gal.hasPermission(toAlbum: true);
      if (!hasAccess) {
        final granted = await Gal.requestPermission(toAlbum: true);
        if (!granted) {
          return const GallerySaveResult(
            success: false,
            permissionDenied: true,
            message: 'Izin penyimpanan galeri ditolak.',
          );
        }
      }

      try {
        await Gal.putImage(filePath, album: albumName);
        return GallerySaveResult(
          success: true,
          message: 'Foto tersimpan ke album "$albumName".',
        );
      } on GalException catch (e) {
        if (e.type == GalExceptionType.permissionDenied) {
          await Gal.putImage(filePath);
          return const GallerySaveResult(
            success: true,
            message: 'Foto tersimpan ke galeri utama.',
          );
        }
        return GallerySaveResult(
          success: false,
          message: _mapGalError(e),
        );
      }
    } on GalException catch (e) {
      return GallerySaveResult(
        success: false,
        permissionDenied: e.type == GalExceptionType.permissionDenied,
        message: _mapGalError(e),
      );
    } catch (e) {
      return GallerySaveResult(
        success: false,
        message: 'Gagal menyimpan foto ke galeri: $e',
      );
    }
  }

  /// Requests permission required to read photos inside the app's album.
  Future<bool> requestReadAlbumPermission() async {
    if (!Platform.isAndroid) return true;

    // On Android 13+, READ_MEDIA_IMAGES grants access; on Android 12-, READ_EXTERNAL_STORAGE.
    final photosStatus = await Permission.photos.status;
    if (photosStatus.isGranted || photosStatus.isLimited) return true;

    final storageStatus = await Permission.storage.status;
    if (storageStatus.isGranted) return true;

    final reqPhotos = await Permission.photos.request();
    if (reqPhotos.isGranted || reqPhotos.isLimited) return true;

    final reqStorage = await Permission.storage.request();
    return reqStorage.isGranted;
  }

  /// Loads photos saved inside [albumName], sorted newest to oldest.
  Future<List<AlbumPhoto>> getAlbumPhotos(String albumName) async {
    if (!Platform.isAndroid) return const [];

    try {
      final rawList = await _channel.invokeMethod<List<dynamic>>(
        'getAlbumPhotos',
        {'albumName': albumName},
      );
      if (rawList == null) return const [];

      final photos = <AlbumPhoto>[];
      for (final raw in rawList) {
        if (raw is! Map) continue;
        final path = (raw['path'] as String?) ?? '';
        final uri = (raw['uri'] as String?) ?? '';
        if (path.isEmpty && uri.isEmpty) continue;
        final seconds = (raw['timestamp'] as num?)?.toInt() ?? 0;
        photos.add(
          AlbumPhoto(
            id: (raw['id'] as num?)?.toInt() ?? 0,
            uri: uri,
            path: path,
            name: (raw['name'] as String?) ?? 'Foto GPS Map Camera',
            capturedAt: DateTime.fromMillisecondsSinceEpoch(seconds * 1000),
            sizeBytes: (raw['size'] as num?)?.toInt() ?? 0,
          ),
        );
      }

      photos.sort((a, b) => b.capturedAt.compareTo(a.capturedAt));
      return photos;
    } catch (_) {
      return const [];
    }
  }

  Future<void> openPhotoInGallery(String contentUri) async {
    if (Platform.isAndroid && contentUri.isNotEmpty) {
      try {
        final opened = await _channel.invokeMethod<bool>(
          'openPhotoInGallery',
          {'uri': contentUri},
        );
        if (opened == true) return;
      } catch (_) {
        // Fallback below.
      }
    }
    await openGallery();
  }

  Future<void> openGallery() async {
    if (Platform.isAndroid) {
      try {
        final opened = await _channel.invokeMethod<bool>('openGallery');
        if (opened == true) return;
      } catch (_) {
        // Fallback to Gal.open() below if the native channel fails.
      }
    }
    try {
      await Gal.open();
    } catch (_) {
      // Some emulators or devices may not have a default gallery app.
    }
  }

  String _mapGalError(GalException e) {
    return switch (e.type) {
      GalExceptionType.permissionDenied =>
        'Izin akses galeri ditolak. Aktifkan di Pengaturan perangkat.',
      GalExceptionType.notEnoughSpace =>
        'Ruang penyimpanan tidak cukup untuk menyimpan foto.',
      GalExceptionType.notSupportedFormat => 'Format gambar tidak didukung.',
      GalExceptionType.unexpected =>
        'Terjadi kesalahan saat menyimpan foto ke galeri.',
    };
  }
}
