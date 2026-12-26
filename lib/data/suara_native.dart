import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'suara_pcm.dart';

/// Kejadian dari sisi native (EventChannel `kyora/suara/kejadian`).
sealed class KejadianSuara {
  const KejadianSuara();
}

/// Satu bacaan PCM mentah dari mikrofon (belum tentu pas satu potongan).
class PotonganRekaman extends KejadianSuara {
  const PotonganRekaman(this.byte);
  final Uint8List byte;
}

/// Pengguna menekan "Keluar" di notifikasi layanan latar Kyroom, atau
/// aplikasi digeser dari daftar aplikasi terbaru.
class KeluarDariLayanan extends KejadianSuara {
  const KeluarDariLayanan();
}

/// Galat native (mis. AudioRecord gagal dibuat).
class GalatSuara extends KejadianSuara {
  const GalatSuara(this.pesan);
  final String pesan;
}

/// Jembatan ke audio native Android (AudioRecord/AudioTrack + efek +
/// foreground service mikrofon). Transport HTTP tetap di Dart.
abstract interface class JembatanSuara {
  Stream<KejadianSuara> get kejadian;

  /// Minta izin RECORD_AUDIO; true bila diizinkan.
  Future<bool> mintaIzinMic();

  /// Mulai rekam mikrofon; potongan mentah datang lewat [kejadian].
  /// False bila izin belum ada / rekaman gagal dimulai.
  Future<bool> mulaiRekam({required int potongMs});
  Future<void> berhentiRekam();

  /// Putar satu potongan PCM milik pembicara [dari]; tiap pembicara punya
  /// jalur AudioTrack sendiri supaya bisa bicara bersamaan.
  Future<void> putar(String dari, Uint8List pcm, {double penguat = 1});

  /// Hentikan jalur putar satu pembicara, atau semua bila [dari] null.
  Future<void> berhentiPutar([String? dari]);

  /// Rute audio persis KyroomSesi Kotlin: mic hidup -> mode komunikasi
  /// (AEC perangkat aktif) + speaker/earpiece/headset; mic mati -> normal.
  Future<void> aturRuteAudio({required bool micHidup, required bool keras});

  /// Foreground service Kyroom (mediaPlayback, + microphone bila izin mic
  /// sudah diberikan; jenis microphone hanya boleh dinyalakan selagi
  /// aplikasi terlihat di Android 14+).
  Future<void> mulaiLayanan({required String judul, required String teks});
  Future<void> berhentiLayanan();
}

class SuaraNative implements JembatanSuara {
  SuaraNative({
    MethodChannel method = const MethodChannel('kyora/suara'),
    EventChannel event = const EventChannel('kyora/suara/kejadian'),
  }) : _method = method,
       _event = event;

  final MethodChannel _method;
  final EventChannel _event;
  Stream<KejadianSuara>? _kejadian;

  @override
  Stream<KejadianSuara> get kejadian => _kejadian ??= _event
      .receiveBroadcastStream()
      .map((e) {
        final m = e as Map<Object?, Object?>;
        return switch (m['jenis']) {
          'potongan' => PotonganRekaman(m['data'] as Uint8List),
          'keluarLayanan' => const KeluarDariLayanan(),
          _ => GalatSuara('${m['pesan'] ?? 'Galat suara.'}'),
        };
      })
      .handleError((Object _) {
        // Kanal belum terpasang (mis. bukan Android): suara diam saja.
      });

