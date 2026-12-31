enum MapTypeMode {
  satellite('Satelit'),
  roadmap('Peta Jalan'),
  terrain('Topografi');

  const MapTypeMode(this.label);

  final String label;

  static MapTypeMode fromStorage(String? raw) {
    return MapTypeMode.values.firstWhere(
      (mode) => mode.name == raw,
      orElse: () => MapTypeMode.satellite,
    );
  }
}

class CameraSettings {
  const CameraSettings({
    this.customNote = defaultNote,
    this.mapType = MapTypeMode.satellite,
    this.albumName = defaultAlbumName,
    this.autoSave = false,
    this.embedExif = true,
    this.showGpsBadge = true,
  });

  static const String defaultNote = 'Captured by GPS Map Camera';
  static const String defaultAlbumName = 'GPS Map Camera';

  final String customNote;
  final MapTypeMode mapType;
  final String albumName;
  final bool autoSave;
  final bool embedExif;
  final bool showGpsBadge;

  String get effectiveNote {
    final trimmed = customNote.trim();
    return trimmed.isEmpty ? defaultNote : trimmed;
  }

  String get effectiveAlbumName {
    final trimmed = albumName.trim();
    return trimmed.isEmpty ? defaultAlbumName : trimmed;
  }

  CameraSettings copyWith({
    String? customNote,
    MapTypeMode? mapType,
    String? albumName,
    bool? autoSave,
    bool? embedExif,
    bool? showGpsBadge,
  }) {
    return CameraSettings(
      customNote: customNote ?? this.customNote,
      mapType: mapType ?? this.mapType,
      albumName: albumName ?? this.albumName,
      autoSave: autoSave ?? this.autoSave,
      embedExif: embedExif ?? this.embedExif,
      showGpsBadge: showGpsBadge ?? this.showGpsBadge,
    );
  }
}
