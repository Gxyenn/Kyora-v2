import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Salinan chat di penyimpanan aplikasi supaya langsung tampil saat aplikasi
/// dibuka lagi, lalu diganti data segar dari server. Kunci dipisah per akun;
/// logout menghapusnya lewat `preferences.clear()` di AppState.
class CacheDisk {
  static const _awalan = 'kchat:';

  SharedPreferences? _prefs;
  String? _uid;

  Future<void> atur(String? uid) async {
    _uid = uid;
    if (uid == null || uid.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      _prefs = prefs;
      // Sisa milik akun lain tidak disimpan.
      for (final k in prefs.getKeys().toList()) {
        if (k.startsWith(_awalan) && !k.startsWith('$_awalan$uid:')) {
          await prefs.remove(k);
        }
      }
    } catch (_) {
      // Cache hanya pelengkap.
    }
  }

  String? _kunci(String nama) {
    final uid = _uid;
    return uid == null || uid.isEmpty ? null : '$_awalan$uid:$nama';
  }

  Object? baca(String nama) {
    final kunci = _kunci(nama);
    if (kunci == null) return null;
    try {
      final teks = _prefs?.getString(kunci);
      return teks == null ? null : jsonDecode(teks);
    } catch (_) {
      return null;
    }
  }

  void tulis(String nama, Object isi) {
    final kunci = _kunci(nama);
    final prefs = _prefs;
    if (kunci == null || prefs == null) return;
    final teks = jsonEncode(isi);
    if (prefs.getString(kunci) != teks) {
      unawaited(prefs.setString(kunci, teks));
    }
  }

  /// Hapus semua entri akun ini yang namanya diawali [awalanNama].
  void hapus(String awalanNama) {
    final kunci = _kunci(awalanNama);
    final prefs = _prefs;
    if (kunci == null || prefs == null) return;
    for (final k in prefs.getKeys().toList()) {
      if (k.startsWith(kunci)) unawaited(prefs.remove(k));
    }
  }
}
