import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Locale;

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:geocoding/geocoding.dart' as gc;
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;

import '../models/geo_location_data.dart';

class ReverseGeocodingResult {
  const ReverseGeocodingResult({
    this.address,
    this.isOffline = false,
  });

  final GeoAddress? address;
  final bool isOffline;
}

/// Resolves coordinates automatically into a structured, read-only address
/// matching the reference watermark layout (no API key or billing required).
///
/// Strategy:
/// 1. Short spatial cache: skips re-fetching when moved < 4 meters.
/// 2. Primary: native `geocoding` 5.x instance (`Locale('id', 'ID')`).
/// 3. Free fallback: OpenStreetMap Nominatim when native fails or lacks street/gang detail.
class GeocodingService {
  GeocodingService({
    gc.Geocoding? geocoding,
    http.Client? httpClient,
    this.minDistanceMeters = 4.0,
  }) : _geocoding =
           geocoding ?? gc.Geocoding(locale: const Locale('id', 'ID')),
       _httpClient = httpClient ?? http.Client();

  final gc.Geocoding _geocoding;
  final http.Client _httpClient;
  final double minDistanceMeters;

  double? _cachedLat;
  double? _cachedLng;
  GeoAddress? _cachedAddress;
  Future<ReverseGeocodingResult>? _inFlight;

  void clearCache() {
    _cachedLat = null;
    _cachedLng = null;
    _cachedAddress = null;
  }

  Future<ReverseGeocodingResult> resolve({
    required double latitude,
    required double longitude,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh &&
        _cachedAddress != null &&
        _cachedLat != null &&
        _cachedLng != null) {
      final moved = Geolocator.distanceBetween(
        _cachedLat!,
        _cachedLng!,
        latitude,
        longitude,
      );
      if (moved < minDistanceMeters) {
        return ReverseGeocodingResult(address: _cachedAddress);
      }
    }

    if (_inFlight != null && !forceRefresh) {
      return _inFlight!;
    }

    final future = _fetchAddress(latitude: latitude, longitude: longitude);
    _inFlight = future;
    try {
      return await future;
    } finally {
      if (identical(_inFlight, future)) {
        _inFlight = null;
      }
    }
  }

  Future<ReverseGeocodingResult> _fetchAddress({
    required double latitude,
    required double longitude,
  }) async {
    var sawNetworkError = false;

    // 1. Native platform geocoding (geocoding 5.x instance API).
    GeoAddress? nativeAddress;
    try {
      final placemarks = await _geocoding
          .placemarkFromCoordinates(latitude, longitude)
          .timeout(const Duration(seconds: 8));
      if (placemarks.isNotEmpty) {
        final address = formatPlacemark(placemarks.first);
        if (address.fullAddress.isNotEmpty) {
          nativeAddress = address;
          if (_hasRichStreetDetail(address.fullAddress)) {
            _updateCache(latitude, longitude, address);
            return ReverseGeocodingResult(address: address);
          }
        }
      }
    } on SocketException {
      sawNetworkError = true;
    } on TimeoutException {
      sawNetworkError = true;
    } catch (_) {
      // Fall through to Nominatim fallback.
    }

    // 2. Free OpenStreetMap Nominatim fallback if native failed or lacked gang/house detail.
    if (!sawNetworkError) {
      try {
        final nominatimAddress = await _fetchFromNominatim(latitude, longitude);
        if (nominatimAddress != null) {
          final chosen = _pickRicherAddress(nativeAddress, nominatimAddress);
          _updateCache(latitude, longitude, chosen);
          return ReverseGeocodingResult(address: chosen);
        }
      } on SocketException {
        sawNetworkError = true;
      } on TimeoutException {
        sawNetworkError = true;
      } catch (_) {
        // Keep native/offline fallback below.
      }
    }

    if (nativeAddress != null) {
      _updateCache(latitude, longitude, nativeAddress);
      return ReverseGeocodingResult(address: nativeAddress);
    }

    return ReverseGeocodingResult(
      address: _cachedAddress ?? (sawNetworkError ? GeoAddress.offline : null),
      isOffline: sawNetworkError,
    );
  }

  void _updateCache(double lat, double lng, GeoAddress address) {
    _cachedLat = lat;
    _cachedLng = lng;
    _cachedAddress = address;
  }

