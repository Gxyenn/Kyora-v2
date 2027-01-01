import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:video_player/video_player.dart';

import '../data/catalog_api.dart';
import '../data/music.dart';

/// Pemutar musik tunggal: tetap jalan saat pengguna berpindah halaman.
/// Memakai `video_player` (ExoPlayer) untuk audio HLS/MP3/M4A.
class PemutarMusik extends ChangeNotifier {
  PemutarMusik._();
  static final PemutarMusik instance = PemutarMusik._();

  List<Lagu> antrean = const [];
  int indeks = 0;
  VideoPlayerController? _player;
  CatalogApi? _api;
  int _generasi = 0;
  bool _selesaiDitangani = false;

  bool memuat = false;
  bool pratinjau = false;
  String? galat;
  Lirik? lirik;

  Lagu? get lagu => antrean.isEmpty ? null : antrean[indeks];
  bool get bermain => _player?.value.isPlaying ?? false;
  Duration get posisi => _player?.value.position ?? Duration.zero;
  Duration get durasi => _player?.value.duration ?? Duration.zero;
  bool get adaSebelum => indeks > 0;
  bool get adaBerikut => indeks < antrean.length - 1;

  Future<void> putar(CatalogApi api, List<Lagu> daftar, int mulai) async {
    if (daftar.isEmpty) return;
    _api = api;
    antrean = List.of(daftar);
    indeks = mulai.clamp(0, daftar.length - 1);
    await _muat();
  }

  Future<void> berikut() async {
    if (!adaBerikut) return;
    indeks++;
    await _muat();
  }

  Future<void> sebelum() async {
    // Seperti pemutar umumnya: sesudah 3 detik, ulang lagu ini dulu.
    if (posisi > const Duration(seconds: 3) || !adaSebelum) {
      await geser(Duration.zero);
      return;
    }
    indeks--;
    await _muat();
  }

  Future<void> putarJeda() async {
    final p = _player;
    if (p == null) {
      if (lagu != null) await _muat();
      return;
    }
    if (p.value.isPlaying) {
      await p.pause();
    } else {
      if (p.value.isCompleted) await p.seekTo(Duration.zero);
      _selesaiDitangani = false;
      await p.play();
    }
    notifyListeners();
  }

  /// Dipanggil saat video anime dibuka supaya suaranya tidak bertumpuk.
  Future<void> jeda() async {
    // Muatan yang masih berjalan tidak boleh mendadak berbunyi.
    _generasi++;
    memuat = false;
    await _player?.pause();
    notifyListeners();
  }

  Future<void> geser(Duration tujuan) async {
    _selesaiDitangani = false;
    await _player?.seekTo(tujuan);
    notifyListeners();
  }

  Future<void> tutup() async {
    _generasi++;
    final lama = _player;
    _player = null;
    antrean = const [];
    indeks = 0;
    memuat = false;
    galat = null;
    lirik = null;
    notifyListeners();
    await _buang(lama);
  }

  Future<void> _buang(VideoPlayerController? p) async {
    if (p == null) return;
    p.removeListener(_pantau);
    await p.dispose();
  }

  Future<void> _muat() async {
    final api = _api;
    final target = lagu;
    if (api == null || target == null) return;
    final generasi = ++_generasi;
    final lama = _player;
    _player = null;
    memuat = true;
    galat = null;
    lirik = null;
    pratinjau = false;
    notifyListeners();
    await _buang(lama);
    try {
      var detail = await api.musikDetail(target.id);
      if (generasi != _generasi) return;
      var hasil = await _siapkan(detail.bisaDiputar);
      if (hasil == null && generasi == _generasi) {
        // Tautan bisa sudah kedaluwarsa: ambil ulang sekali.
        detail = await api.musikDetail(target.id, segar: true);
        if (generasi != _generasi) return;
        hasil = await _siapkan(detail.bisaDiputar);
      }
      if (generasi != _generasi) {
        await hasil?.$1.dispose();
        return;
      }
      if (hasil == null) {
        memuat = false;
        galat = 'Lagu ini belum bisa diputar.';
        notifyListeners();
        return;
      }
      final (player, stream) = hasil;
      _player = player;
      _selesaiDitangani = false;
      pratinjau = !stream.penuh;
      lirik = detail.lirik;
      memuat = false;
      player.addListener(_pantau);
      await player.play();
      notifyListeners();
      if (!detail.lirik.ada) unawaited(_muatLirik(api, target, generasi));
    } catch (e) {
      if (generasi != _generasi) return;
      memuat = false;
      galat = '$e';
      notifyListeners();
    }
  }

  Future<(VideoPlayerController, StreamLagu)?> _siapkan(
    List<StreamLagu> streams,
  ) async {
    for (final s in streams) {
      final player = VideoPlayerController.networkUrl(
        Uri.parse(s.url),
        formatHint: s.hls ? VideoFormat.hls : null,
        httpHeaders: s.headers,
        videoPlayerOptions: VideoPlayerOptions(allowBackgroundPlayback: true),
      );
      try {
        await player.initialize().timeout(const Duration(seconds: 25));
        return (player, s);
      } catch (_) {
        await player.dispose();
      }
    }
    return null;
  }

  Future<void> _muatLirik(CatalogApi api, Lagu target, int generasi) async {
    try {
      final hasil = await api.musikLirik(target);
      if (generasi != _generasi) return;
      lirik = hasil;
      notifyListeners();
    } catch (_) {
      // Tanpa lirik lagu tetap jalan.
    }
  }

  void _pantau() {
    final value = _player?.value;
    if (value == null) return;
    if (value.hasError) {
      galat = 'Pemutaran terputus. Ketuk putar untuk mencoba lagi.';
      final rusak = _player;
      _player = null;
      unawaited(_buang(rusak));
    } else if (value.isCompleted && !_selesaiDitangani) {
      _selesaiDitangani = true;
      if (adaBerikut) unawaited(berikut());
    }
    notifyListeners();
  }
}
