import 'package:flutter/material.dart';

import '../theme.dart';
import 'tag_user.dart';

/// Aturan centang verifikasi, disamakan dengan Kyora Kotlin (`warnaCentang`).
/// Biru badge admin/premium saja (token K.admin, DESIGN.md §2).
const Color warnaCentangBiru = K.admin;

bool adalahTagPremium(String tag) => tag.trim().toUpperCase() == 'PREMIUM';

/// `null` = tanpa centang. Premium biasa selalu biru; warna custom (bagian
/// `c-...` pada kode gaya) hanya untuk Developer dan Moderator/Admin.
/// Semua admin selalu bercentang.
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
  final gaya = dev ? devTagStyle : adminTagStyle;
  if (gaya.trim().isEmpty) return warnaCentangBiru;
  return warnaCentangDariGaya(gaya);
}
