import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geocoding/geocoding.dart' as gc;
import 'package:gps_map_camera/models/camera_settings.dart';
import 'package:gps_map_camera/models/geo_location_data.dart';
import 'package:gps_map_camera/services/geocoding_service.dart';
import 'package:gps_map_camera/services/map_tile_service.dart';
import 'package:gps_map_camera/utils/date_time_formatter.dart';
import 'package:gps_map_camera/utils/flag_utils.dart';
import 'package:gps_map_camera/widgets/custom_note_sheet.dart';
import 'package:gps_map_camera/widgets/watermark_overlay.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('en_US');
  });

  group('countryCodeToFlagEmoji', () {
    test('converts valid ISO country codes to flag emojis', () {
      expect(countryCodeToFlagEmoji('ID'), '🇮🇩');
      expect(countryCodeToFlagEmoji('id'), '🇮🇩');
      expect(countryCodeToFlagEmoji('US'), '🇺🇸');
      expect(countryCodeToFlagEmoji('jp'), '🇯🇵');
    });

    test('returns empty string for invalid codes', () {
      expect(countryCodeToFlagEmoji(null), '');
      expect(countryCodeToFlagEmoji(''), '');
      expect(countryCodeToFlagEmoji('IND'), '');
      expect(countryCodeToFlagEmoji('12'), '');
    });
  });

  group('WatermarkDateFormatter', () {
    test('formats GMT offset with space per PRD example', () {
      expect(
        WatermarkDateFormatter.formatGmtOffset(const Duration(hours: 7)),
        'GMT +07:00',
      );
      expect(
        WatermarkDateFormatter.formatGmtOffset(
          const Duration(hours: -5, minutes: -30),
        ),
        'GMT -05:30',
      );
    });

    test('formats EXIF timestamps properly', () {
      final dt = DateTime(2026, 11, 11, 15, 56, 7);
      expect(
        WatermarkDateFormatter.formatExifTimestamp(dt),
        '2026:11:11 15:56:07',
      );
    });

    test('formats watermark date string in 12-hour AM/PM format', () {
      final dt = DateTime(2026, 11, 11, 15, 56);
      final formatted = WatermarkDateFormatter.format(dt);
      expect(formatted, startsWith('Wednesday, 11/11/2026 03:56 PM GMT '));
    });
  });

  group('GeoLocationData', () {
    test('formats coordinates to 6 decimal places', () {
      const data = GeoLocationData(
        latitude: -7.9419034,
        longitude: 112.6089621,
        accuracyMeters: 6.2,
      );
      expect(data.formattedCoordinates, 'Lat -7.941903° Long 112.608962°');
      expect(data.accuracyLevel, GpsAccuracyLevel.high);
      expect(data.formattedAccuracy, '±6 m');
    });

    test('handles missing coordinates gracefully', () {
      const data = GeoLocationData();
      expect(data.hasCoordinates, isFalse);
      expect(data.formattedCoordinates, 'Lat -- Long --');
      expect(data.accuracyLevel, GpsAccuracyLevel.unknown);
    });
  });

  group('GeocodingService.formatPlacemark', () {
    test('does not duplicate address parts when Android street has full line', () {
      const placemark = gc.Placemark(
        name: '970',
        street:
            'Jl. Mt. Haryono No.970, Dinoyo, Kec. Lowokwaru, Kota Malang, Jawa Timur 65144, Indonesia',
        subLocality: 'Dinoyo',
        locality: 'Kecamatan Lowokwaru',
        subAdministrativeArea: 'Kota Malang',
        administrativeArea: 'Jawa Timur',
        postalCode: '65144',
        country: 'Indonesia',
        isoCountryCode: 'ID',
      );

      final result = GeocodingService.formatPlacemark(placemark);

      expect(result.header, 'Kecamatan Lowokwaru, Jawa Timur, Indonesia');
      expect(result.streetDetail, 'Jl. Mt. Haryono No.970');
      expect(
        result.administrativeSuffix,
        'Dinoyo, Kec. Lowokwaru, Kota Malang, Jawa Timur 65144, Indonesia',
      );
      expect(
        result.fullAddress,
        'Jl. Mt. Haryono No.970, Dinoyo, Kec. Lowokwaru, Kota Malang, Jawa Timur 65144, Indonesia',
      );
      final updated = result.withStreetDetail('Jl. Mt. Haryono Gg. 6a No. 961a');
      expect(
        updated.fullAddress,
        'Jl. Mt. Haryono Gg. 6a No. 961a, Dinoyo, Kec. Lowokwaru, Kota Malang, Jawa Timur 65144, Indonesia',
      );
      expect('Indonesia'.allMatches(result.fullAddress).length, 1);
      expect('Dinoyo'.allMatches(result.fullAddress).length, 1);
      expect('Kota Malang'.allMatches(result.fullAddress).length, 1);
      expect('65144'.allMatches(result.fullAddress).length, 1);
    });
  });

  group('MapTileService', () {
    test('builds free tile URLs without requiring any API key', () {
      final service = MapTileService();
      expect(
        service.tileUrl(MapTypeMode.satellite, 17, 106540, 68410),
        contains('arcgisonline.com/ArcGIS/rest/services/World_Imagery'),
      );
      expect(
        service.tileUrl(MapTypeMode.roadmap, 17, 106540, 68410),
        contains('tile.openstreetmap.org/17/106540/68410.png'),
      );
      expect(
        service.tileUrl(MapTypeMode.terrain, 17, 106540, 68410),
        contains('tile.opentopomap.org/17/106540/68410.png'),
      );
    });
  });

  group('WatermarkOverlay widget', () {
    testWidgets('renders read-only address and editable note matching PRD', (
      tester,
    ) async {
      const location = GeoLocationData(
        latitude: -7.941903,
        longitude: 112.608962,
        accuracyMeters: 5,
        address: GeoAddress(
          header: 'Kecamatan Lowokwaru, Jawa Timur, Indonesia',
          fullAddress:
              'Jl. Mt. Haryono Gg. 6a No.960, Dinoyo, Kec. Lowokwaru, Kota Malang, Jawa Timur 65144, Indonesia',
          isoCountryCode: 'ID',
        ),
      );

      var noteTapped = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            backgroundColor: Colors.grey,
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: WatermarkOverlay(
                  location: location,
                  dateTime: DateTime(2026, 11, 11, 15, 56),
                  note: CameraSettings.defaultNote,
                  onTapNote: () => noteTapped = true,
                ),
              ),
            ),
          ),
        ),
      );

      expect(find.text('GPS Map Camera'), findsOneWidget);
      expect(
        find.textContaining('Kecamatan Lowokwaru, Jawa Timur, Indonesia 🇮🇩'),
        findsOneWidget,
      );
      final addressText = tester.widget<Text>(
        find.textContaining('Jl. Mt. Haryono Gg. 6a'),
      );
      expect(addressText.maxLines, isNull);
      expect(addressText.overflow, isNot(TextOverflow.ellipsis));
      expect(addressText.data, endsWith('Indonesia'));
      expect(find.text('Lat -7.941903° Long 112.608962°'), findsOneWidget);
      expect(
        find.textContaining('Wednesday, 11/11/2026 03:56 PM GMT '),
        findsOneWidget,
      );
      expect(find.text('Note : Captured by GPS Map Camera'), findsOneWidget);

      await tester.tap(find.text('Note : Captured by GPS Map Camera'));
      expect(noteTapped, isTrue);
    });

    testWidgets('renders offline placeholder cleanly without crashing', (
      tester,
    ) async {
      const location = GeoLocationData(
        latitude: -7.941903,
        longitude: 112.608962,
        isOffline: true,
        address: GeoAddress.offline,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 360,
                child: WatermarkOverlay(
                  location: location,
                  dateTime: DateTime(2026, 11, 11, 15, 56),
                  note: 'Survei Offline',
                  isMapOffline: true,
                ),
              ),
            ),
          ),
        ),
      );

      expect(find.text('OFFLINE'), findsOneWidget);
      expect(find.text('Mode Offline'), findsOneWidget);
      expect(find.text('Note : Survei Offline'), findsOneWidget);
    });
  });

  group('CustomNoteSheet widget', () {
    testWidgets('does not overflow on compact screen with keyboard inset', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      tester.view.viewInsets = const FakeViewPadding(bottom: 340);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewInsets);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => showCustomNoteSheet(
                  context,
                  currentNote: CameraSettings.defaultNote,
                ),
                child: const Text('Open Note'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Note'));
      await tester.pumpAndSettle();

      expect(find.text('Catatan Watermark (Note)'), findsOneWidget);
      expect(find.text('Simpan Note'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('EditStreetDetailSheet widget', () {
    testWidgets('locks administrative suffix and updates only street detail', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      tester.view.viewInsets = const FakeViewPadding(bottom: 340);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewInsets);

      EditStreetDetailResult? result;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  result = await showEditStreetDetailSheet(
                    context,
                    currentStreetDetail: 'Jl. Mt. Haryono No.970',
                    lockedAdminSuffix:
                        'Dinoyo, Kec. Lowokwaru, Kota Malang, Jawa Timur 65144, Indonesia',
                    isManualOverride: false,
                  );
                },
                child: const Text('Edit Street'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Edit Street'));
      await tester.pumpAndSettle();

      expect(find.text('Lengkapi Jalan / Gang / No. Rumah'), findsOneWidget);
      expect(find.text('Wilayah Terkunci (Otomatis GPS)'), findsOneWidget);
      expect(
        find.text(
          'Dinoyo, Kec. Lowokwaru, Kota Malang, Jawa Timur 65144, Indonesia',
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);

      await tester.enterText(
        find.byType(TextField),
        'Jl. Mt. Haryono Gg. 6a No. 961a',
      );
      await tester.tap(find.text('Terapkan'));
      await tester.pumpAndSettle();

      expect(result?.streetDetail, 'Jl. Mt. Haryono Gg. 6a No. 961a');
      expect(result?.resetToAuto, isFalse);
    });
  });
}
