import 'package:flutter/foundation.dart';

import '../utils/flag_utils.dart';

enum LocationAccessState {
  initializing,
  ready,
  serviceDisabled,
  permissionDenied,
  permissionDeniedForever,
  error,
}

enum GpsAccuracyLevel {
  unknown,
  high,
  medium,
  low,
}

@immutable
class GeoAddress {
  const GeoAddress({
    required this.header,
    required this.fullAddress,
    this.streetDetail = '',
    this.administrativeSuffix = '',
    this.isoCountryCode,
    this.isOfflineFallback = false,
  });

  final String header;
  final String fullAddress;

  /// Editable street-level prefix (nama jalan, gang, nomor rumah, patokan).
  final String streetDetail;

  /// Locked administrative suffix from GPS (kelurahan, kecamatan, kota, provinsi, kode pos, negara).
  final String administrativeSuffix;

  final String? isoCountryCode;
  final bool isOfflineFallback;

  String get flagEmoji => countryCodeToFlagEmoji(isoCountryCode);

  /// Combines [customStreetDetail] (or [streetDetail]) with the locked [administrativeSuffix].
  GeoAddress withStreetDetail(String newStreetDetail) {
    final cleanStreet = newStreetDetail.trim();
    final cleanSuffix = administrativeSuffix.trim();
    final combined = [
      if (cleanStreet.isNotEmpty) cleanStreet,
      if (cleanSuffix.isNotEmpty) cleanSuffix,
    ].join(', ');
    return GeoAddress(
      header: header,
      fullAddress: combined.isNotEmpty ? combined : cleanStreet,
      streetDetail: cleanStreet,
      administrativeSuffix: cleanSuffix,
      isoCountryCode: isoCountryCode,
      isOfflineFallback: isOfflineFallback,
    );
  }

  static const GeoAddress loading = GeoAddress(
    header: 'Mencari alamat lokasi...',
    fullAddress: 'Menunggu hasil reverse geocoding dari koordinat GPS.',
  );

  static const GeoAddress offline = GeoAddress(
    header: 'Mode Offline',
    fullAddress: 'Koneksi internet tidak tersedia. Koordinat & waktu tetap dicatat.',
    isOfflineFallback: true,
  );
}

@immutable
class GeoLocationData {
  const GeoLocationData({
    this.latitude,
    this.longitude,
    this.accuracyMeters,
    this.altitudeMeters,
    this.timestamp,
    this.address,
    this.isResolvingAddress = false,
    this.isOffline = false,
  });

  final double? latitude;
  final double? longitude;
  final double? accuracyMeters;
  final double? altitudeMeters;
  final DateTime? timestamp;
  final GeoAddress? address;
  final bool isResolvingAddress;
  final bool isOffline;

  bool get hasCoordinates => latitude != null && longitude != null;

  String get formattedCoordinates {
    if (!hasCoordinates) {
      return 'Lat -- Long --';
    }
    final lat = latitude!.toStringAsFixed(6);
    final lng = longitude!.toStringAsFixed(6);
    return 'Lat $lat° Long $lng°';
  }

  GpsAccuracyLevel get accuracyLevel {
    final acc = accuracyMeters;
    if (acc == null || acc <= 0) return GpsAccuracyLevel.unknown;
    if (acc <= 10) return GpsAccuracyLevel.high;
    if (acc <= 25) return GpsAccuracyLevel.medium;
    return GpsAccuracyLevel.low;
  }

  String get formattedAccuracy {
    final acc = accuracyMeters;
    if (acc == null || acc <= 0) return 'GPS';
    if (acc < 100) return '±${acc.round()} m';
    return '±${(acc / 1000).toStringAsFixed(1)} km';
  }

  String get displayHeader {
    if (address != null && address!.header.trim().isNotEmpty) {
      return address!.header;
    }
    if (!hasCoordinates) return 'Menunggu sinyal GPS...';
    if (isOffline) return 'Mode Offline';
    return 'Mencari alamat lokasi...';
  }

  String get displayFlag => address?.flagEmoji ?? '';

  String get displayFullAddress {
    if (address != null && address!.fullAddress.trim().isNotEmpty) {
      return address!.fullAddress;
    }
    if (!hasCoordinates) {
      return 'Pastikan GPS aktif dan berada di area terbuka untuk akurasi optimal.';
    }
    if (isOffline) {
      return 'Koneksi internet tidak tersedia. Koordinat GPS & waktu lokal tetap disimpan.';
    }
    return 'Memuat detail alamat lengkap...';
  }

  GeoLocationData copyWith({
    double? latitude,
    double? longitude,
    double? accuracyMeters,
    double? altitudeMeters,
    DateTime? timestamp,
    GeoAddress? address,
    bool? isResolvingAddress,
    bool? isOffline,
  }) {
    return GeoLocationData(
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      accuracyMeters: accuracyMeters ?? this.accuracyMeters,
      altitudeMeters: altitudeMeters ?? this.altitudeMeters,
      timestamp: timestamp ?? this.timestamp,
      address: address ?? this.address,
      isResolvingAddress: isResolvingAddress ?? this.isResolvingAddress,
      isOffline: isOffline ?? this.isOffline,
    );
  }
}
