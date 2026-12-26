import 'package:flutter/material.dart';

import '../state/app_state.dart';
import '../ui/kyora_icons.dart';
import '../ui/theme.dart';

/// Pemeriksa filter kata kasar di chat — port `KataKasar` dari `Inbox.kt` Kotlin.
abstract final class KataKasar {
  static String _normalisasi(String s) => s
      .toLowerCase()
      .replaceAll('0', 'o')
      .replaceAll('1', 'i')
      .replaceAll('3', 'e')
      .replaceAll('4', 'a')
      .replaceAll('5', 's')
      .replaceAll('7', 't')
      .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ');

  /// Mengembalikan kata terlarang pertama yang cocok, atau `null` bila aman.
  static String? temukan(
    String teks, {
    required bool aktif,
    required List<String> daftarKata,
  }) {
    if (!aktif || daftarKata.isEmpty || teks.trim().isEmpty) return null;
    final norm = _normalisasi(teks);
    final tokens = norm
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toSet();
    for (final raw in daftarKata) {
      final kata = _normalisasi(raw).trim();
      if (kata.isEmpty) continue;
      if (kata.contains(' ')) {
        if (norm.contains(kata)) return raw;
      } else if (tokens.contains(kata)) {
        return raw;
      }
    }
    return null;
  }
}

/// Sheet pengelola Filter Kata Chat khusus Owner — port `FilterKataPanel.kt` Kotlin.
Future<void> showFilterKataSheet(BuildContext context, AppState app) async {
  var enabled = app.remoteConfig?.chatFilterEnabled ?? true;
  final ctrl = TextEditingController(
    text: (app.remoteConfig?.chatFilterExtra ?? const []).join(', '),
  );
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: K.sheetSurface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
    ),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => Padding(
        padding: EdgeInsets.fromLTRB(
          18,
          14,
          18,
          20 + MediaQuery.viewInsetsOf(ctx).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Filter kata chat',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: K.text,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(KyoraIcons.close, size: 20),
                  onPressed: () => Navigator.pop(ctx, false),
                ),
              ],
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Aktifkan filter kata',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
              ),
              value: enabled,
              onChanged: (v) => setS(() => enabled = v),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: ctrl,
              minLines: 3,
              maxLines: 5,
              decoration: const InputDecoration(
                labelText: 'Daftar kata terlarang (pisahkan dengan koma)',
              ),
            ),
            const SizedBox(height: 14),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Simpan filter'),
            ),
          ],
        ),
      ),
    ),
  );
  final words = ctrl.text
      .split(RegExp(r'[,\n]+'))
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .toList();
  ctrl.dispose();
  if (saved == true) {
    await app.cloud.putSetting('chat_filter', {
      'enabled': enabled,
      'extra_words': words,
      // Kata bawaan yang dimatikan tidak boleh ikut terhapus saat panel
      // ini menyimpan daftar tambahan.
      'disabled_base': app.remoteConfig?.chatFilterDisabledBase ?? const [],
    });
    await app.loadRemoteConfig();
  }
}
