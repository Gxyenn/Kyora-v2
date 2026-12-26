import 'package:flutter/material.dart';

/// Tema gelembung chat lokal — pengganti katalog tema obrolan Kotlin.
/// Tema hanya mengubah tampilan gelembung pesan sendiri.
class ChatThemeOption {
  const ChatThemeOption(this.id, this.name, this.from, this.to);
  final String id, name;
  final Color from, to;
}

const chatThemes = [
  ChatThemeOption('kyora', 'Kyora', Color(0xFF7C5CFC), Color(0xFF5B3FD6)),
  ChatThemeOption('senja', 'Senja', Color(0xFFFB7185), Color(0xFFF97316)),
  ChatThemeOption('laut', 'Laut', Color(0xFF38BDF8), Color(0xFF2563EB)),
  ChatThemeOption('zamrud', 'Zamrud', Color(0xFF34D399), Color(0xFF047857)),
  ChatThemeOption('emas', 'Emas', Color(0xFFFBBF24), Color(0xFFB45309)),
  ChatThemeOption('ungu', 'Ungu', Color(0xFFC084FC), Color(0xFF7E22CE)),
  ChatThemeOption('malam', 'Malam', Color(0xFF475569), Color(0xFF1E293B)),
  ChatThemeOption('sakura', 'Sakura', Color(0xFFF9A8D4), Color(0xFFDB2777)),
];

ChatThemeOption chatThemeById(String id) =>
    chatThemes.firstWhere((t) => t.id == id, orElse: () => chatThemes.first);
