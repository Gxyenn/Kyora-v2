import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Arah baca reader — persis `ArahBaca` Kotlin (`ReaderScreen.kt`).
enum ArahBaca {
  bawah('Scroll bawah'),
  kiriKanan('Geser →'),
  kananKiri('← Manga');

  const ArahBaca(this.label);
  final String label;
}

/// [kali] = lebar dekode gambar dibanding lebar layar (persis Kotlin).
enum KualitasGambar {
  hemat('Hemat', 0.5),
  sedang('Sedang', 0.75),
  tajam('Tajam', 1.0),
  superTajam('Super', 2.0);

  const KualitasGambar(this.label, this.kali);
  final String label;
  final double kali;
}

/// dp per detik untuk kecepatan auto scroll 1..5 (persis `LAJU_AUTO` Kotlin).
const lajuAutoDp = <double>[30, 60, 100, 150, 230];

/// Berapa lama tanpa sentuhan sebelum waktu baca tidak lagi dihitung XP.
const diamMaksMs = 90000;

/// Sama, tetapi saat auto scroll berjalan (pembaca memang tidak menyentuh layar).
const diamMaksAutoMs = 300000;

/// Tekanan lebih lama dari ini dianggap menahan untuk membaca, bukan mengetuk.
const ketukSingkatMs = 220;

/// Bilah kendali hilang sendiri setelah jeda ini (Kotlin 3,5 detik).
const bilahSembunyiMs = 3500;

/// Jeda antarpenyimpanan progres supaya gulir cepat tidak membanjiri server.
const jedaSimpanProgresMs = 1500;

/// Pengaturan pembaca yang diingat di perangkat — persis `SetelanBaca` Kotlin
/// (kunci prefs sama: kualitas/arah/kecepatan/redup/jarak/layar/lanjut,
/// di Flutter diberi awalan `kyora_baca_`).
class SetelanBaca {
  SetelanBaca({
    this.kualitas = KualitasGambar.tajam,
    this.arah = ArahBaca.bawah,
    this.kecepatan = 2,
    this.redup = 0,
    this.jarak = false,
    this.layarNyala = true,
    this.lanjutOtomatis = false,
  });

  KualitasGambar kualitas;
  ArahBaca arah;

  /// Kecepatan auto scroll 1..5.
  int kecepatan;

  /// Peredup layar 0..0,7 (overlay hitam, bukan brightness sistem).
  double redup;

  /// Jarak 8dp antar halaman pada mode scroll bawah.
  bool jarak;

  /// Layar tetap menyala selama membaca.
  bool layarNyala;

  /// Auto scroll lanjut ke chapter berikutnya saat mencapai akhir.
  bool lanjutOtomatis;

  static const _awalan = 'kyora_baca_';

  static Future<SetelanBaca> muat([SharedPreferences? prefs]) async {
    final p = prefs ?? await SharedPreferences.getInstance();
    // Migrasi kunci lama Flutter (reader_arah/reader_kualitas, 3 tingkat):
    // hemat(0,75)=Sedang, standar(1)=Tajam, tajam(1,5)=Super.
    final kualitasLama = switch (p.getString('reader_kualitas')) {
      'hemat' => KualitasGambar.sedang,
      'standar' => KualitasGambar.tajam,
      'tajam' => KualitasGambar.superTajam,
      _ => null,
    };
    final arahLama = ArahBaca.values
        .where((e) => e.name == p.getString('reader_arah'))
        .firstOrNull;
    return SetelanBaca(
      kualitas:
          KualitasGambar.values
              .where((e) => e.name == p.getString('${_awalan}kualitas'))
              .firstOrNull ??
          kualitasLama ??
          KualitasGambar.tajam,
      arah:
          ArahBaca.values
              .where((e) => e.name == p.getString('${_awalan}arah'))
              .firstOrNull ??
          arahLama ??
          ArahBaca.bawah,
      kecepatan: (p.getInt('${_awalan}kecepatan') ?? 2).clamp(1, 5),
      redup: (p.getDouble('${_awalan}redup') ?? 0).clamp(0, 0.7),
      jarak: p.getBool('${_awalan}jarak') ?? false,
      layarNyala: p.getBool('${_awalan}layar') ?? true,
      lanjutOtomatis: p.getBool('${_awalan}lanjut') ?? false,
    );
  }

  Future<void> simpan([SharedPreferences? prefs]) async {
    final p = prefs ?? await SharedPreferences.getInstance();
    await p.setString('${_awalan}kualitas', kualitas.name);
    await p.setString('${_awalan}arah', arah.name);
    await p.setInt('${_awalan}kecepatan', kecepatan.clamp(1, 5));
    await p.setDouble('${_awalan}redup', redup.clamp(0, 0.7));
    await p.setBool('${_awalan}jarak', jarak);
    await p.setBool('${_awalan}layar', layarNyala);
    await p.setBool('${_awalan}lanjut', lanjutOtomatis);
  }
}

