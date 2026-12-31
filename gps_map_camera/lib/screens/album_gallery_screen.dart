import 'dart:io';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:share_plus/share_plus.dart';

import '../services/gallery_service.dart';

/// In-app album screen that displays only photos inside the GPS Map Camera
/// album folder, sorted newest to oldest — just like a native camera app's
/// gallery shortcut.
class AlbumGalleryScreen extends StatefulWidget {
  const AlbumGalleryScreen({
    super.key,
    required this.albumName,
    required this.galleryService,
  });

  final String albumName;
  final GalleryService galleryService;

  @override
  State<AlbumGalleryScreen> createState() => _AlbumGalleryScreenState();
}

class _AlbumGalleryScreenState extends State<AlbumGalleryScreen> {
  List<AlbumPhoto> _photos = [];
  bool _isLoading = true;
  bool _permissionDenied = false;

  @override
  void initState() {
    super.initState();
    _loadPhotos();
  }

  Future<void> _loadPhotos() async {
    setState(() {
      _isLoading = true;
      _permissionDenied = false;
    });

    final granted = await widget.galleryService.requestReadAlbumPermission();
    if (!mounted) return;

    if (!granted) {
      setState(() {
        _isLoading = false;
        _permissionDenied = true;
      });
      return;
    }

    final photos = await widget.galleryService.getAlbumPhotos(widget.albumName);
    if (!mounted) return;

    setState(() {
      _photos = photos;
      _isLoading = false;
    });
  }

  Future<void> _openViewer(int index) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _AlbumPhotoViewer(
          photos: _photos,
          initialIndex: index,
          albumName: widget.albumName,
          galleryService: widget.galleryService,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: const Color(0xFF111827),
        foregroundColor: Colors.white,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.albumName,
              style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w600),
            ),
            if (!_isLoading && !_permissionDenied)
              Text(
                '${_photos.length} foto • Terbaru ke terlama',
                style: const TextStyle(fontSize: 11.5, color: Colors.white60),
              ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Muat ulang',
            onPressed: _loadPhotos,
            icon: const Icon(Icons.refresh_rounded),
          ),
          IconButton(
            tooltip: 'Buka Galeri HP',
            onPressed: widget.galleryService.openGallery,
            icon: const Icon(Icons.open_in_new_rounded),
          ),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: Colors.white),
      );
    }

    if (_permissionDenied) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.photo_library_outlined,
                size: 56,
                color: Colors.white54,
              ),
              const SizedBox(height: 16),
              const Text(
                'Izin Akses Foto Diperlukan',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                'Izinkan aplikasi membaca folder "${widget.albumName}" agar foto terbaru bisa langsung ditampilkan di sini.',
                style: const TextStyle(color: Colors.white60, fontSize: 13.5),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _loadPhotos,
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF2563EB),
                  foregroundColor: Colors.white,
                ),
                child: const Text('Izinkan Akses'),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: openAppSettings,
                style: TextButton.styleFrom(foregroundColor: Colors.white70),
                child: const Text('Buka Pengaturan'),
              ),
            ],
          ),
        ),
      );
    }

    if (_photos.isEmpty) {
      return RefreshIndicator(
        onRefresh: _loadPhotos,
        child: ListView(
          children: [
            SizedBox(
              height: MediaQuery.sizeOf(context).height * 0.65,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.photo_camera_back_outlined,
                        size: 56,
                        color: Colors.white38,
                      ),
                      const SizedBox(height: 14),
                      Text(
                        'Belum ada foto di album "${widget.albumName}"',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Foto yang Anda simpan dari kamera akan langsung muncul di sini dari yang terbaru.',
                        style: TextStyle(color: Colors.white54, fontSize: 13),
                        textAlign: TextAlign.center,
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

    return RefreshIndicator(
      onRefresh: _loadPhotos,
      child: GridView.builder(
        padding: const EdgeInsets.all(2.5),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          crossAxisSpacing: 2.5,
          mainAxisSpacing: 2.5,
        ),
        itemCount: _photos.length,
        itemBuilder: (context, index) {
          final photo = _photos[index];
          final file = File(photo.path);
          return GestureDetector(
            onTap: () => _openViewer(index),
            child: Stack(
              fit: StackFit.expand,
              children: [
                ColoredBox(
                  color: const Color(0xFF1F2937),
                  child: photo.path.isNotEmpty
                      ? Image.file(
                          file,
                          fit: BoxFit.cover,
                          cacheWidth: 360,
                          errorBuilder: (_, _, _) => const Center(
                            child: Icon(
                              Icons.broken_image_outlined,
                              color: Colors.white38,
                            ),
                          ),
                        )
                      : const Center(
                          child: Icon(
                            Icons.image_outlined,
                            color: Colors.white38,
                          ),
                        ),
                ),
                if (index == 0)
                  Positioned(
                    left: 4,
                    top: 4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: const Text(
                        'Terbaru',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 9,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _AlbumPhotoViewer extends StatefulWidget {
  const _AlbumPhotoViewer({
    required this.photos,
    required this.initialIndex,
    required this.albumName,
    required this.galleryService,
  });

  final List<AlbumPhoto> photos;
  final int initialIndex;
  final String albumName;
  final GalleryService galleryService;

  @override
  State<_AlbumPhotoViewer> createState() => _AlbumPhotoViewerState();
}

class _AlbumPhotoViewerState extends State<_AlbumPhotoViewer> {
  late final PageController _pageController;
  late int _currentIndex;
  static final DateFormat _dateFormat = DateFormat('dd MMM yyyy, HH:mm');

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    _pageController = PageController(initialPage: widget.initialIndex);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  AlbumPhoto get _currentPhoto => widget.photos[_currentIndex];

  Future<void> _shareCurrent() async {
    try {
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(_currentPhoto.path)],
          text: 'Foto geotag dari ${widget.albumName}',
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal membagikan foto: $e')),
      );
    }
  }

  String _formatSize(int bytes) {
    if (bytes <= 0) return '';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final sizeText = _formatSize(_currentPhoto.sizeBytes);
    final dateText = _dateFormat.format(_currentPhoto.capturedAt);

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black.withValues(alpha: 0.85),
        foregroundColor: Colors.white,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${_currentIndex + 1} / ${widget.photos.length}',
              style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600),
            ),
            Text(
              sizeText.isNotEmpty ? '$dateText • $sizeText' : dateText,
              style: const TextStyle(fontSize: 11.5, color: Colors.white60),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Buka di Galeri HP',
            onPressed: () =>
                widget.galleryService.openPhotoInGallery(_currentPhoto.uri),
            icon: const Icon(Icons.photo_outlined),
          ),
          IconButton(
            tooltip: 'Bagikan',
            onPressed: _shareCurrent,
            icon: const Icon(Icons.share_rounded),
          ),
        ],
      ),
      body: PageView.builder(
        controller: _pageController,
        itemCount: widget.photos.length,
        onPageChanged: (index) => setState(() => _currentIndex = index),
        itemBuilder: (context, index) {
          final photo = widget.photos[index];
          return InteractiveViewer(
            minScale: 1,
            maxScale: 4,
            child: Center(
              child: Image.file(
                File(photo.path),
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => const Icon(
                  Icons.broken_image_outlined,
                  color: Colors.white54,
                  size: 48,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
