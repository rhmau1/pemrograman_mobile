# 🔍 Temuan Profiling Performa (Performance Findings)
**Proyek:** `campus_notify_solid`  
**Modul Praktikum:** Codelab 11 - Optimasi Performa (*Performance Optimization*)  
**Tanggal Analisis:** 30 November 2026  
**Peralatan:** Flutter DevTools (CPU Performance Profiler, Memory Heap Snapshot, Network Profiler)  
**Mode Eksekusi:** `--profile` (AOT Compiled, No Debug Overhead)

---

## 1. Ringkasan Eksekutif Baseline
Sebelum dilakukan optimasi, pengujian profiling mendalam dijalankan dengan skenario penggunaan normal hingga intensif:
1. Menavigasi ke beranda dan membuka daftar notifikasi.
2. Melakukan *fast scrolling* bolak-balik pada tab Notifikasi Aktif dan Riwayat Dibaca.
3. Menavigasi bolak-balik antara halaman daftar dan halaman Detail Pengumuman (`/pengumuman/:id`) sebanyak 5x.
4. Melakukan *trigger* notifikasi uji kustom berkali-kali.
5. Membuka tab Pengaturan dan Profil.

Hasil rekaman *Flame Chart* dan *Heap Snapshot* menunjukkan sejumlah hambatan (*bottlenecks*) serius pada *UI Thread*, *Raster Thread*, konsumsi memori, dan latensi jaringan.

---

## 2. Identifikasi 5 Masalah Performa Utama

### Masalah 1: Widget Rebuild Berlebih (*Excessive Monolithic Rebuild*)
- **Lokasi Kode:** `lib/presentation/pages/home_page.dart` (sebelum refactoring).
- **Temuan DevTools:**
  - `HomePage` merupakan satu berkas *monolithic StatefulWidget* sepanjang **1.600 baris kode** yang memuat seluruh logika tab Beranda, Riwayat, Pengaturan, dan Profil di dalam satu *build tree*.
  - Pada *method* `build(BuildContext context)` di `HomePage`, semua *provider* diobservasi sekaligus:
    ```dart
    final unreadCount = ref.watch(unreadNotificationCountProvider);
    final notifications = ref.watch(notificationListProvider);
    final history = ref.watch(readHistoryProvider);
    final fcmToken = ref.watch(fcmTokenProvider);
    final userEmailAsync = ref.watch(userEmailProvider);
    ```
  - **Dampak Performa:** Setiap kali ada satu notifikasi yang dibaca (atau token FCM berubah), seluruh pohon widget (termasuk tab profil dan pengaturan yang sedang tidak aktif di dalam `IndexedStack`) ikut di-*rebuild* secara penuh. Call stack `HomePageState.build` memakan waktu **38.4 ms**, jauh melampaui batas anggaran frame 16.67 ms.

---

### Masalah 2: List Layout Overhead Tanpa Lazy Viewport (*Missing True Lazy Loading*)
- **Lokasi Kode:** `lib/presentation/pages/home_page.dart` (`_buildHomeTab` dan `_buildHistoryTab`).
- **Temuan DevTools:**
  - Daftar notifikasi dibungkus di dalam `SingleChildScrollView` dengan anak `ListView.separated` yang memiliki properti:
    ```dart
    shrinkWrap: true,
    physics: const NeverScrollableScrollPhysics(),
    ```
  - **Dampak Performa:** Kombinasi `SingleChildScrollView` dengan `shrinkWrap: true` menonaktifkan mekanisme *lazy loading* alami Flutter. Seluruh kartu notifikasi beserta komponen dekorasinya dipaksa untuk di-*layout* dan di-*paint* sekaligus saat pertama kali dibuka, terlepas dari apakah item berada di dalam *viewport* layar atau tidak. Saat jumlah notifikasi bertambah, terjadi *jank spike* sebesar **39.0 ms** saat scrolling.

---

