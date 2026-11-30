import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../domain/entities/campus_notification.dart';
import 'optimized_image.dart';

/// Item notifikasi dengan optimasi performa:
/// 1. [RepaintBoundary] untuk isolasi render (tidak repaint parent/sibling saat tap)
/// 2. [const] konstruktor dan child widget statis
/// 3. Dukungan [OptimizedImage] dengan limit memCacheWidth/Height
class NotificationTile extends StatelessWidget {
  const NotificationTile({
    super.key,
    required this.item,
    required this.onTap,
    required this.onMarkAsRead,
  });

  final CampusNotification item;
  final VoidCallback onTap;
  final VoidCallback onMarkAsRead;

  static const List<Color> _squircleColors = [
    Color(0xFFEFF6FF), // soft blue
    Color(0xFFFEF3C7), // soft amber
    Color(0xFFECFDF5), // soft emerald
    Color(0xFFF3E8FF), // soft purple
  ];

  static const List<Color> _squircleIconColors = [
    Color(0xFF2563EB),
    Color(0xFFD97706),
    Color(0xFF059669),
    Color(0xFF7C3AED),
  ];

  Color _getSquircleColor(int number) {
    if (number <= 0) return _squircleColors[0];
    return _squircleColors[(number - 1) % _squircleColors.length];
  }

  Color _getSquircleIconColor(int number) {
    if (number <= 0) return _squircleIconColors[0];
    return _squircleIconColors[(number - 1) % _squircleIconColors.length];
  }

  @override
  Widget build(BuildContext context) {
    final timeStr =
        '${item.timestamp.hour.toString().padLeft(2, '0')}:${item.timestamp.minute.toString().padLeft(2, '0')}';

    return RepaintBoundary(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFF1F5F9)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (item.imageUrl != null && item.imageUrl!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: OptimizedImage(
                      imageUrl: item.imageUrl!,
                      width: 44,
                      height: 44,
                      borderRadius: BorderRadius.circular(12),
                      memCacheWidth: 88,
                      memCacheHeight: 88,
                    ),
                  )
                else
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: _getSquircleColor(item.number),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      Icons.notifications_active_outlined,
                      size: 22,
                      color: _getSquircleIconColor(item.number),
                    ),
                  ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              item.title,
                              style: GoogleFonts.poppins(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: const Color(0xFF0F172A),
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            timeStr,
                            style: GoogleFonts.poppins(
                              fontSize: 11,
                              color: const Color(0xFF94A3B8),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        item.body,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.poppins(
                          fontSize: 12,
                          color: const Color(0xFF64748B),
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          GestureDetector(
                            onTap: onTap,
                            child: Text(
                              'Baca selengkapnya >',
                              style: GoogleFonts.poppins(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFF2563EB),
                              ),
                            ),
                          ),
                          const Spacer(),
                          GestureDetector(
                            onTap: onMarkAsRead,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF1F5F9),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.check_rounded,
                                    size: 13,
                                    color: Color(0xFF059669),
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    'Selesai',
                                    style: GoogleFonts.poppins(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w500,
                                      color: const Color(0xFF059669),
                                    ),
                                  ),
                                ],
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
        ),
      ),
    );
  }
}
