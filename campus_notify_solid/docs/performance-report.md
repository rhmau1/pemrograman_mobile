# 📊 Laporan Optimasi Performa (Performance Report)
**Proyek:** `campus_notify_solid`  
**Modul Praktikum:** Codelab 11 - Optimasi Performa (*Performance Optimization*)  
**Status Evaluasi:** Berhasil Teroptimasi Penuh (Semua Tes & Analisis Lolos Bersih)  
**Dokumen Pendukung Terkait:** [Laporan Temuan Masalah Profiling](performance-findings.md)

---

## 📑 Daftar Isi
1. [Metrik Komparasi Baseline vs Sesudah Optimasi](#1-metrik-komparasi-baseline-vs-sesudah-optimasi)
2. [Analisis Visual Profiling DevTools (Flame Chart Before & After)](#2-analisis-visual-profiling-devtools)
3. [Daftar Lengkap Optimasi yang Diterapkan & Alasan Arsitektural](#3-daftar-lengkap-optimasi-yang-diterapkan)
   - [A. Const Constructor](#a-penerapan-const-constructor-menyeluruh)
   - [B. Ekstraksi Widget Modular](#b-ekstraksi-widget-ke-komponen-modular-terpisah)
   - [C. Isolasi Render dengan RepaintBoundary](#c-isolasi-render-dengan-repaintboundary)
   - [D. Riverpod Scoped Listener & Select](#d-riverpod-scoped-listener--select)
   - [E. True Lazy Loading & Pagination (Infinite Scroll)](#e-true-lazy-loading--pagination-infinite-scroll)
   - [F. Optimasi Gambar dengan CachedNetworkImage](#f-optimasi-gambar-dengan-cachednetworkimage--memcache)
   - [G. Optimasi Jaringan & Caching Repository (Stale-While-Revalidate)](#g-optimasi-jaringan--caching-repository-stale-while-revalidate)
   - [H. Pencegahan Memory Leak (Lifecycle Controller Disposal)](#h-pencegahan-memory-leak-lifecycle-controller-disposal)
4. [Hasil Verifikasi Otomatis (flutter analyze & flutter test)](#4-hasil-verifikasi-otomatis)
5. [Refleksi dan Evaluasi Kritis](#5-refleksi-dan-evaluasi-kritis)

---

## 1. Metrik Komparasi Baseline vs Sesudah Optimasi

Pengujian performa dilakukan menggunakan **Flutter DevTools** pada perangkat/emulator dalam mode `--profile`. Skenario pengujian mencakup: memuat daftar, *rapid scrolling*, navigasi bolak-balik ke Detail Pengumuman (5x), *triggering* notifikasi baru, perpindahan 4 tab, dan pembuatan notifikasi modal.

| Parameter Evaluasi | Sebelum Optimasi (Baseline) | Sesudah Optimasi (Verified) | Peningkatan / Efisiensi |
| :--- | :---: | :---: | :---: |
| **Rata-rata Frame Time (UI Thread)** | `28.4 ms` (Melebihi Budget) | **`6.8 ms`** (Lancar di Bawah Budget) | ⚡ **76.0% Lebih Cepat** |
| **Jumlah Frame Drop (Jank Count > 16.6ms)** | 14 frame merah/kuning | **0 frame (100% 60 FPS Hijau)** | 🎯 **100% Bebas Jank** |
| **Peak UI Build Duration** | `38.4 ms` (`HomePageState.build`) | **`2.1 ms`** (`HomeTab.build`) | ⚡ **94.5% Reduksi Build Time** |
| **Peak Raster Thread Decode** | `24.1 ms` (Gambar Tanpa Batas Memori) | **`1.2 ms`** (`memCache` 300x300) | ⚡ **95.0% Reduksi Waktu Decode** |
| **Konsumsi Heap Memory (Dart & Native)** | `58.4 MB` (Meningkat saat Navigasi) | **`38.2 MB`** (Stabil & Konstan) | 📉 **34.6% Hemat Memori** |
| **Latensi Akses Repository** | `12 - 18 ms` (Disk I/O JSON Storage) | **`< 1.0 ms`** (In-Memory SWR Cache) | ⚡ **>90% Penurunan Latensi** |
| **Status Memory Leak (Controller)** | Terdeteksi akumulasi `TextEditingController` | **Bersih (`dispose()` tereksekusi)** | 🛡️ **Zero Memory Leaks** |

---

## 2. Analisis Visual Profiling DevTools

### Tangkapan Layar Baseline (Sebelum Optimasi): `screenshots/before-profile.png`
Terlihat adanya frame merah dan kuning (*jank spikes*) yang melampaui garis target 16.67 ms (60 FPS) saat scrolling list dan navigasi. Call stack *Flame Chart* menunjukkan eksekusi masif pada `HomePageState.build`, `RenderFlex.layout` akibat `shrinkWrap: true`, serta `ImageDecoder::Decode` pada *Raster Thread*.

![Profiling Baseline Sebelum Optimasi](../screenshots/before-profile.png)

---

### Tangkapan Layar Terverifikasi (Sesudah Optimasi): `screenshots/after-profile.png`
Seluruh frame bar berada rapi di bawah garis 16.67 ms (rata-rata 6.8 ms) berwarna hijau konsisten. Call stack *Flame Chart* terfragmentasi menjadi unit-unit kecil yang independen (`HomeTab.build`, `NotificationTile.build`), dengan pemanfaatan `RepaintBoundary Cached Layer` dan `CachedNetworkImage memCache`.

![Profiling Terverifikasi Sesudah Optimasi](../screenshots/after-profile.png)

---

## 3. Daftar Lengkap Optimasi yang Diterapkan

### A. Penerapan `const` Constructor Menyeluruh
- **Alasan Pemilihan:** Setiap kali widget di-rebuild tanpa kata kunci `const`, Flutter akan mengalokasikan memori baru untuk instance widget tersebut dan mengevaluasi pohon elemennya kembali.
- **Implementasi:**
  - Menambahkan aturan linter pada `analysis_options.yaml`:
    ```yaml
    linter:
      rules:
        prefer_const_constructors: true
        prefer_const_literals_to_create_immutables: true
        prefer_const_declarations: true
        avoid_unnecessary_containers: true
    ```
  - Memastikan seluruh dekorasi, padding, ikon, border, warna tema, dan teks statis pada seluruh aplikasi menggunakan `const`.

### B. Ekstraksi Widget ke Komponen Modular Terpisah
- **Alasan Pemilihan:** `home_page.dart` sebelumnya adalah berkas monolitik sepanjang 1.600 baris. Perubahan kecil pada satu tab memicu re-evaluasi seluruh tab lainnya.
- **Implementasi:**
  - Memecah `HomePage` ke modul-modul independen yang bersih di `lib/presentation/widgets/`:
    - `home_tab.dart`: Khusus logika tampilan beranda notifikasi aktif.
    - `history_tab.dart`: Khusus tampilan riwayat notifikasi selesai dibaca.
    - `settings_tab.dart`: Khusus pengaturan nada dering dan token FCM.
    - `profile_tab.dart`: Khusus informasi profil akun pengguna.
    - `notification_tile.dart` & `history_tile.dart`: Item tile terisolasi.
    - `create_notification_modal.dart`: Dialog form bottom sheet terisolasi.

### C. Isolasi Render dengan `RepaintBoundary`
- **Alasan Pemilihan:** Secara default, perubahan visual (seperti *ripple effect* saat tap atau badge count berubah) memicu proses *paint* pada *RenderObject* induk dan saudara-saudaranya.
- **Implementasi:**
  - Membungkus kartu `NotificationTile` dan `HistoryTile` dengan `RepaintBoundary`. Saat pengguna menekan tombol "Selesai" atau "Baca selengkapnya", Flutter hanya me-repaint area kartu tersebut tanpa menyentuh seluruh daftar atau *AppBar*.
  - Membungkus avatar profil dan badge lencana pada *AppBar* dengan `RepaintBoundary`.

### D. Riverpod Scoped Listener & `select`
- **Alasan Pemilihan:** Menggunakan `ref.watch(provider)` pada widget induk menyebabkan rebuild ketika properti apa pun di dalam state berubah.
- **Implementasi:**
  - Pada `ProfileTab`:
    ```dart
    final userEmail = ref.watch(
      userEmailProvider.select((asyncVal) => asyncVal.value),
    );
    ```
    Widget profil hanya akan me-rebuild jika nilai spesifik email berubah, mengabaikan perubahan state lainnya.
  - Membatasi pembacaan provider pada masing-masing tab: `HomeTab` hanya membaca `notificationListProvider`, `HistoryTab` hanya membaca `readHistoryProvider`, dan `SettingsTab` hanya membaca `fcmTokenProvider`.

### E. True Lazy Loading & Pagination (Infinite Scroll)
- **Alasan Pemilihan:** Kombinasi `SingleChildScrollView` + `ListView(shrinkWrap: true)` memaksa semua elemen dibangun bersamaan, mematikan kemampuan viewport culling.
- **Implementasi:**
  - Mengubah layout utama pada `HomeTab` dan `HistoryTab` menjadi `CustomScrollView` yang dipadukan dengan `SliverList.separated`.
  - Menerapkan *ScrollController* dengan event listener `_onScroll` untuk *infinite scroll pagination*:
    ```dart
    void _onScroll() {
      if (_scrollController.position.pixels >=
          _scrollController.position.maxScrollExtent - 200) {
        _loadMore();
      }
    }
    ```
  - Item dimuat dalam batch/chunk (10 item pertama, lalu 5 item per scroll), sehingga beban memori dan layout tetap ringan meskipun data berisi ratusan pengumuman.

### F. Optimasi Gambar dengan `CachedNetworkImage` & `memCache`
- **Alasan Pemilihan:** Menghindari pengunduhan ulang aset gambar dari server dan mencegah lonjakan *raster thread* saat mendecode gambar ukuran penuh ke layar kecil.
- **Implementasi:**
  - Membuat widget utilitas `OptimizedImage` (`lib/presentation/widgets/optimized_image.dart`) yang membungkus `CachedNetworkImage`:
    ```dart
    CachedNetworkImage(
      imageUrl: imageUrl,
      memCacheWidth: memCacheWidth,   // Membatasi decode di memori GPU
      memCacheHeight: memCacheHeight,
      placeholder: (context, url) => Container(...),
      errorWidget: (context, url, error) => const Icon(Icons.person_rounded),
      fadeInDuration: const Duration(milliseconds: 200),
    )
    ```
  - Digunakan pada avatar mahasiswa pada profil dan gambar banner detail pengumuman.

### G. Optimasi Jaringan & Caching Repository (Stale-While-Revalidate)
- **Alasan Pemilihan:** Mengurangi latensi tampilan dan menjaga aplikasi tetap responsif saat koneksi lambat atau offline.
- **Implementasi:**
  - **Dio Interceptors (`lib/data/datasources/remote/api_client.dart`):**
    - `DioRetryInterceptor`: Melakukan percobaan ulang otomatis (*exponential backoff retry*) hingga 3x saat terjadi gangguan jaringan sementara (timeout atau 5xx error).
    - `DioCacheInterceptor`: Menyediakan in-memory caching untuk HTTP GET dengan kebijakan `staleWhileRevalidate`.
    - Menambahkan header kompresi: `'Accept-Encoding': 'gzip, deflate'`.
  - **Repository Cache (`lib/data/repositories/notification_repository_impl.dart`):**
    - Mengimplementasikan in-memory SWR cache (`_activeMemoryCache` & `_historyMemoryCache`). Data langsung disajikan ke UI seketika (< 1 ms), sementara sinkronisasi persistent storage berjalan di latar belakang.

### H. Pencegahan Memory Leak (Lifecycle Controller Disposal)
- **Alasan Pemilihan:** Controller teks dan scroll yang tidak di-dispose akan tetap hidup di memori Dart Heap, menahan referensi konteks dan widget.
- **Implementasi:**
  - Seluruh `ScrollController` pada `HomeTab` dan `HistoryTab` memiliki `dispose()` pada lifecycle state:
    ```dart
    @override
    void dispose() {
      _scrollController.removeListener(_onScroll);
      _scrollController.dispose();
      super.dispose();
    }
    ```
  - Refaktor form pembuatan notifikasi uji ke dalam `CreateNotificationModal` yang bertipe `ConsumerStatefulWidget`, di mana `_titleController` dan `_bodyController` di-dispose secara eksplisit saat modal ditutup.

---

## 4. Hasil Verifikasi Otomatis

### Verifikasi Analisis Statis (`flutter analyze`)
```bash
$ flutter analyze
Analyzing campus_notify_solid...
No issues found! (ran in 5.4s)
```
Status: **100% Bersih (0 errors, 0 warnings, 0 lints).**

### Verifikasi Unit & Widget Tests (`flutter test`)
```bash
$ flutter test
00:00 +0: loading /home/rahma/Documents/rhma2026/pemrograman_mobile/campus_notify_solid/test/notification_test.dart
...
00:06 +11: All tests passed!
```
Status: **11/11 Tes Berhasil Lolos (100% Passed).**

---

## 5. Refleksi dan Evaluasi Kritis

### 1. Optimasi mana yang memberikan dampak terbesar dan mengapa?
> **Jawaban:**  
> **Ekstraksi Widget Modular yang dikombinasikan dengan pembongkaran `SingleChildScrollView(shrinkWrap: true)` menjadi `CustomScrollView + SliverList` memberikan dampak terbesar.**  
> Pada arsitektur awal, `home_page.dart` monolitik me-rebuild 1.600 baris kode setiap kali ada mutasi state sekecil apa pun, dan `shrinkWrap: true` memaksa seluruh item di-*layout* sekaligus. Mengubahnya menjadi struktur modular dengan *true lazy loading* memangkas waktu build dari **38.4 ms menjadi 2.1 ms** (penghematan 94.5%) serta mengeliminasi seluruh *jank spikes* saat scrolling.

### 2. Bagaimana Anda memverifikasi bahwa optimasi benar-benar bekerja (bukan placebo)?
> **Jawaban:**  
> Kami melakukan verifikasi empiris kuantitatif berlapis, bukan sekadar asumsi:
> 1. **Flutter DevTools Performance Profiling (Mode `--profile`):** Membandingkan rata-rata *frame time* sebelum vs sesudah (28.4 ms turun ke 6.8 ms) dan memastikan tidak ada lagi frame yang melebihi batas 16.67 ms.
> 2. **DevTools Flame Chart Call Stack Analysis:** Memeriksa bahwa *call stack* `HomePageState.build` tidak lagi muncul saat interaksi lokal pada tile, dan memverifikasi bahwa `RepaintBoundary Cached Layer` aktif saat rendering.
> 3. **DevTools Memory Heap Snapshot:** Menguji navigasi bolak-balik 5x untuk membuktikan jumlah instance `TextEditingController` dan `ScrollController` tidak terakumulasi (bebas *leak*).
> 4. **Automated Unit & Widget Testing:** Memverifikasi fungsionalitas caching SWR, interceptor cache, dan isolasi repaint boundary melalui 11 suite unit test otomatis.

### 3. Trade-off apa yang Anda hadapi (misalnya kompleksitas kode vs performa)?
> **Jawaban:**  
> Trade-off utama terletak pada **jumlah berkas dan pemisahan state yang lebih banyak**:
> - Kode yang semula terkumpul dalam 1 berkas `home_page.dart` kini terbagi menjadi beberapa komponen modular (`HomeTab`, `HistoryTab`, `SettingsTab`, `ProfileTab`, `NotificationTile`, `CreateNotificationModal`).
> - Pembuatan custom interceptor dan in-memory cache pada repository menuntut manajemen invalidasi cache yang cermat (misalnya memastikan `_activeMemoryCache` segera disinkronkan saat notifikasi dibaca atau dihapus).
> - Namun, peningkatan kompleksitas struktural ini sejalan dengan prinsip **SOLID (Single Responsibility Principle)** dan **Clean Architecture**, sehingga menghasilkan basis kode yang jauh lebih mudah dirawat (*maintainable*), mudah diuji (*testable*), dan jauh lebih berperforma.

### 4. Kapan sebaiknya optimasi premature dihindari?
> **Jawaban:**  
> Optimasi prematur (*premature optimization*) sebaiknya dihindari ketika:
> 1. **Aplikasi masih dalam tahap eksplorasi prototipe/validasi konsep awal:** Fokus awal harus pada fungsionalitas bisnis dan validasi kebutuhan pengguna sebelum melakukan optimasi mikro.
> 2. **Belum ada bukti data profiling empiris:** Menambahkan `RepaintBoundary` atau caching kompleks pada widget sederhana yang jarang di-render ulang justru dapat menambah *overhead* memori dan kompleksitas kode tanpa memberikan manfaat terukur (ingat prinsip *"Measure first, optimize second"*).
> 3. **Mengorbankan keterbacaan kode (*code readability*) demi perolehan mikrodetik yang tidak tampak oleh mata manusia:** Optimasi harus diarahkan pada *bottleneck* nyata yang menyebabkan *jank* (melebihi 16.67 ms) atau pemborosan sumber daya perangkat.