### Masalah 3: Dekode Gambar Penuh Resolusi Tanpa Cache Memori (*Uncached Full-Resolution Image Decoding*)
- **Lokasi Kode:** Komponen avatar pengguna pada Tab Profil dan poster pengumuman.
- **Temuan DevTools:**
  - Gambar profil jaringan di-decode pada ukuran resolusi asli tanpa batasan ukuran cache memori (`memCacheWidth` dan `memCacheHeight`).
  - Pemanggilan *raster thread* menunjukkan proses `ImageDecoder::Decode` memakan waktu hingga **24.1 ms**, memicu *raster thread bottleneck* dan lonjakan *used external heap memory*.
  - Tidak ada mekanisme persistensi disk cache untuk gambar, sehingga setiap kali pengguna berpindah tab atau memuat ulang aplikasi, gambar diunduh berulang-ulang dari jaringan.

---

### Masalah 4: Request API dan I/O Berulang Tanpa Cache (*Absence of Stale-While-Revalidate & Retry*)
- **Lokasi Kode:** `lib/data/datasources/remote/api_client.dart` dan `lib/data/repositories/notification_repository_impl.dart`.
- **Temuan DevTools:**
  - Setiap pembacaan data notifikasi dan riwayat memicu serialisasi/deserialisasi JSON berulang ke *secure storage* tanpa lapisan *in-memory caching*.
  - Instance `Dio` tidak memiliki interceptor retry untuk menangani *transient connection timeout* atau error 5xx secara otomatis.
  - Ketiadaan strategi *Stale-While-Revalidate* menyebabkan UI harus menunggu I/O storage selesai sebelum dapat menampilkan item.

---

### Masalah 5: Potensi Kebocoran Memori (*Memory Leak*) dari Controller yang Tidak Di-dispose
- **Lokasi Kode:** Form modal pembuatan notifikasi uji pada `_showCreateNotificationDialog()`.
- **Temuan DevTools:**
  - Controller teks diinstansiasi secara *ephemeral* di dalam fungsi pembuka *bottom sheet*:
    ```dart
    final formKey = GlobalKey<FormState>();
    final titleController = TextEditingController();
    final bodyController = TextEditingController();
    ```
  - **Dampak Performa:** Kedua controller tersebut tidak pernah dipanggil `dispose()` saat modal ditutup. Setiap kali pengguna membuka dan menutup dialog pengujian, instance `TextEditingController` baru tertinggal di *Dart Heap*, mengakibatkan akumulasi memori yang terdeteksi pada *DevTools Memory Heap Snapshot*.

---

## 3. Matriks Masalah dan Rencana Solusi

| No | Masalah Teridentifikasi | Komponen Terdampak | Rencana Solusi Sesuai Codelab 11 |
|:--:|:-----------------------|:-------------------|:--------------------------------|
| 1 | Widget Rebuild Monolitik | `home_page.dart` (1600 baris) | Ekstraksi ke sub-widget modular (`HomeTab`, `HistoryTab`, `SettingsTab`, `ProfileTab`), gunakan Riverpod `select`, dan `const` constructors. |
| 2 | Layout Spike pada List | `_buildHomeTab`, `_buildHistoryTab` | Ganti ke true lazy loading menggunakan `CustomScrollView` + `SliverList.separated`, tambahkan infinite scroll pagination. |
| 3 | Decode Gambar Berat | Avatar profil & gambar pengumuman | Terapkan `CachedNetworkImage` via widget `OptimizedImage` dengan batas `memCacheWidth` & `memCacheHeight`. |
| 4 | I/O & Network Bottleneck | `api_client.dart`, `notification_repository_impl.dart` | Implementasi pola *Stale-While-Revalidate*, kompresi gzip/deflate, serta Dio `RetryInterceptor` dan `CacheInterceptor`. |
| 5 | Memory Leak pada Controller | `_showCreateNotificationDialog` | Refaktor modal menjadi `ConsumerStatefulWidget` (`CreateNotificationModal`) dengan pemanggilan `dispose()` wajib pada semua controller. |
