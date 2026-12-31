import 'dart:io';

import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:share_plus/share_plus.dart';

import '../services/gallery_service.dart';
import '../services/watermark_composer.dart';
import 'album_gallery_screen.dart';

class PreviewScreen extends StatefulWidget {
  const PreviewScreen({
    super.key,
    required this.photo,
    required this.albumName,
    required this.galleryService,
    this.initiallySaved = false,
  });

  final ComposedPhotoResult photo;
  final String albumName;
  final GalleryService galleryService;
  final bool initiallySaved;

  @override
  State<PreviewScreen> createState() => _PreviewScreenState();
}

class _PreviewScreenState extends State<PreviewScreen> {
  bool _isSaving = false;
  late bool _isSaved;
  String? _statusMessage;

  @override
  void initState() {
    super.initState();
    _isSaved = widget.initiallySaved;
    if (_isSaved) {
      _statusMessage = 'Tersimpan di album "${widget.albumName}"';
    }
  }

  Future<void> _saveToGallery() async {
    if (_isSaving) return;
    setState(() => _isSaving = true);

    final result = await widget.galleryService.saveImageFile(
      widget.photo.filePath,
      albumName: widget.albumName,
    );

    if (!mounted) return;
    setState(() {
      _isSaving = false;
      _isSaved = result.success || _isSaved;
      _statusMessage = result.message;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(result.message),
        backgroundColor: result.success
            ? const Color(0xFF15803D)
            : const Color(0xFFB91C1C),
        action: result.permissionDenied
            ? SnackBarAction(
                label: 'Pengaturan',
                textColor: Colors.white,
                onPressed: openAppSettings,
              )
            : null,
      ),
    );
  }

  Future<void> _sharePhoto() async {
    try {
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(widget.photo.filePath)],
          text: 'Foto geotag dari GPS Map Camera',
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal membagikan foto: $e')),
      );
    }
  }

  String _formatFileSize(int bytes) {
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(0)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text(
          'Pratinjau Foto',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
        ),
        actions: [
          if (_isSaved)
            IconButton(
              tooltip: 'Buka Album ${widget.albumName}',
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => AlbumGalleryScreen(
                      albumName: widget.albumName,
                      galleryService: widget.galleryService,
                    ),
                  ),
                );
              },
              icon: const Icon(Icons.photo_library_outlined),
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: InteractiveViewer(
                minScale: 1,
                maxScale: 4,
                child: Center(
                  child: Image.file(
                    File(widget.photo.filePath),
                    fit: BoxFit.contain,
                  ),
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              decoration: BoxDecoration(
                color: const Color(0xFF111827),
                border: Border(
                  top: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.photo_size_select_actual_outlined,
                        size: 14,
                        color: Colors.white54,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '${widget.photo.width}×${widget.photo.height} • ${_formatFileSize(widget.photo.fileSizeBytes)}'
                        '${widget.photo.exifEmbedded ? ' • EXIF GPS' : ''}',
                        style: const TextStyle(
                          color: Colors.white60,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                  if (_statusMessage != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      _statusMessage!,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: _isSaved
                            ? const Color(0xFF4ADE80)
                            : const Color(0xFFFBBF24),
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => Navigator.of(context).pop(_isSaved),
                          icon: const Icon(Icons.replay_rounded, size: 19),
                          label: const Text('Ulangi'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white,
                            side: const BorderSide(color: Colors.white24),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: _isSaving ? null : _saveToGallery,
                          icon: _isSaving
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : Icon(
                                  _isSaved
                                      ? Icons.check_circle_rounded
                                      : Icons.save_alt_rounded,
                                  size: 19,
                                ),
                          label: Text(_isSaved ? 'Tersimpan' : 'Simpan'),
                          style: FilledButton.styleFrom(
                            backgroundColor: _isSaved
                                ? const Color(0xFF15803D)
                                : const Color(0xFF2563EB),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _sharePhoto,
                          icon: const Icon(Icons.share_rounded, size: 19),
                          label: const Text('Bagikan'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFF93C5FD),
                            side: BorderSide(
                              color: const Color(
                                0xFF60A5FA,
                              ).withValues(alpha: 0.5),
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
