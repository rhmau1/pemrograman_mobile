import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

/// Widget wrapper untuk menampilkan gambar jaringan dengan optimasi performa:
/// 1. Caching lokal di disk & memori via [CachedNetworkImage]
/// 2. Pembatasan decode ukuran memori via [memCacheWidth] & [memCacheHeight]
/// 3. Placeholder yang ringan tanpa infinite animation (Codelab 11 Step 4)
/// 4. Error fallback jika koneksi bermasalah
class OptimizedImage extends StatelessWidget {
  const OptimizedImage({
    super.key,
    required this.imageUrl,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.borderRadius,
    this.memCacheWidth = 300,
    this.memCacheHeight = 300,
  });

  final String imageUrl;
  final double? width;
  final double? height;
  final BoxFit fit;
  final BorderRadius? borderRadius;
  final int memCacheWidth;
  final int memCacheHeight;

  @override
  Widget build(BuildContext context) {
    final imageWidget = CachedNetworkImage(
      imageUrl: imageUrl,
      width: width,
      height: height,
      fit: fit,
      memCacheWidth: memCacheWidth,
      memCacheHeight: memCacheHeight,
      fadeInDuration: const Duration(milliseconds: 200),
      fadeOutDuration: const Duration(milliseconds: 150),
      placeholder: (context, url) => Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: const Color(0xFFF1F5F9),
          borderRadius: borderRadius,
        ),
        child: const Center(
          child: Icon(
            Icons.image_outlined,
            color: Color(0xFFCBD5E1),
            size: 20,
          ),
        ),
      ),
      errorWidget: (context, url, error) => Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: const Color(0xFFF8FAFC),
          borderRadius: borderRadius,
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: const Icon(
          Icons.person_rounded,
          color: Color(0xFF94A3B8),
          size: 24,
        ),
      ),
    );

    if (borderRadius != null) {
      return ClipRRect(
        borderRadius: borderRadius!,
        child: imageWidget,
      );
    }

    return imageWidget;
  }
}
