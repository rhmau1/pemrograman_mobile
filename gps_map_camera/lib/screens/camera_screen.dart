import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart' hide ServiceStatus;

import '../models/camera_settings.dart';
import '../models/geo_location_data.dart';
import '../services/gallery_service.dart';
import '../services/geocoding_service.dart';
import '../services/location_service.dart';
import '../services/map_tile_service.dart';
import '../services/preferences_service.dart';
import '../services/watermark_composer.dart';
import '../widgets/camera_controls.dart';
import '../widgets/custom_note_sheet.dart';
import '../widgets/status_banner.dart';
import '../widgets/watermark_overlay.dart';
import 'album_gallery_screen.dart';
import 'preview_screen.dart';
import 'settings_screen.dart';

class CameraScreen extends StatefulWidget {
  const CameraScreen({super.key});

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen>
    with WidgetsBindingObserver {
  final PreferencesService _prefsService = PreferencesService();
  final LocationService _locationService = LocationService();
  final GeocodingService _geocodingService = GeocodingService();
  final MapTileService _mapTileService = MapTileService();
  final GalleryService _galleryService = GalleryService();

  // Camera state.
  List<CameraDescription> _cameras = [];
  CameraController? _cameraController;
  int _selectedCameraIndex = 0;
  FlashMode _flashMode = FlashMode.off;
  bool _isCameraInitializing = true;
  bool _cameraPermissionDenied = false;
  bool _cameraPermissionPermanentlyDenied = false;
  String? _cameraError;

  // Settings & location state.
  CameraSettings _settings = const CameraSettings();
  LocationAccessState _locationState = LocationAccessState.initializing;
  GeoLocationData _locationData = const GeoLocationData();
  StreamSubscription<Position>? _positionSub;
  StreamSubscription<ServiceStatus>? _serviceStatusSub;
  bool _isRefreshingLocation = false;
  DateTime? _lastBestFixTime;
  String? _customStreetOverride;
  double? _customStreetOriginLat;
  double? _customStreetOriginLng;

  // Map thumbnail state.
  Uint8List? _mapBytes;
  String _mapAttribution = '';
  bool _isMapLoading = false;
  bool _isMapOffline = false;

  // Live clock for watermark timestamp.
  DateTime _currentTime = DateTime.now();
  Timer? _clockTimer;

  // Capture / compositing state.
  bool _isCapturing = false;
  String? _lastPhotoPath;
  _PendingComposeJob? _composeJob;
  final GlobalKey _composeBoundaryKey = GlobalKey();

  bool get _isFrontCamera {
    if (_cameras.isEmpty || _selectedCameraIndex >= _cameras.length) {
      return false;
    }
    return _cameras[_selectedCameraIndex].lensDirection ==
        CameraLensDirection.front;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startClock();
    _bootstrap();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _clockTimer?.cancel();
    _positionSub?.cancel();
    _serviceStatusSub?.cancel();
    _cameraController?.dispose();
    _locationService.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final controller = _cameraController;
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      if (controller != null && controller.value.isInitialized) {
        controller.dispose();
        _cameraController = null;
      }
    } else if (state == AppLifecycleState.resumed) {
      if (!_cameraPermissionDenied && _cameraController == null) {
        _initCamera();
      }
      if (_locationState != LocationAccessState.ready) {
        _initLocation();
      }
    }
  }

