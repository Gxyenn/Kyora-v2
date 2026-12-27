import 'package:flutter/services.dart';

import 'catur.dart';

/// Suara papan catur, cermin `SuaraCatur` Kotlin: SoundPool native
/// (maks 2 aliran, USAGE_GAME/SONIFICATION) lewat MethodChannel
/// `kyora/catur-suara`, berkas wav yang sama disimpan sebagai teks
/// base64 di `assets/catur_suara/catur_*.b64`. Semua panggilan aman
/// gagal diam-diam (test/platform tanpa plugin).
class SuaraCatur {
  SuaraCatur([MethodChannel channel = const MethodChannel('kyora/catur-suara')])
    : _channel = channel;

  final MethodChannel _channel;
  bool _lepas = false;

  Future<void> _kirim(String metode) async {
    if (_lepas && metode != 'lepas') return;
    try {
      await _channel.invokeMethod<void>(metode);
    } on MissingPluginException {
      // Tanpa plugin native: papan tetap jalan tanpa suara.
    } on PlatformException {
      // Suara gagal tidak boleh mengganggu partai.
    }
  }

  void putar(BunyiCatur bunyi) => _kirim(bunyi.name);

  /// Lepas SoundPool saat layar ditutup (`lepas` Kotlin).
  void lepas() {
    _lepas = true;
    _kirim('lepas');
  }
}
