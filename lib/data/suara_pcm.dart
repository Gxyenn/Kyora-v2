import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

/// Logika murni suara PCM Kyroom/catur (port `SuaraGame.kt`).
///
/// Kontrak kawat (BUKAN WebRTC): PCM 8 kHz mono 16-bit little-endian,
/// dipotong 160 ms (Kyroom) / 400 ms (catur), tiap potongan base64 tanpa
/// baris baru di badan JSON `{"data": "..."}`.
abstract final class SuaraPcm {
  static const int lajuSampel = 8000;
  static const int bytePerSampel = 2; // 16-bit mono
  static const int potongKyroomMs = 160;
  static const int potongCaturMs = 400;

  /// Ambang RMS di bawah ini dianggap senyap (persis `AMBANG_RMS` Kotlin).
  static const double ambangRms = 280;

  /// Jumlah byte satu potongan [ms] milidetik, selalu genap.
  static int bytePotongan(int ms) =>
      ((lajuSampel * bytePerSampel * ms) ~/ 1000) & ~1;

  /// Tingkat keras suara 0..1 dari RMS potongan PCM 16-bit.
  ///
  /// Persis `hitungLevelSuara` Kotlin: RMS <= 280 -> 0, selain itu
  /// (rms - 280) / 2600 dijepit ke 0.18..1.
  static double levelSuara(Uint8List isi, [int? panjang]) {
    final n = math.min(panjang ?? isi.length, isi.length);
    final jumlahSampel = n ~/ 2;
    if (jumlahSampel <= 0) return 0;
    var jumlahKuadrat = 0.0;
    for (var i = 0; i + 1 < n; i += 2) {
      final v = (isi[i + 1] << 8) | isi[i];
      final sampel = v >= 0x8000 ? v - 0x10000 : v;
      jumlahKuadrat += sampel * sampel;
    }
    final rms = math.sqrt(jumlahKuadrat / jumlahSampel);
    if (rms <= ambangRms) return 0;
    return ((rms - ambangRms) / 2600).clamp(0.18, 1.0);
  }

  /// Enkode satu potongan PCM ke base64 tanpa baris baru (NO_WRAP Kotlin).
  static String keBase64(Uint8List potongan) => base64Encode(potongan);

  /// Dekode base64 potongan masuk; null bila rusak/kosong.
  static Uint8List? dariBase64(String data) {
    if (data.isEmpty) return null;
    try {
      final hasil = base64Decode(data);
      return hasil.isEmpty ? null : hasil;
    } on FormatException {
      return null;
    }
  }
}

/// VAD dengan hangover persis Kotlin: potongan bersuara membuka gerbang,
/// lalu 3 potongan senyap berikutnya tetap dikirim supaya akhir kata tidak
/// terpotong kasar (~480 ms pada potongan Kyroom 160 ms).
class VadHangover {
  VadHangover({this.hangoverMaks = 3});

  final int hangoverMaks;
  int _sisa = 0;

  /// Apakah potongan ber-[level] ini harus dikirim ke server.
  bool kirim(double level) {
    if (level > 0) {
      _sisa = hangoverMaks;
      return true;
    }
    if (_sisa > 0) {
      _sisa--;
      return true;
    }
    return false;
  }

  void reset() => _sisa = 0;
}

/// Penyangga potongan: byte rekaman yang datang tidak selalu pas satu
/// potongan (AudioRecord boleh mengembalikan bacaan pendek), jadi byte
/// ditumpuk lalu dikeluarkan sebagai potongan utuh berukuran tetap.
/// Sisa byte ganjil/ekor ditahan untuk potongan berikutnya.
class PenyanggaPotongan {
  PenyanggaPotongan(this.ukuranPotongan);

  final int ukuranPotongan;
  final BytesBuilder _sisa = BytesBuilder(copy: false);

  int get tertahan => _sisa.length;

  /// Tambahkan [byte] dan kembalikan potongan utuh yang terbentuk.
  List<Uint8List> tambah(Uint8List byte) {
    _sisa.add(byte);
    final semua = _sisa.takeBytes();
    final jumlah = semua.length ~/ ukuranPotongan;
    if (jumlah == 0) {
      _sisa.add(semua);
      return const [];
    }
    final hasil = <Uint8List>[
      for (var i = 0; i < jumlah; i++)
        Uint8List.sublistView(
          semua,
          i * ukuranPotongan,
          (i + 1) * ukuranPotongan,
        ),
    ];
    final ekor = semua.length - jumlah * ukuranPotongan;
    if (ekor > 0) {
      _sisa.add(Uint8List.sublistView(semua, semua.length - ekor));
    }
    return hasil;
  }

  void reset() => _sisa.clear();
}

/// Antrean kirim terbatas persis `Channel(2, DROP_OLDEST)` Kotlin: satu
/// pengirim berurutan; bila jaringan tersendat potongan tertua yang belum
/// terkirim dibuang agar suara tidak makin tertinggal (delay).
class AntreKirimSuara {
  AntreKirimSuara(this._kirim, {this.kapasitas = 2});

  final Future<void> Function(String base64) _kirim;

  /// Potongan menunggu maksimum (di luar yang sedang dikirim).
  final int kapasitas;
  final List<String> _antre = [];
  bool _mengirim = false;
  bool _ditutup = false;

  int get menunggu => _antre.length;
  bool get sedangMengirim => _mengirim;

  void tambah(String base64) {
    if (_ditutup) return;
    while (_antre.length >= kapasitas) {
      _antre.removeAt(0); // buang tertua
    }
    _antre.add(base64);
    _jalan();
  }

  Future<void> _jalan() async {
    if (_mengirim) return;
    _mengirim = true;
    while (_antre.isNotEmpty && !_ditutup) {
      final berikut = _antre.removeAt(0);
      try {
        await _kirim(berikut);
      } catch (_) {
        // Potongan gagal dibuang saja (Kotlin: runCatching per kiriman);
        // potongan berikutnya tetap dicoba.
      }
    }
    _mengirim = false;
  }

  void tutup() {
    _ditutup = true;
    _antre.clear();
  }
}

/// Satu potongan suara masuk dari long-poll (`{"dari": id, "data": base64}`).
class PotonganSuaraMasuk {
  const PotonganSuaraMasuk(this.dari, this.data);
  final String dari;
  final String data;
}