  void _startClock() {
    _clockTimer?.cancel();
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      final now = DateTime.now();
      if (mounted && now.minute != _currentTime.minute) {
        setState(() => _currentTime = now);
      } else {
        _currentTime = now;
      }
    });
  }

  Future<void> _bootstrap() async {
    final loadedSettings = await _prefsService.load();
    if (!mounted) return;
    setState(() => _settings = loadedSettings);

    // Run camera & GPS initialization in parallel per PRD NFR performance.
    await Future.wait([
      _initCamera(),
      _initLocation(),
      _loadLatestAlbumThumbnail(),
    ]);
  }

  Future<void> _loadLatestAlbumThumbnail() async {
    if (!Platform.isAndroid) return;
    final hasPerm =
        (await Permission.photos.isGranted) ||
        (await Permission.storage.isGranted);
    if (!hasPerm) return;

    final photos = await _galleryService.getAlbumPhotos(
      _settings.effectiveAlbumName,
    );
    if (!mounted || photos.isEmpty) return;
    setState(() => _lastPhotoPath = photos.first.path);
  }

  Future<void> _openAlbumGallery() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AlbumGalleryScreen(
          albumName: _settings.effectiveAlbumName,
          galleryService: _galleryService,
        ),
      ),
    );
    if (mounted) {
      await _loadLatestAlbumThumbnail();
    }
  }

  Future<void> _initCamera() async {
    if (!mounted) return;
    setState(() {
      _isCameraInitializing = true;
      _cameraError = null;
    });

    try {
      var camStatus = await Permission.camera.status;
      if (!camStatus.isGranted) {
        camStatus = await Permission.camera.request();
      }

      if (!camStatus.isGranted) {
        if (!mounted) return;
        setState(() {
          _isCameraInitializing = false;
          _cameraPermissionDenied = true;
          _cameraPermissionPermanentlyDenied = camStatus.isPermanentlyDenied;
        });
        return;
      }

      _cameraPermissionDenied = false;
      _cameraPermissionPermanentlyDenied = false;

      if (_cameras.isEmpty) {
        _cameras = await availableCameras();
        if (_cameras.isEmpty) {
          if (!mounted) return;
          setState(() {
            _isCameraInitializing = false;
            _cameraError = 'Tidak ada kamera yang terdeteksi pada perangkat ini.';
          });
          return;
        }
        // Prefer rear camera by default.
        final backIndex = _cameras.indexWhere(
          (c) => c.lensDirection == CameraLensDirection.back,
        );
        _selectedCameraIndex = backIndex >= 0 ? backIndex : 0;
      }

      final previous = _cameraController;
      _cameraController = null;
      await previous?.dispose();

      final controller = CameraController(
        _cameras[_selectedCameraIndex],
        ResolutionPreset.high,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.jpeg,
      );

      await controller.initialize();
      try {
        await controller.setFlashMode(
          _isFrontCamera ? FlashMode.off : _flashMode,
        );
      } catch (_) {
        _flashMode = FlashMode.off;
      }

      if (!mounted) {
        await controller.dispose();
        return;
      }

      setState(() {
        _cameraController = controller;
        _isCameraInitializing = false;
      });
    } on CameraException catch (e) {
      if (!mounted) return;
      final denied = e.code.toLowerCase().contains('access');
      setState(() {
        _isCameraInitializing = false;
        _cameraPermissionDenied = denied;
        _cameraError = e.description ?? 'Gagal menginisialisasi kamera.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isCameraInitializing = false;
        _cameraError = 'Gagal menginisialisasi kamera: $e';
      });
    }
  }

  Future<void> _initLocation({bool forceRefresh = false}) async {
    if (!mounted) return;
    setState(() {
      _isRefreshingLocation = true;
      if (_locationState != LocationAccessState.ready) {
        _locationState = LocationAccessState.initializing;
      }
    });

    _serviceStatusSub ??= _locationService.watchServiceStatus().listen((
      status,
    ) {
      if (!mounted) return;
      if (status == ServiceStatus.disabled) {
        setState(() => _locationState = LocationAccessState.serviceDisabled);
      } else if (status == ServiceStatus.enabled) {
        _initLocation();
      }
    });

    final access = await _locationService.ensureAccess();
    if (!mounted) return;

    if (access != LocationAccessState.ready) {
      setState(() {
        _locationState = access;
        _isRefreshingLocation = false;
      });
      return;
    }

    setState(() => _locationState = LocationAccessState.ready);

    // Show last-known fix immediately (unless manually refreshing), then always
    // request a fresh high-accuracy GPS fix so we don't stay stuck on a coarse cache.
    if (!forceRefresh) {
      final cached = await _locationService.getLastKnownPosition();
      if (mounted && cached != null) {
        _onNewPosition(cached);
      }
    }

    final fresh = await _locationService.getCurrentFreshPosition();
    if (mounted && fresh != null) {
      _onNewPosition(fresh, forceRefresh: forceRefresh);
    }

    await _positionSub?.cancel();
    _positionSub = _locationService.watchPosition().listen(
      (position) {
        if (!mounted) return;
        _onNewPosition(position);
      },
      onError: (_) {
        if (!mounted) return;
        setState(() => _locationState = LocationAccessState.error);
      },
    );

    if (mounted) {
      setState(() => _isRefreshingLocation = false);
    }
  }

  Future<void> _onNewPosition(
    Position position, {
    bool forceRefresh = false,
  }) async {
    // Ignore sudden coarse indoor jumps if we recently locked a much better GPS fix.
    final prevAcc = _locationData.accuracyMeters;
    final lastFix = _lastBestFixTime;
    if (!forceRefresh &&
        prevAcc != null &&
        prevAcc <= 15 &&
        position.accuracy > prevAcc * 2.2 &&
        lastFix != null &&
        DateTime.now().difference(lastFix) < const Duration(seconds: 25)) {
      return;
    }

    if (prevAcc == null || position.accuracy <= prevAcc + 2) {
      _lastBestFixTime = DateTime.now();
    }

    // Auto-clear custom street/number override if the user moves > 80m away.
    if (_customStreetOverride != null &&
        _customStreetOriginLat != null &&
        _customStreetOriginLng != null) {
      final moved = _locationService.distanceMeters(
        _customStreetOriginLat!,
        _customStreetOriginLng!,
        position.latitude,
        position.longitude,
      );
      if (moved > 80) {
        _customStreetOverride = null;
        _customStreetOriginLat = null;
        _customStreetOriginLng = null;
      }
    }

    setState(() {
      _locationData = _locationData.copyWith(
        latitude: position.latitude,
        longitude: position.longitude,
        accuracyMeters: position.accuracy,
        altitudeMeters: position.altitude,
        timestamp: position.timestamp,
      );
    });

    // Resolve address & static satellite map thumbnail in parallel!
    await Future.wait([
      _resolveAddress(
        position.latitude,
        position.longitude,
        forceRefresh: forceRefresh,
      ),
      _fetchMapThumbnail(position.latitude, position.longitude),
    ]);
  }

  Future<void> _resolveAddress(
    double lat,
    double lng, {
    bool forceRefresh = false,
  }) async {
    setState(() {
      _locationData = _locationData.copyWith(isResolvingAddress: true);
    });

    final result = await _geocodingService.resolve(
      latitude: lat,
      longitude: lng,
      forceRefresh: forceRefresh,
    );
    if (!mounted) return;

    var resolved = result.address ?? _locationData.address;
    if (resolved != null &&
        !resolved.isOfflineFallback &&
        _customStreetOverride != null) {
      resolved = resolved.withStreetDetail(_customStreetOverride!);
    }

    setState(() {
      _locationData = _locationData.copyWith(
        address: resolved,
        isResolvingAddress: false,
        isOffline: result.isOffline,
      );
    });
  }

  Future<void> _fetchMapThumbnail(double lat, double lng) async {
    if (!mounted) return;
    setState(() => _isMapLoading = true);

    final result = await _mapTileService.fetchThumbnail(
      latitude: lat,
      longitude: lng,
      mapType: _settings.mapType,
    );
    if (!mounted) return;

    setState(() {
      _isMapLoading = false;
      _isMapOffline = result.isOffline;
      if (result.imageBytes != null) {
        _mapBytes = result.imageBytes;
        _mapAttribution = result.attribution;
      }
    });
  }

  Future<void> _toggleFlash() async {
    final controller = _cameraController;
    if (controller == null || !controller.value.isInitialized) return;
    if (_isFrontCamera) {
      _showSnack('Flash tidak tersedia pada kamera depan.');
      return;
    }

    const cycle = [
      FlashMode.off,
      FlashMode.auto,
      FlashMode.always,
      FlashMode.torch,
    ];
    final next = cycle[(cycle.indexOf(_flashMode) + 1) % cycle.length];

    try {
      await controller.setFlashMode(next);
      if (mounted) {
        setState(() => _flashMode = next);
      }
    } catch (_) {
      _showSnack('Mode flash tersebut tidak didukung perangkat ini.');
    }
  }

  Future<void> _switchCamera() async {
    if (_cameras.length < 2 || _isCapturing) return;
    _selectedCameraIndex = (_selectedCameraIndex + 1) % _cameras.length;
    await _initCamera();
  }

  Future<void> _editCustomNote() async {
    final updated = await showCustomNoteSheet(
      context,
      currentNote: _settings.effectiveNote,
    );
    if (updated == null || !mounted) return;

    final nextSettings = _settings.copyWith(customNote: updated);
    setState(() => _settings = nextSettings);
    await _prefsService.save(nextSettings);
  }

  Future<void> _editStreetDetail() async {
    final currentAddress = _locationData.address;
    if (currentAddress == null ||
        !_locationData.hasCoordinates ||
        currentAddress.isOfflineFallback) {
      return;
    }

    final result = await showEditStreetDetailSheet(
      context,
      currentStreetDetail: _customStreetOverride ?? currentAddress.streetDetail,
      lockedAdminSuffix: currentAddress.administrativeSuffix,
      isManualOverride: _customStreetOverride != null,
    );
    if (result == null || !mounted) return;

    if (result.resetToAuto) {
      _customStreetOverride = null;
      _customStreetOriginLat = null;
      _customStreetOriginLng = null;
      _geocodingService.clearCache();
      await _resolveAddress(
        _locationData.latitude!,
        _locationData.longitude!,
        forceRefresh: true,
      );
      return;
    }

    final streetText = result.streetDetail?.trim();
    if (streetText == null || streetText.isEmpty) return;

    setState(() {
      _customStreetOverride = streetText;
      _customStreetOriginLat = _locationData.latitude;
      _customStreetOriginLng = _locationData.longitude;
      _locationData = _locationData.copyWith(
        address: currentAddress.withStreetDetail(streetText),
      );
    });
  }

  Future<void> _openSettings() async {
    final updated = await Navigator.of(context).push<CameraSettings>(
      MaterialPageRoute(
        builder: (_) => SettingsScreen(initialSettings: _settings),
      ),
    );
    if (updated == null || !mounted) return;

    final mapChanged = updated.mapType != _settings.mapType;
    setState(() => _settings = updated);
    await _prefsService.save(updated);

    if (mapChanged && _locationData.hasCoordinates) {
      _mapTileService.clearCache();
      await _fetchMapThumbnail(
        _locationData.latitude!,
        _locationData.longitude!,
      );
    }
  }

  Future<void> _handleTapGpsPill() async {
    if (_locationState == LocationAccessState.serviceDisabled) {
      await _locationService.openLocationSettings();
      return;
    }
    if (_locationState == LocationAccessState.permissionDeniedForever) {
      await _locationService.openAppSettings();
      return;
    }
    await _initLocation(forceRefresh: true);
  }

  Future<void> _capturePhoto() async {
    final controller = _cameraController;
    if (controller == null ||
        !controller.value.isInitialized ||
        controller.value.isTakingPicture ||
        _isCapturing) {
      return;
    }

    setState(() => _isCapturing = true);
    File? rawFile;

    try {
      final capturedAt = DateTime.now();
      final locationSnapshot = _locationData;
      final mapBytesSnapshot = _mapBytes;
      final mapAttrSnapshot = _mapAttribution;
      final isOfflineSnapshot = _isMapOffline || _locationData.isOffline;
      final noteSnapshot = _settings.effectiveNote;
      final frontMirrored = _isFrontCamera;

      final xFile = await controller.takePicture();
      rawFile = File(xFile.path);
      final rawBytes = await rawFile.readAsBytes();

      // Decode natural image dimensions so the watermarked output preserves exact orientation.
      final codec = await ui.instantiateImageCodec(rawBytes);
      final frame = await codec.getNextFrame();
      final rawAspectRatio = frame.image.width / frame.image.height;
      frame.image.dispose();
      codec.dispose();

      // Mount off-screen compositing widget containing the captured photo + watermark card.
      if (!mounted) return;
      setState(() {
        _composeJob = _PendingComposeJob(
          rawBytes: rawBytes,
          aspectRatio: rawAspectRatio,
          capturedAt: capturedAt,
          location: locationSnapshot,
          note: noteSnapshot,
          mapBytes: mapBytesSnapshot,
          mapAttribution: mapAttrSnapshot,
          isOffline: isOfflineSnapshot,
          mirrorHorizontal: frontMirrored,
        );
      });

      // Wait for Image.memory to decode and paint inside the RepaintBoundary.
      if (!mounted) return;
      await precacheImage(MemoryImage(rawBytes), context);
      await WidgetsBinding.instance.endOfFrame;
      await WidgetsBinding.instance.endOfFrame;

      final composed = await WatermarkComposer.captureAndSave(
        boundaryKey: _composeBoundaryKey,
        capturedAt: capturedAt,
        location: locationSnapshot,
        embedExif: _settings.embedExif,
      );

      var autoSaved = false;
      if (_settings.autoSave) {
        final saveResult = await _galleryService.saveImageFile(
          composed.filePath,
          albumName: _settings.effectiveAlbumName,
        );
        autoSaved = saveResult.success;
        if (mounted) {
          _showSnack(
            saveResult.message,
            isError: !saveResult.success,
          );
        }
      }

      if (!mounted) return;
      setState(() {
        _composeJob = null;
        _isCapturing = false;
        _lastPhotoPath = composed.filePath;
      });

      final savedOnPreview = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) => PreviewScreen(
            photo: composed,
            albumName: _settings.effectiveAlbumName,
            galleryService: _galleryService,
            initiallySaved: autoSaved,
          ),
        ),
      );

      if (savedOnPreview == true && mounted) {
        setState(() => _lastPhotoPath = composed.filePath);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _composeJob = null;
          _isCapturing = false;
        });
        _showSnack('Gagal mengambil foto: $e', isError: true);
      }
    } finally {
      try {
        if (rawFile != null && await rawFile.exists()) {
          await rawFile.delete();
        }
      } catch (_) {
        // Ignore temp file cleanup failure.
      }
    }
  }

  void _showSnack(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? const Color(0xFFB91C1C) : null,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_cameraPermissionDenied) {
      return Scaffold(
        body: FullScreenErrorState(
          icon: Icons.no_photography_outlined,
          title: 'Izin Kamera Diperlukan',
          message:
              'GPS Map Camera membutuhkan akses kamera untuk menampilkan pratinjau langsung dan mengambil foto geotag.',
          primaryLabel: _cameraPermissionPermanentlyDenied
              ? 'Buka Pengaturan'
              : 'Izinkan Kamera',
          onPrimaryAction: () async {
            if (_cameraPermissionPermanentlyDenied) {
              await openAppSettings();
            } else {
              await _initCamera();
            }
          },
          secondaryLabel: 'Coba Lagi',
          onSecondaryAction: _initCamera,
        ),
      );
    }

    if (_cameraError != null && !_isCameraInitializing) {
      return Scaffold(
        body: FullScreenErrorState(
          icon: Icons.videocam_off_outlined,
          title: 'Kamera Tidak Tersedia',
          message: _cameraError!,
          primaryLabel: 'Coba Lagi',
          onPrimaryAction: _initCamera,
        ),
      );
    }

    final controller = _cameraController;
    final isReady = controller != null && controller.value.isInitialized;

    return Scaffold(
      backgroundColor: Colors.black,
      resizeToAvoidBottomInset: false,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Offscreen compositing stage behind the opaque camera layer so Flutter
          // always paints the RepaintBoundary cleanly without clipping/culling.
          if (_composeJob != null)
            Positioned(
              left: 0,
              top: 0,
              child: IgnorePointer(
                child: _OffscreenComposeStage(
                  boundaryKey: _composeBoundaryKey,
                  job: _composeJob!,
                ),
              ),
            ),

          // Opaque black backing above the compose stage.
          const ColoredBox(color: Colors.black),

          // Live full-screen camera preview.
          if (isReady)
            _FullScreenCameraPreview(controller: controller)
          else
            const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(color: Colors.white),
                  SizedBox(height: 14),
                  Text(
                    'Menyiapkan kamera...',
                    style: TextStyle(color: Colors.white70, fontSize: 13.5),
                  ),
                ],
              ),
            ),

          // Subtle top & bottom gradient scrims for readability of controls.
          const IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.center,
                  colors: [Color(0x88000000), Colors.transparent],
                  stops: [0.0, 0.3],
                ),
              ),
            ),
          ),

          // Main SafeArea UI overlay (prevents clipping on notch / gesture bar).
          SafeArea(
            child: Column(
              children: [
                // Top toolbar.
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
                  child: CameraTopBar(
                    flashMode: _flashMode,
                    onToggleFlash: _toggleFlash,
                    locationState: _locationState,
                    locationData: _locationData,
                    isRefreshingLocation: _isRefreshingLocation,
                    showGpsBadge: _settings.showGpsBadge,
                    onTapGpsStatus: _handleTapGpsPill,
                    onOpenSettings: _openSettings,
                    onRefreshLocation: () => _initLocation(forceRefresh: true),
                  ),
                ),

                // Contextual inline status banner for GPS off / denied / offline.
                _buildStatusBanner(),

                const Spacer(),

                // Real-time watermark overlay card (matches rumah tampak depan.pdf).
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: WatermarkOverlay(
                    location: _locationData,
                    dateTime: _currentTime,
                    note: _settings.effectiveNote,
                    mapBytes: _mapBytes,
                    mapAttribution: _mapAttribution,
                    isMapLoading: _isMapLoading,
                    isMapOffline: _isMapOffline,
                    onTapNote: _editCustomNote,
                    onTapAddress:
                        (_locationData.hasCoordinates &&
                            _locationData.address != null &&
                            !_locationData.address!.isOfflineFallback)
                        ? _editStreetDetail
                        : null,
                  ),
                ),

                // Bottom shutter / switch / gallery controls.
                CameraBottomBar(
                  isCapturing: _isCapturing,
                  canSwitchCamera: _cameras.length > 1,
                  lastPhotoPath: _lastPhotoPath,
                  onCapture: _capturePhoto,
                  onSwitchCamera: _switchCamera,
                  onOpenGallery: _openAlbumGallery,
                ),
              ],
            ),
          ),

          // Subtle capturing progress overlay.
          if (_isCapturing)
            Container(
              color: Colors.black.withValues(alpha: 0.45),
              child: const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(color: Colors.white),
                    SizedBox(height: 12),
                    Text(
                      'Memproses watermark foto...',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildStatusBanner() {
    final banner = switch (_locationState) {
      LocationAccessState.serviceDisabled => StatusActionBanner(
        icon: Icons.location_off_rounded,
        message: 'Layanan GPS nonaktif. Aktifkan lokasi agar koordinat tercatat.',
        actionLabel: 'Aktifkan GPS',
        onAction: _locationService.openLocationSettings,
        accentColor: const Color(0xFFF87171),
      ),
      LocationAccessState.permissionDenied => StatusActionBanner(
        icon: Icons.location_disabled_rounded,
        message: 'Izin lokasi diperlukan untuk mengambil koordinat & alamat.',
        actionLabel: 'Izinkan',
        onAction: _initLocation,
      ),
      LocationAccessState.permissionDeniedForever => StatusActionBanner(
        icon: Icons.settings_outlined,
        message: 'Izin lokasi ditolak permanen. Buka Pengaturan untuk mengizinkan.',
        actionLabel: 'Pengaturan',
        onAction: _locationService.openAppSettings,
        accentColor: const Color(0xFFF87171),
      ),
      LocationAccessState.ready when _locationData.isOffline || _isMapOffline =>
        StatusActionBanner(
          icon: Icons.wifi_off_rounded,
          message:
              'Mode offline: koordinat GPS & waktu tetap dicatat tanpa peta/alamat online.',
          actionLabel: 'Coba Lagi',
          onAction: () => _initLocation(forceRefresh: true),
        ),
      _ => null,
    };

    if (banner == null) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 0),
      child: banner,
    );
  }
}

