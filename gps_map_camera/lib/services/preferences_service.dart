import 'package:shared_preferences/shared_preferences.dart';

import '../models/camera_settings.dart';

class PreferencesService {
  static const _keyCustomNote = 'custom_note';
  static const _keyMapType = 'map_type';
  static const _keyAlbumName = 'album_name';
  static const _keyAutoSave = 'auto_save';
  static const _keyEmbedExif = 'embed_exif';
  static const _keyShowGpsBadge = 'show_gps_badge';

  Future<CameraSettings> load() async {
    final prefs = await SharedPreferences.getInstance();
    return CameraSettings(
      customNote: prefs.getString(_keyCustomNote) ?? CameraSettings.defaultNote,
      mapType: MapTypeMode.fromStorage(prefs.getString(_keyMapType)),
      albumName:
          prefs.getString(_keyAlbumName) ?? CameraSettings.defaultAlbumName,
      autoSave: prefs.getBool(_keyAutoSave) ?? false,
      embedExif: prefs.getBool(_keyEmbedExif) ?? true,
      showGpsBadge: prefs.getBool(_keyShowGpsBadge) ?? true,
    );
  }

  Future<void> save(CameraSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await Future.wait([
      prefs.setString(_keyCustomNote, settings.effectiveNote),
      prefs.setString(_keyMapType, settings.mapType.name),
      prefs.setString(_keyAlbumName, settings.effectiveAlbumName),
      prefs.setBool(_keyAutoSave, settings.autoSave),
      prefs.setBool(_keyEmbedExif, settings.embedExif),
      prefs.setBool(_keyShowGpsBadge, settings.showGpsBadge),
    ]);
  }
}