  @visibleForTesting
  static GeoAddress formatPlacemark(gc.Placemark p) {
    final headerParts = _dedupeParts([
      p.locality,
      p.subAdministrativeArea,
      p.administrativeArea,
      p.country,
    ]);

    final compactHeaderParts = <String>[];
    final districtOrCity = _firstNonEmpty([
      p.locality,
      p.subAdministrativeArea,
      p.subLocality,
    ]);
    if (districtOrCity != null) compactHeaderParts.add(districtOrCity);
    if (_isNonEmpty(p.administrativeArea)) {
      compactHeaderParts.add(p.administrativeArea!.trim());
    }
    if (_isNonEmpty(p.country)) {
      compactHeaderParts.add(p.country!.trim());
    }

    final header = compactHeaderParts.isNotEmpty
        ? _dedupeParts(compactHeaderParts).join(', ')
        : headerParts.join(', ');

    final provinceWithPostal = [
      p.administrativeArea?.trim(),
      p.postalCode?.trim(),
    ].where((e) => e != null && e.isNotEmpty).join(' ');

    // Split p.street on commas because on Android it often holds the entire
    // formatted address line (Address.getAddressLine(0)), which otherwise causes
    // subLocality/locality/city/province/postalCode/country to appear twice.
    final rawStreet = p.street?.trim() ?? '';
    final streetSegments = rawStreet
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    final streetLooksComplete = streetSegments.length >= 3;

    final thoroughfarePart = [p.thoroughfare, p.subThoroughfare]
        .where((e) => e != null && e.trim().isNotEmpty)
        .map((e) => e!.trim())
        .join(' ');

    final nameTrimmed = p.name?.trim() ?? '';
    final streetBaseForCheck = streetLooksComplete
        ? rawStreet.toLowerCase()
        : (rawStreet.isNotEmpty ? rawStreet : thoroughfarePart).toLowerCase();
    final nameHasExtraDetail = nameTrimmed.isNotEmpty &&
        (RegExp(r'\b(gg|gang|no\.?)\b').hasMatch(nameTrimmed.toLowerCase()) ||
            RegExp(r'\d+[a-z]?').hasMatch(nameTrimmed.toLowerCase())) &&
        !streetBaseForCheck.contains(nameTrimmed.toLowerCase());

    final knownAdminKeys = <String>{
      if (_isNonEmpty(p.subLocality)) _normalizeForDedupe(p.subLocality!),
      if (_isNonEmpty(p.locality)) _normalizeForDedupe(p.locality!),
      if (_isNonEmpty(p.subAdministrativeArea))
        _normalizeForDedupe(p.subAdministrativeArea!),
      if (_isNonEmpty(p.administrativeArea))
        _normalizeForDedupe(p.administrativeArea!),
      if (_isNonEmpty(p.country)) _normalizeForDedupe(p.country!),
    };

    late final String streetDetail;
    late final String administrativeSuffix;

    if (streetLooksComplete) {
      var adminStartIndex = streetSegments.length;
      for (var i = 0; i < streetSegments.length; i++) {
        final normSeg = _normalizeForDedupe(streetSegments[i]);
        final matchesAdmin = knownAdminKeys.any(
          (k) => normSeg == k || normSeg.startsWith('$k '),
        );
        if (matchesAdmin) {
          adminStartIndex = i;
          break;
        }
      }
      if (adminStartIndex == streetSegments.length && streetSegments.length >= 2) {
        adminStartIndex = 1;
      }

      final rawStreetSegments = streetSegments.take(adminStartIndex).toList();
      final streetParts = _dedupeParts([
        ...rawStreetSegments,
        if (nameHasExtraDetail) nameTrimmed,
      ]);
      final adminParts = _dedupeParts([
        ...streetSegments.skip(adminStartIndex),
        p.country,
      ]);
      streetDetail = streetParts.join(', ');
      administrativeSuffix = adminParts.join(', ');
    } else {
      final streetParts = _dedupeParts([
        rawStreet.isNotEmpty ? rawStreet : thoroughfarePart,
        if (nameHasExtraDetail) nameTrimmed,
      ]);
      final adminParts = _dedupeParts([
        p.subLocality,
        p.locality,
        p.subAdministrativeArea,
        provinceWithPostal.isEmpty ? null : provinceWithPostal,
        p.country,
      ]);
      streetDetail = streetParts.join(', ');
      administrativeSuffix = adminParts.join(', ');
    }

    final fullParts = _dedupeParts([
      if (streetDetail.isNotEmpty) streetDetail,
      if (administrativeSuffix.isNotEmpty) administrativeSuffix,
    ]);

    return GeoAddress(
      header: header.isEmpty ? 'Lokasi Terdeteksi' : header,
      fullAddress: fullParts.join(', '),
      streetDetail: streetDetail,
      administrativeSuffix: administrativeSuffix,
      isoCountryCode: p.isoCountryCode,
    );
  }