class _FullScreenCameraPreview extends StatelessWidget {
  const _FullScreenCameraPreview({required this.controller});

  final CameraController controller;

  @override
  Widget build(BuildContext context) {
    final previewSize = controller.value.previewSize;
    if (previewSize == null) {
      return CameraPreview(controller);
    }

    // CameraPreview reports landscape dimensions; swap for portrait viewport.
    final media = MediaQuery.of(context);
    final isPortrait = media.orientation == Orientation.portrait;
    final width = isPortrait ? previewSize.height : previewSize.width;
    final height = isPortrait ? previewSize.width : previewSize.height;

    return ClipRect(
      child: OverflowBox(
        alignment: Alignment.center,
        child: FittedBox(
          fit: BoxFit.cover,
          child: SizedBox(
            width: width,
            height: height,
            child: CameraPreview(controller),
          ),
        ),
      ),
    );
  }
}

class _PendingComposeJob {
  const _PendingComposeJob({
    required this.rawBytes,
    required this.aspectRatio,
    required this.capturedAt,
    required this.location,
    required this.note,
    required this.mirrorHorizontal,
    this.mapBytes,
    this.mapAttribution = '',
    this.isOffline = false,
  });

  final Uint8List rawBytes;
  final double aspectRatio;
  final DateTime capturedAt;
  final GeoLocationData location;
  final String note;
  final Uint8List? mapBytes;
  final String mapAttribution;
  final bool isOffline;
  final bool mirrorHorizontal;
}

