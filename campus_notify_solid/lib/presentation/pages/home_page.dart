import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../providers/auth_provider.dart';
import '../providers/notification_provider.dart';
import '../widgets/history_tab.dart';
import '../widgets/home_tab.dart';
import '../widgets/profile_tab.dart';
import '../widgets/settings_tab.dart';

/// Halaman Utama (HomePage) dengan Optimasi Performa Modular:
/// 1. Pemecahan Monolithic Widget ke sub-komponen modular ([HomeTab], [HistoryTab], [SettingsTab], [ProfileTab])
/// 2. Riverpod Dependency Scoping: Rebuild hanya terjadi pada sub-tab yang datanya berubah
/// 3. Isolasi render paint via [RepaintBoundary] pada AppBar badge dan tab view
/// 4. Eliminasi closure / anonymous function berat di build tree
class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key});

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage> {
  int _currentIndex = 0;

  void _openAnnouncement(CampusNotification item) {
    context.push(
      '/pengumuman/${item.announcementId ?? item.id}',
      extra: item,
    );
  }

  void _copyFcmToken(String token) {
    if (token.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Token FCM belum siap. Pastikan terhubung internet.',
            style: GoogleFonts.poppins(fontSize: 12),
          ),
        ),
      );
      return;
    }
    Clipboard.setData(ClipboardData(text: token));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: const Color(0xFF0F172A),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        content: Text(
          'Token FCM berhasil disalin ke clipboard!',
          style: GoogleFonts.poppins(fontSize: 12, color: Colors.white),
        ),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _handleLogout() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          'Konfirmasi Keluar',
          style: GoogleFonts.poppins(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        content: Text(
          'Apakah Anda yakin ingin keluar dari akun ini?',
          style: GoogleFonts.poppins(
            fontSize: 12,
            color: const Color(0xFF64748B),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(
              'Batal',
              style: GoogleFonts.poppins(
                fontSize: 12,
                color: const Color(0xFF64748B),
              ),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              'Keluar',
              style: GoogleFonts.poppins(
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
    if (confirm == true) {
      await ref.read(authStateProvider.notifier).logout();
    }
  }

  @override
  Widget build(BuildContext context) {
    // Isolasi pembacaan unread count untuk lencana di AppBar
    final unreadCount = ref.watch(unreadNotificationCountProvider);

    const titles = [
      'Notifikasi',
      'Riwayat Notif',
      'Settings',
      'Account',
    ];

    return Scaffold(
      backgroundColor: const Color(0xFFFAFAFA),
      appBar: AppBar(
        title: Text(
          titles[_currentIndex],
          style: GoogleFonts.poppins(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            letterSpacing: -0.2,
            color: const Color(0xFF0F172A),
          ),
        ),
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF0F172A),
        elevation: 0,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(
            height: 1,
            color: const Color(0xFFF1F5F9),
          ),
        ),
        actions: [
          RepaintBoundary(
            child: IconButton(
              tooltip: 'Notifikasi ($unreadCount belum dibaca)',
              onPressed: () {
                setState(() => _currentIndex = 0);
              },
              icon: Badge(
                label: Text(
                  '$unreadCount',
                  style: GoogleFonts.poppins(
                    fontWeight: FontWeight.bold,
                    fontSize: 11,
                    color: Colors.white,
                  ),
                ),
                isLabelVisible: unreadCount > 0,
                backgroundColor: const Color(0xFFEF4444),
                largeSize: 18,
                padding: const EdgeInsets.symmetric(horizontal: 5),
                child: Icon(
                  unreadCount > 0
                      ? Icons.notifications_active_outlined
                      : Icons.notifications_none_rounded,
                  size: 24,
                  color: const Color(0xFF0F172A),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: IndexedStack(
          index: _currentIndex,
          children: [
            HomeTab(onOpenAnnouncement: _openAnnouncement),
            HistoryTab(onOpenAnnouncement: _openAnnouncement),
            SettingsTab(
              onLogout: _handleLogout,
              onCopyFcmToken: _copyFcmToken,
            ),
            ProfileTab(onLogout: _handleLogout),
          ],
        ),
      ),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: Color(0xFFF1F5F9), width: 1)),
        ),
        child: NavigationBar(
          backgroundColor: Colors.white,
          elevation: 0,
          indicatorColor: const Color(0xFFECFDF5),
          selectedIndex: _currentIndex,
          onDestinationSelected: (idx) {
            setState(() => _currentIndex = idx);
          },
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.notifications_none_rounded, size: 22),
              selectedIcon: Icon(
                Icons.notifications_rounded,
                size: 22,
                color: Color(0xFF059669),
              ),
              label: 'Notif',
            ),
            NavigationDestination(
              icon: Icon(Icons.history_rounded, size: 22),
              selectedIcon: Icon(
                Icons.history_rounded,
                size: 22,
                color: Color(0xFF059669),
              ),
              label: 'Riwayat',
            ),
            NavigationDestination(
              icon: Icon(Icons.settings_outlined, size: 22),
              selectedIcon: Icon(
                Icons.settings_rounded,
                size: 22,
                color: Color(0xFF059669),
              ),
              label: 'Settings',
            ),
            NavigationDestination(
              icon: Icon(Icons.person_outline_rounded, size: 22),
              selectedIcon: Icon(
                Icons.person_rounded,
                size: 22,
                color: Color(0xFF059669),
              ),
              label: 'Profil',
            ),
          ],
        ),
      ),
    );
  }
}