  Future<GeoAddress?> _fetchFromNominatim(
    double latitude,
    double longitude,
  ) async {
    final uri = Uri.https('nominatim.openstreetmap.org', '/reverse', {
      'format': 'jsonv2',
      'lat': latitude.toStringAsFixed(6),
      'lon': longitude.toStringAsFixed(6),
      'zoom': '18',
      'addressdetails': '1',
      'accept-language': 'id,en',
    });

    final response = await _httpClient
        .get(
          uri,
          headers: const {'User-Agent': 'GPSMapCameraFlutter/1.0'},
        )
        .timeout(const Duration(seconds: 8));
    if (response.statusCode != 200) return null;

    final json = jsonDecode(response.body) as Map<String, dynamic>;
    final addr = (json['address'] as Map<String, dynamic>?) ?? {};
    final displayName = json['display_name'] as String?;

    final district = _firstNonEmpty([
      addr['city_district'] as String?,
      addr['suburb'] as String?,
      addr['municipality'] as String?,
      addr['city'] as String?,
      addr['town'] as String?,
      addr['county'] as String?,
    ]);
    final province = addr['state'] as String?;
    final country = addr['country'] as String?;
    final countryCode = (addr['country_code'] as String?)?.toUpperCase();

    final header = _dedupeParts([district, province, country]).join(', ');
    final road = addr['road'] as String?;
    final houseNumber = addr['house_number'] as String?;
    final street = [
      road,
      if (houseNumber != null && houseNumber.isNotEmpty) 'No.$houseNumber',
    ].where((e) => e != null && e.trim().isNotEmpty).join(' ');

    final provinceWithPostal = [
      province,
      addr['postcode'] as String?,
    ].where((e) => e != null && e.trim().isNotEmpty).join(' ');

    final adminParts = _dedupeParts([
      addr['village'] as String?,
      addr['neighbourhood'] as String?,
      addr['city_district'] as String? ?? addr['suburb'] as String?,
      addr['city'] as String? ?? addr['county'] as String?,
      provinceWithPostal.isEmpty ? null : provinceWithPostal,
      country,
    ]).join(', ');

    final streetDetail = street.trim();
    final structuredFull = _dedupeParts([
      streetDetail.isEmpty ? null : streetDetail,
      adminParts.isEmpty ? null : adminParts,
    ]).join(', ');

    final full = structuredFull.isNotEmpty
        ? structuredFull
        : (displayName?.trim() ?? '');
    if (full.isEmpty) return null;

    return GeoAddress(
      header: header.isEmpty ? 'Lokasi Terdeteksi' : header,
      fullAddress: full,
      streetDetail: streetDetail,
      administrativeSuffix: adminParts.isNotEmpty ? adminParts : full,
      isoCountryCode: countryCode,
    );
  }

  static bool _hasRichStreetDetail(String address) {
    final lower = address.toLowerCase();
    return RegExp(r'\b(gg\.?|gang)\b').hasMatch(lower) &&
        RegExp(r'\bno\.?\s*\d+[a-z]?\b').hasMatch(lower);
  }

  static GeoAddress _pickRicherAddress(GeoAddress? a, GeoAddress b) {
    if (a == null) return b;
    int score(GeoAddress addr) {
      final lower = addr.fullAddress.toLowerCase();
      var s = 0;
      if (RegExp(r'\b(gg\.?|gang)\b').hasMatch(lower)) s += 3;
      if (RegExp(r'\b(no\.?\s*\d+[a-z]?)\b').hasMatch(lower)) s += 2;
      if (RegExp(r'\b(jl\.?|jalan)\b').hasMatch(lower)) s += 1;
      return s;
    }

    return score(b) > score(a) ? b : a;
  }

  static bool _isNonEmpty(String? value) =>
      value != null && value.trim().isNotEmpty;

  static String? _firstNonEmpty(List<String?> values) {
    for (final v in values) {
      if (_isNonEmpty(v)) return v!.trim();
    }
    return null;
  }

  static String _normalizeForDedupe(String value) {
    return value
        .toLowerCase()
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAll(RegExp(r'\bkec\.\s*'), 'kecamatan ')
        .replaceAll(RegExp(r'\bkel\.\s*'), 'kelurahan ')
        .replaceAll(RegExp(r'\bkab\.\s*'), 'kabupaten ')
        .replaceAll(RegExp(r'\bjl\.\s*'), 'jalan ')
        .replaceAll(RegExp(r'\bgg\.\s*'), 'gang ')
        .trim();
  }

  static List<String> _dedupeParts(List<String?> rawParts) {
    final result = <String>[];
    final seen = <String>{};
    for (final raw in rawParts) {
      if (!_isNonEmpty(raw)) continue;
      for (final segment in raw!.split(',')) {
        final trimmed = segment.trim();
        if (trimmed.isEmpty) continue;
        final key = _normalizeForDedupe(trimmed);
        if (seen.add(key)) {
          result.add(trimmed);
        }
      }
    }
    return result;
  }
}