  Future<T?> _panggil<T>(String metode, [Map<String, Object?>? arg]) async {
    try {
      return await _method.invokeMethod<T>(metode, arg);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  @override
  Future<bool> mintaIzinMic() async =>
      await _panggil<bool>('mintaIzinMic') ?? false;

  @override
  Future<bool> mulaiRekam({required int potongMs}) async =>
      await _panggil<bool>('mulaiRekam', {'potongMs': potongMs}) ?? false;

  @override
  Future<void> berhentiRekam() => _panggil<void>('berhentiRekam');

  @override
  Future<void> putar(String dari, Uint8List pcm, {double penguat = 1}) =>
      _panggil<void>('putar', {'dari': dari, 'data': pcm, 'penguat': penguat});

  @override
  Future<void> berhentiPutar([String? dari]) =>
      _panggil<void>('berhentiPutar', {'dari': dari});

  @override
  Future<void> aturRuteAudio({required bool micHidup, required bool keras}) =>
      _panggil<void>('aturRuteAudio', {'micHidup': micHidup, 'keras': keras});

  @override
  Future<void> mulaiLayanan({required String judul, required String teks}) =>
      _panggil<void>('mulaiLayanan', {'judul': judul, 'teks': teks});

  @override
  Future<void> berhentiLayanan() => _panggil<void>('berhentiLayanan');
}

/// Sesi suara satu room (Kyroom atau catur): pegang status mic/tuli/senyap/
/// speaker, level bicara untuk indikator, VAD + antre kirim, dan playback.
///
/// Port perilaku `KyroomSesi` + `siarkanPotongan`/`dengarkanPotongan`
/// Kotlin; transport disuntikkan ([kirimSuara]) supaya sesi tidak tahu
/// endpoint mana yang dipakai.
class SesiSuara extends ChangeNotifier {
  SesiSuara({
    required Future<void> Function(String base64) kirimSuara,
    JembatanSuara? jembatan,
    this.potongMs = SuaraPcm.potongKyroomMs,
    this.penguat = 1,
    this.masaBicara = const Duration(milliseconds: 550),
    this.pakaiRuteAudio = true,
    this.onKeluarLayanan,
  }) : _kirimSuara = kirimSuara,
       _jembatan = jembatan ?? SuaraNative() {
    _antre = AntreKirimSuara(_kirimSuara);
    _penyangga = PenyanggaPotongan(SuaraPcm.bytePotongan(potongMs));
    _subKejadian = _jembatan.kejadian.listen(_terimaKejadian);
    _prune = Timer.periodic(const Duration(milliseconds: 180), (_) {
      if (_bicara.isEmpty) return;
      final kini = DateTime.now().millisecondsSinceEpoch;
      final sebelum = _bicara.length;
      _bicara.removeWhere((_, v) => kini - v.$1 >= masaBicara.inMilliseconds);
      if (_bicara.length != sebelum) notifyListeners();
    });
  }

  final Future<void> Function(String base64) _kirimSuara;
  final JembatanSuara _jembatan;

  /// 160 Kyroom, 400 catur (persis Kotlin).
  final int potongMs;

  /// Penguat playback: 1.6 Kyroom, 1 catur (persis Kotlin).
  final double penguat;

  /// Berapa lama indikator bicara bertahan setelah potongan terakhir:
  /// 550 ms Kyroom, 900 ms catur (persis Kotlin).
  final Duration masaBicara;

  /// Kyroom mengatur rute speaker/earpiece; catur Kotlin tidak.
  final bool pakaiRuteAudio;

  /// Tombol Keluar notifikasi layanan / aplikasi digeser dari recents.
  final VoidCallback? onKeluarLayanan;

  late final AntreKirimSuara _antre;
  late final PenyanggaPotongan _penyangga;
  final VadHangover _vad = VadHangover();
  StreamSubscription<KejadianSuara>? _subKejadian;
  Timer? _prune;
  bool _disposed = false;

  bool _mic = false;
  bool _tuli = false;
  bool _keras = true;
  final Set<String> _senyap = {};
  double _levelSaya = 0;

  /// id pembicara -> (waktu terakhir terdengar ms, level 0..1).
  final Map<String, (int, double)> _bicara = {};

  bool get mic => _mic;
  bool get tuli => _tuli;
  bool get keras => _keras;
  Set<String> get senyap => Set.unmodifiable(_senyap);
  double get levelSaya => _levelSaya;
  double levelBicara(String id) => _bicara[id]?.$2 ?? 0;
  bool get adaYangBicara => _bicara.isNotEmpty;

  /// Nyalakan/matikan mic. Menyalakan meminta izin RECORD_AUDIO dulu;
  /// mengembalikan false bila izin ditolak / rekaman gagal (mic tetap mati).
  Future<bool> aturMic(bool hidup) async {
    if (!hidup) {
      if (_mic) {
        _mic = false;
        _levelSaya = 0;
        _vad.reset();
        _penyangga.reset();
        await _jembatan.berhentiRekam();
        await _rute();
        _beriTahu();
      }
      return true;
    }
    if (_mic) return true;
    if (!await _jembatan.mintaIzinMic()) return false;
    if (!await _jembatan.mulaiRekam(potongMs: potongMs)) return false;
    _mic = true;
    await _rute();
    _beriTahu();
    return true;
  }

  Future<void> _rute() async {
    if (!pakaiRuteAudio) return;
    await _jembatan.aturRuteAudio(micHidup: _mic, keras: _keras);
  }

  /// Speaker (keras) / earpiece, persis tombol Speaker Kyroom.
  Future<void> aturPengeras(bool keras) async {
    _keras = keras;
    await _rute();
    _beriTahu();
  }

  /// Deafen: suara semua orang dibuang (tidak diputar, tanpa indikator).
  void aturTuli(bool tuli) {
    _tuli = tuli;
    if (tuli) {
      _bicara.clear();
      _jembatan.berhentiPutar();
    }
    _beriTahu();
  }

  /// Senyapkan/bunyikan satu anggota (lokal saja, persis Kotlin).
  void aturSenyap(String id, bool senyap) {
    if (senyap) {
      _senyap.add(id);
      _bicara.remove(id);
      _jembatan.berhentiPutar(id);
    } else {
      _senyap.remove(id);
    }
    _beriTahu();
  }

  /// Satu potongan masuk dari long-poll server.
  void terimaPotongan(PotonganSuaraMasuk potongan) {
    if (_tuli || _senyap.contains(potongan.dari)) return;
    final byte = SuaraPcm.dariBase64(potongan.data);
    if (byte == null) return;
    final level = SuaraPcm.levelSuara(byte);
    _jembatan.putar(potongan.dari, byte, penguat: penguat);
    if (level > 0) {
      _bicara[potongan.dari] = (DateTime.now().millisecondsSinceEpoch, level);
      _beriTahu();
    }
  }

  void _terimaKejadian(KejadianSuara e) {
    if (e is KeluarDariLayanan) {
      onKeluarLayanan?.call();
      return;
    }
    if (e is! PotonganRekaman || !_mic) return;
    for (final potongan in _penyangga.tambah(e.byte)) {
      final level = SuaraPcm.levelSuara(potongan);
      // Indikator cukup diperbarui saat berubah terasa, bukan tiap potongan.
      if ((level - _levelSaya).abs() > 0.02 ||
          (level > 0.05) != (_levelSaya > 0.05)) {
        _levelSaya = level;
        _beriTahu();
      } else {
        _levelSaya = level;
      }
      if (_vad.kirim(level)) {
        _antre.tambah(SuaraPcm.keBase64(potongan));
      }
    }
  }

  /// Nyalakan/perbarui foreground service Kyroom. Dipanggil saat masuk
  /// room dan lagi saat mic dinyalakan (jenis microphone Android 14+
  /// hanya boleh dimulai selagi aplikasi terlihat).
  Future<void> mulaiLayanan(String judul) => _jembatan.mulaiLayanan(
    judul: judul,
    teks: 'Obrolan suara sedang berjalan',
  );

  Future<void> berhentiLayanan() => _jembatan.berhentiLayanan();

  void _beriTahu() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _prune?.cancel();
    _subKejadian?.cancel();
    _antre.tutup();
    if (_mic) _jembatan.berhentiRekam();
    _jembatan.berhentiPutar();
    if (pakaiRuteAudio) {
      _jembatan.aturRuteAudio(micHidup: false, keras: _keras);
    }
    super.dispose();
  }
}