/// Indeks halaman awal saat chapter dibuka — gabungan `resumePosition` +
/// perhitungan `awal` Kotlin: posisi 1 halaman = 1000 "ms"; chapter yang
/// sudah ≥95% selesai dibuka lagi dari halaman pertama.
int halamanAwalResume({
  required int positionMs,
  required int durationMs,
  required int total,
}) {
  if (total <= 0) return 0;
  if (positionMs <= 0) return 0;
  if (durationMs > 0 && positionMs >= durationMs * 0.95) return 0;
  return (positionMs ~/ 1000 - 1).clamp(0, total - 1);
}

/// Nomor halaman (1-based) yang dicatat sebagai progres: halaman pertama
/// yang terlihat + 1, atau [total] bila halaman terakhir sudah terlihat
/// (selesai hanya di halaman akhir — persis Kotlin).
int nomorTercatat({
  required int halamanPertamaTerlihat,
  required int total,
  required bool sudahDiAkhir,
}) {
  if (total <= 0) return 0;
  if (sudahDiAkhir) return total;
  return (halamanPertamaTerlihat + 1).clamp(1, total);
}

/// Persen riwayat untuk progres reader (nomor/total).
double persenBaca(int nomor, int total) =>
    total > 0 ? (nomor / total).clamp(0, 1) : 0;

/// Detik ini dihitung XP? Layar aktif dan pembaca belum diam terlalu lama
/// (90 detik, atau 300 detik selagi auto scroll jalan — persis Kotlin).
bool xpDihitung({
  required int sekarangMs,
  required int sentuhTerakhirMs,
  required bool autoJalan,
}) {
  final batas = autoJalan ? diamMaksAutoMs : diamMaksMs;
  return sekarangMs - sentuhTerakhirMs < batas;
}

/// Catatan progres satu chapter di store reader sendiri.
class ProgresChapter {
  const ProgresChapter({
    required this.nomor,
    required this.total,
    required this.updatedAt,
  });

  /// Halaman terakhir yang dicatat, 1-based (1..total).
  final int nomor;
  final int total;
  final int updatedAt;

  int get positionMs => nomor * 1000;
  int get durationMs => total * 1000;
}

/// Store progres reader (prefs), terpisah dari riwayat koleksi `AppState`:
/// jalur koleksi yang menggabungkan/menampilkan riwayat, reader hanya
/// menulis catatan per chapter di sini + mengirimnya ke server lewat
/// `cloud.progress` (Kotlin: `saveProgress` → lokal + `putHistory`).
class ReaderProgressStore {
  ReaderProgressStore([this._prefs]);

  final SharedPreferences? _prefs;
  static const _kunci = 'reader_progress_v1';
  static const _maksEntri = 200;

  Future<SharedPreferences> get _p async =>
      _prefs ?? SharedPreferences.getInstance();

  Future<Map<String, ProgresChapter>> _bacaSemua() async {
    final mentah = (await _p).getString(_kunci);
    if (mentah == null || mentah.isEmpty) return {};
    try {
      final json = jsonDecode(mentah);
      if (json is! Map) return {};
      return {
        for (final e in json.entries)
          if (e.value is Map)
            '${e.key}': ProgresChapter(
              nomor: (e.value['p'] as num?)?.toInt() ?? 0,
              total: (e.value['t'] as num?)?.toInt() ?? 0,
              updatedAt: (e.value['at'] as num?)?.toInt() ?? 0,
            ),
      };
    } catch (_) {
      return {};
    }
  }

  Future<ProgresChapter?> baca(String slug) async => (await _bacaSemua())[slug];

  Future<void> simpan(String slug, int nomor, int total) async {
    if (slug.isEmpty || total <= 0 || nomor <= 0) return;
    final semua = await _bacaSemua();
    semua[slug] = ProgresChapter(
      nomor: nomor.clamp(1, total),
      total: total,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
    // Batasi 200 chapter terakhir, sama seperti riwayat Kotlin.
    if (semua.length > _maksEntri) {
      final urut = semua.entries.toList()
        ..sort((a, b) => b.value.updatedAt.compareTo(a.value.updatedAt));
      semua
        ..clear()
        ..addEntries(urut.take(_maksEntri));
    }
    await (await _p).setString(
      _kunci,
      jsonEncode({
        for (final e in semua.entries)
          e.key: {
            'p': e.value.nomor,
            't': e.value.total,
            'at': e.value.updatedAt,
          },
      }),
    );
  }
}

/// Layar tetap menyala selama membaca. Tanpa paket baru: memakai
/// MethodChannel `kyora/system` yang sudah ada (MainActivity memasang
/// `FLAG_KEEP_SCREEN_ON`, setara `keepScreenOn` Kotlin).
abstract final class ReaderKeepAwake {
  static const _channel = MethodChannel('kyora/system');

  static Future<void> set(bool nyala) async {
    try {
      await _channel.invokeMethod<void>('setKeepScreenOn', {'value': nyala});
    } catch (_) {
      // Platform tanpa handler (mis. test/web): abaikan.
    }
  }
}