class _OffscreenComposeStage extends StatelessWidget {
  const _OffscreenComposeStage({
    required this.boundaryKey,
    required this.job,
  });

  final GlobalKey boundaryKey;
  final _PendingComposeJob job;

  @override
  Widget build(BuildContext context) {
    // Fixed logical base width (480px); WatermarkComposer scales pixelRatio up
    // to ~2160px on the long edge so text and map are ultra crisp when zoomed.
    const double baseWidth = 480.0;
    final safeAspect = job.aspectRatio.clamp(0.45, 2.2);
    final height = baseWidth / safeAspect;
    final isLandscape = safeAspect > 1.05;
    final watermarkMargin = baseWidth * (isLandscape ? 0.025 : 0.03);

    Widget photoWidget = Image.memory(
      job.rawBytes,
      fit: BoxFit.cover,
      filterQuality: FilterQuality.high,
      gaplessPlayback: true,
    );

    if (job.mirrorHorizontal) {
      photoWidget = Transform(
        alignment: Alignment.center,
        transform: Matrix4.rotationY(math.pi),
        child: photoWidget,
      );
    }

    return RepaintBoundary(
      key: boundaryKey,
      child: SizedBox(
        width: baseWidth,
        height: height,
        child: Stack(
          fit: StackFit.expand,
          children: [
            photoWidget,
            Positioned(
              left: watermarkMargin,
              right: watermarkMargin,
              bottom: watermarkMargin,
              child: WatermarkOverlay(
                location: job.location,
                dateTime: job.capturedAt,
                note: job.note,
                mapBytes: job.mapBytes,
                mapAttribution: job.mapAttribution,
                isMapOffline: job.isOffline,
                scale: isLandscape ? 0.88 : 1.0,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
