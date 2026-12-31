import 'package:flutter/material.dart';

import '../models/camera_settings.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.initialSettings,
  });

  final CameraSettings initialSettings;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late CameraSettings _settings;
  late final TextEditingController _noteController;
  late final TextEditingController _albumController;

  @override
  void initState() {
    super.initState();
    _settings = widget.initialSettings;
    _noteController = TextEditingController(text: _settings.customNote);
    _albumController = TextEditingController(text: _settings.albumName);
  }

  @override
  void dispose() {
    _noteController.dispose();
    _albumController.dispose();
    super.dispose();
  }

  void _saveAndClose() {
    final updated = _settings.copyWith(
      customNote: _noteController.text.trim().isEmpty
          ? CameraSettings.defaultNote
          : _noteController.text.trim(),
      albumName: _albumController.text.trim().isEmpty
          ? CameraSettings.defaultAlbumName
          : _albumController.text.trim(),
    );
    Navigator.of(context).pop(updated);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0D1117),
      appBar: AppBar(
        backgroundColor: const Color(0xFF161B22),
        foregroundColor: Colors.white,
        title: const Text(
          'Pengaturan Kamera',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
        ),
        actions: [
          TextButton(
            onPressed: _saveAndClose,
            child: const Text(
              'Simpan',
              style: TextStyle(
                color: Color(0xFF60A5FA),
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _SectionCard(
            title: 'Tampilan Peta Mini',
            subtitle:
                'Menggunakan tile peta gratis (Esri World Imagery / OpenStreetMap / OpenTopoMap) tanpa perlu API Key maupun billing.',
            child: SegmentedButton<MapTypeMode>(
              segments: MapTypeMode.values
                  .map(
                    (mode) => ButtonSegment<MapTypeMode>(
                      value: mode,
                      label: Text(
                        mode.label,
                        style: const TextStyle(fontSize: 12.5),
                      ),
                    ),
                  )
                  .toList(),
              selected: {_settings.mapType},
              style: ButtonStyle(
                foregroundColor: WidgetStateProperty.resolveWith((states) {
                  if (states.contains(WidgetState.selected)) {
                    return Colors.white;
                  }
                  return Colors.white70;
                }),
                backgroundColor: WidgetStateProperty.resolveWith((states) {
                  if (states.contains(WidgetState.selected)) {
                    return const Color(0xFF2563EB);
                  }
                  return const Color(0xFF0D1117);
                }),
              ),
              onSelectionChanged: (selected) {
                setState(() {
                  _settings = _settings.copyWith(mapType: selected.first);
                });
              },
            ),
          ),
          const SizedBox(height: 14),
          _SectionCard(
            title: 'Watermark & Penyimpanan',
            child: Column(
              children: [
                TextField(
                  controller: _noteController,
                  maxLength: 80,
                  style: const TextStyle(color: Colors.white, fontSize: 14),
                  decoration: InputDecoration(
                    labelText: 'Catatan Default (Note)',
                    labelStyle: const TextStyle(color: Colors.white60),
                    prefixText: 'Note : ',
                    prefixStyle: const TextStyle(color: Color(0xFF60A5FA)),
                    filled: true,
                    fillColor: const Color(0xFF0D1117),
                    counterStyle: const TextStyle(color: Colors.white38),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _albumController,
                  style: const TextStyle(color: Colors.white, fontSize: 14),
                  decoration: InputDecoration(
                    labelText: 'Nama Album Galeri',
                    labelStyle: const TextStyle(color: Colors.white60),
                    filled: true,
                    fillColor: const Color(0xFF0D1117),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Simpan otomatis ke galeri',
                    style: TextStyle(color: Colors.white, fontSize: 14.5),
                  ),
                  subtitle: const Text(
                    'Langsung menyimpan foto setelah dijepret sebelum pratinjau.',
                    style: TextStyle(color: Colors.white54, fontSize: 12),
                  ),
                  value: _settings.autoSave,
                  onChanged: (val) {
                    setState(() => _settings = _settings.copyWith(autoSave: val));
                  },
                ),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Sematkan metadata EXIF GPS',
                    style: TextStyle(color: Colors.white, fontSize: 14.5),
                  ),
                  subtitle: const Text(
                    'Menulis latitude, longitude, dan waktu ke file JPG.',
                    style: TextStyle(color: Colors.white54, fontSize: 12),
                  ),
                  value: _settings.embedExif,
                  onChanged: (val) {
                    setState(
                      () => _settings = _settings.copyWith(embedExif: val),
                    );
                  },
                ),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Tampilkan indikator akurasi GPS',
                    style: TextStyle(color: Colors.white, fontSize: 14.5),
                  ),
                  subtitle: const Text(
                    'Menampilkan status sinyal & akurasi (± meter) di bilah atas.',
                    style: TextStyle(color: Colors.white54, fontSize: 12),
                  ),
                  value: _settings.showGpsBadge,
                  onChanged: (val) {
                    setState(
                      () => _settings = _settings.copyWith(showGpsBadge: val),
                    );
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          const _SectionCard(
            title: 'Keaslian Bukti Lokasi',
            child: Text(
              'Koordinat GPS, wilayah administratif (kelurahan, kecamatan, kota, provinsi, kode pos, negara), peta satelit, dan waktu dikunci otomatis dari perangkat untuk menjaga keaslian bukti foto. Anda hanya dapat melengkapi detail jalan/gang/nomor rumah serta baris Note.',
              style: TextStyle(
                color: Colors.white60,
                fontSize: 12.5,
                height: 1.45,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    this.subtitle,
    required this.child,
  });

  final String title;
  final String? subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF161B22),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 15.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 4),
            Text(
              subtitle!,
              style: const TextStyle(
                color: Colors.white54,
                fontSize: 12,
                height: 1.4,
              ),
            ),
          ],
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}
