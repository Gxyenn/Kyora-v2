import 'package:flutter/services.dart';

/// Efek suara gacha, cermin `SuaraGacha.kt` Kyora Kotlin: SoundPool native
/// (maks 4 aliran, USAGE_GAME/SONIFICATION) lewat MethodChannel
/// `kyora/gacha-suara`. Semua panggilan aman gagal diam-diam (mis. di test
/// atau platform tanpa plugin) supaya animasi tidak pernah terganggu.
class SuaraGacha {
  SuaraGacha([MethodChannel channel = const MethodChannel('kyora/gacha-suara')])
    : _channel = channel;

  final MethodChannel _channel;
  bool _lepas = false;

  Future<void> _kirim(String metode) async {
    if (_lepas && metode != 'lepas') return;
    try {
      await _channel.invokeMethod<void>(metode);
    } on MissingPluginException {
      // Tanpa plugin native (test/desktop): gacha tetap jalan tanpa suara.
    } on PlatformException {
      // Suara gagal tidak boleh menggagalkan summon.
    }
  }

  /// Bunyi pengisian selama banner mengisi; hentikan dengan [hentikanIsi].
  void mulaiIsi() => _kirim('mulaiIsi');
  void hentikanIsi() => _kirim('hentikanIsi');
  void ledakan() => _kirim('ledakan');
  void kartu() => _kirim('kartu');
  void kartuEpik() => _kirim('kartuEpik');
  void kartuLegendaris() => _kirim('kartuLegendaris');

  /// Desir angin berulang (volume 0.3) untuk hasil Mythic clan; matikan
  /// dengan [hentikanAngin] saat popup ditutup.
  void mulaiAngin() => _kirim('mulaiAngin');
  void hentikanAngin() => _kirim('hentikanAngin');

  /// Lepas SoundPool saat layar ditutup (`lepas` Kotlin).
  void lepas() {
    _lepas = true;
    _kirim('lepas');
  }
}

/// Bunyi kartu hasil personal per kode raritas (`KyrstalScreen.kt`):
/// Mythic/Legendaris = legendaris, Epik = epik, Imortal TANPA bunyi kartu
/// (hanya jeda 2200ms), sisanya bunyi buka biasa.
String? bunyiKartuPersonal(String kode) => switch (kode.trim().toLowerCase()) {
  'imortal' => null,
  'mythic' || 'legendaris' => 'kartuLegendaris',
  'epik' => 'kartuEpik',
  _ => 'kartu',
};

/// Bunyi kartu hasil clan per kode raritas (`ClanGacha.kt`): Mythic =
/// angin berulang + legendaris, Legendaris = legendaris, Epik = epik,
/// Imortal TANPA bunyi kartu (hanya jeda 2000ms), sisanya buka biasa.
/// Daftar metode yang dipanggil berurutan.
List<String> bunyiKartuClan(String rarity) =>
    switch (rarity.trim().toUpperCase()) {
      'I' => const [],
      'M' => const ['mulaiAngin', 'kartuLegendaris'],
      'L' => const ['kartuLegendaris'],
      'E' => const ['kartuEpik'],
      _ => const ['kartu'],
    };

/// Jalankan bunyi kartu personal pada [suara] sesuai [kode] raritas.
void putarBunyiKartuPersonal(SuaraGacha suara, String kode) {
  switch (bunyiKartuPersonal(kode)) {
    case 'kartuLegendaris':
      suara.kartuLegendaris();
    case 'kartuEpik':
      suara.kartuEpik();
    case 'kartu':
      suara.kartu();
  }
}

/// Jalankan bunyi kartu clan pada [suara] sesuai [rarity].
void putarBunyiKartuClan(SuaraGacha suara, String rarity) {
  for (final metode in bunyiKartuClan(rarity)) {
    switch (metode) {
      case 'mulaiAngin':
        suara.mulaiAngin();
      case 'kartuLegendaris':
        suara.kartuLegendaris();
      case 'kartuEpik':
        suara.kartuEpik();
      case 'kartu':
        suara.kartu();
    }
  }
}
