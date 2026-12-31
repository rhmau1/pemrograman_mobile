import 'package:flutter/material.dart';

import '../models/camera_settings.dart';

Future<String?> showCustomNoteSheet(
  BuildContext context, {
  required String currentNote,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: const Color(0xFF161B22),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) => _CustomNoteSheet(currentNote: currentNote),
  );
}

class _CustomNoteSheet extends StatefulWidget {
  const _CustomNoteSheet({required this.currentNote});

  final String currentNote;

  @override
  State<_CustomNoteSheet> createState() => _CustomNoteSheetState();
}

class _CustomNoteSheetState extends State<_CustomNoteSheet> {
  late final TextEditingController _controller;

  static const _quickPresets = [
    CameraSettings.defaultNote,
    'Survei Lokasi Lapangan',
    'Dokumentasi Progres Proyek',
    'Bukti Kunjungan Pelanggan',
    'Inspeksi Kondisi Bangunan',
  ];

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.currentNote);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final trimmed = _controller.text.trim();
    Navigator.of(context).pop(
      trimmed.isEmpty ? CameraSettings.defaultNote : trimmed,
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final bottomSafePadding = MediaQuery.paddingOf(context).bottom;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        16,
        20,
        20 + (bottomInset > 0 ? bottomInset : bottomSafePadding),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'Catatan Watermark (Note)',
            style: TextStyle(
              color: Colors.white,
              fontSize: 17,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Teks ini tampil di baris paling bawah watermark foto.',
            style: TextStyle(color: Colors.white60, fontSize: 12.5),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _controller,
            autofocus: true,
            maxLength: 80,
            style: const TextStyle(color: Colors.white),
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              prefixText: 'Note : ',
              prefixStyle: const TextStyle(
                color: Color(0xFF60A5FA),
                fontWeight: FontWeight.w600,
              ),
              hintText: CameraSettings.defaultNote,
              hintStyle: const TextStyle(color: Colors.white38),
              filled: true,
              fillColor: const Color(0xFF0D1117),
              counterStyle: const TextStyle(color: Colors.white38),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFF3B82F6)),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _quickPresets.map((preset) {
              return ActionChip(
                label: Text(
                  preset,
                  style: const TextStyle(fontSize: 11.5, color: Colors.white),
                ),
                backgroundColor: const Color(0xFF21262D),
                side: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
                onPressed: () {
                  _controller
                    ..text = preset
                    ..selection = TextSelection.collapsed(
                      offset: preset.length,
                    );
                },
              );
            }).toList(),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white70,
                    side: const BorderSide(color: Colors.white24),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text('Batal'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: _submit,
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF2563EB),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text('Simpan Note'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
