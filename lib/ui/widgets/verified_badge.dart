import 'package:flutter/material.dart';

/// Aturan centang verifikasi, disamakan dengan Kyora Kotlin (`warnaCentang`).
const Color warnaCentangBiru = Color(0xFF1D9BF0);

const Map<String, Color> _warnaCentang = {
  'biru': warnaCentangBiru,
  'emas': Color(0xFFF5B301),
  'hijau': Color(0xFF22C55E),
  'ungu': Color(0xFFA855F7),
  'pink': Color(0xFFEC4899),
  'putih': Color(0xFFE5E7EB),
};

bool adalahTagPremium(String tag) => tag.trim().toUpperCase() == 'PREMIUM';

/// `null` = tanpa centang. Premium selalu biru; warna custom hanya untuk
/// Developer dan Moderator (bagian `c-...` pada kode gaya).
Color? warnaCentang({
  bool developer = false,
  bool admin = false,
  bool premium = false,
  String tag = '',
  String devTagStyle = '',
  String adminTagStyle = '',
}) {
  final dev = developer || tag.trim().toLowerCase() == 'developer';
  if (!dev && !admin) {
    return premium || adalahTagPremium(tag) ? warnaCentangBiru : null;
  }
  var id = 'biru';
  for (final bagian
      in (dev ? devTagStyle : adminTagStyle).trim().toLowerCase().split('.')) {
    if (bagian.startsWith('c-')) id = bagian.substring(2);
  }
  if (id == 'off') return null;
  return _warnaCentang[id] ?? warnaCentangBiru;
}
