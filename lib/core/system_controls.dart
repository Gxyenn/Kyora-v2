import 'package:flutter/services.dart';

/// Keputusan saat tombol PiP ditekan, meniru `onPipClick` Kotlin:
/// tak didukung -> fallback, coach belum pernah tampil -> coach dulu,
/// selain itu langsung masuk popup.
enum KeputusanPip { coach, masuk, fallback }

KeputusanPip putuskanKetukPip({
  required bool didukung,
  required bool coachSudahTampil,
}) {
  if (!didukung) return KeputusanPip.fallback;
  if (!coachSudahTampil) return KeputusanPip.coach;
  return KeputusanPip.masuk;
}

/// Rasio aspek PiP sebagai pecahan bulat dari ukuran video.
///
/// Android menolak rasio di luar 1:2,39..2,39:1 (`IllegalArgumentException`),
/// jadi rasio ekstrem (video sangat lebar/tegak) dijepit ke batas itu.
/// Ukuran tak valid jatuh ke 16:9, sama seperti bawaan Kotlin.
(int, int) rasioPip(double lebar, double tinggi) {
  if (lebar <= 0 || tinggi <= 0 || !lebar.isFinite || !tinggi.isFinite) {
    return (16, 9);
  }
  final rasio = lebar / tinggi;
  if (rasio > 2.39) return (239, 100);
  if (rasio < 1 / 2.39) return (100, 239);
  var w = lebar.round();
  var h = tinggi.round();
  if (w <= 0 || h <= 0) return (16, 9);
  final g = _gcd(w, h);
  w ~/= g;
  h ~/= g;
  // Ukuran ganjil (mis. 1919x1079) menghasilkan pecahan raksasa; skalakan
  // ke penyebut <= 1000 tanpa mengubah rasio secara berarti.
  if (w > 1000 || h > 1000) {
    final skala = 1000 / (w > h ? w : h);
    w = (w * skala).round().clamp(1, 1000);
    h = (h * skala).round().clamp(1, 1000);
  }
  return (w, h);
}

int _gcd(int a, int b) {
  var x = a.abs();
  var y = b.abs();
  while (y != 0) {
    final t = x % y;
    x = y;
    y = t;
  }
  return x == 0 ? 1 : x;
}

/// Auto-enter PiP (Home ditekan selagi nonton) hanya saat pengguna memang
/// sedang ingin memutar: video siap, tanpa error, belum selesai.
bool bolehAutoEnterPip({
  required bool inginMain,
  required bool terinisialisasi,
  required bool adaError,
  required bool selesai,
}) => inginMain && terinisialisasi && !adaError && !selesai;

/// Wakelock eksplisit selama pemutar aktif di layar Watch (termasuk jeda
/// dan di dalam PiP), setara `keepScreenOn` PlayerView Kotlin. Mati saat
/// video belum siap / error, dan dilepas saat keluar dari Watch.
bool perluKeepScreenOn({
  required bool terinisialisasi,
  required bool adaError,
}) => terinisialisasi && !adaError;

/// Orientasi layar penuh: mendatar mengikuti sensor (dua sisi), sama
/// seperti `SCREEN_ORIENTATION_SENSOR_LANDSCAPE` Kotlin.
const List<DeviceOrientation> orientasiLayarPenuh = [
  DeviceOrientation.landscapeLeft,
  DeviceOrientation.landscapeRight,
];

/// Keluar layar penuh TIDAK memaksa portrait: kembali ke sensor
/// (`SCREEN_ORIENTATION_UNSPECIFIED` Kotlin), jadi posisi pegang
/// pengguna yang menentukan.
const List<DeviceOrientation> orientasiKeluarLayarPenuh = [
  DeviceOrientation.portraitUp,
  DeviceOrientation.portraitDown,
  DeviceOrientation.landscapeLeft,
  DeviceOrientation.landscapeRight,
];

/// Fraksi HUD volume/kecerahan persis Kotlin: dijepit 0..1.
double fraksiHud(double nilai) => nilai.clamp(0.0, 1.0);

/// Ikon volume mati pada fraksi <= 0,01 (`volumeIcon` Kotlin).
bool volumeBisu(double fraksi) => fraksi <= 0.01;

/// Kecerahan layar, volume media sistem, wakelock & Picture-in-Picture
/// lewat MethodChannel native (`MainActivity.kt`). Fallback aman bila
/// platform tidak mendukung.
abstract final class SystemControls {
  static const _channel = MethodChannel('kyora/system');

  static void Function(bool inPip)? _onPipModeChanged;
  static void Function(String aksi)? _onPipAction;
  static void Function()? _onPipWillEnter;
  static void Function(Map<String, Object?> keadaan)? _onAppVisibility;
  static bool _handlerTerpasang = false;

  static void _pasangHandler() {
    if (_handlerTerpasang) return;
    _handlerTerpasang = true;
    _channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'pipModeChanged':
          _onPipModeChanged?.call(call.arguments == true);
        case 'pipAction':
          final aksi = call.arguments;
          if (aksi is String) _onPipAction?.call(aksi);
        case 'pipWillEnter':
          _onPipWillEnter?.call();
        case 'appVisibility':
          final arg = call.arguments;
          if (arg is Map) {
            _onAppVisibility?.call(arg.map((k, v) => MapEntry('$k', v)));
          }
      }
      return null;
    });
  }

  /// Pasang penerima visibilitas aplikasi dari native (onStart/onStop
  /// Android + layar interaktif + PiP + halaman lain dari Kyora).
  /// Dipakai sesi Kyroom global; tidak menimpa handler PiP.
  static void pasangHandlerVisibilitas(
    void Function(Map<String, Object?> keadaan) onVisibility,
  ) {
    _onAppVisibility = onVisibility;
    _pasangHandler();
  }

  /// Pasang penerima event PiP dari native: perubahan mode masuk/keluar,
  /// aksi panel PiP (`playPause`/`next`/`prev`), dan isyarat pengguna
  /// akan meninggalkan aplikasi selagi auto-enter bersenjata (supaya
  /// lifecycle tidak menjeda video yang sedang masuk PiP).
  static void pasangHandlerPip({
    required void Function(bool inPip) onModeChanged,
    required void Function(String aksi) onAction,
    required void Function() onWillEnter,
  }) {
    _onPipModeChanged = onModeChanged;
    _onPipAction = onAction;
    _onPipWillEnter = onWillEnter;
    _pasangHandler();
  }

  /// Lepas penerima event PiP (keluar dari Watch). Handler channel tetap
  /// terpasang tetapi tidak lagi meneruskan ke mana pun.
  static void lepasHandlerPip() {
    _onPipModeChanged = null;
    _onPipAction = null;
    _onPipWillEnter = null;
  }

  static Future<double> getBrightness() async {
    try {
      final value = await _channel.invokeMethod<double>('getBrightness');
      return (value ?? 0.5).clamp(0.02, 1.0);
    } catch (_) {
      return 0.5;
    }
  }

  static Future<void> setBrightness(double value) async {
    try {
      await _channel.invokeMethod<void>('setBrightness', {
        'value': value.clamp(0.02, 1.0),
      });
    } catch (_) {}
  }

  static Future<void> resetBrightness() async {
    try {
      await _channel.invokeMethod<void>('resetBrightness');
    } catch (_) {}
  }

  static Future<double> getVolume() async {
    try {
      final value = await _channel.invokeMethod<double>('getVolume');
      return (value ?? 1.0).clamp(0.0, 1.0);
    } catch (_) {
      return 1.0;
    }
  }

  /// Atur volume media sistem; mengembalikan fraksi SEBENARNYA setelah
  /// pembulatan ke langkah volume perangkat (untuk HUD yang jujur),
  /// atau nilai yang diminta bila platform tidak menjawab.
  static Future<double> setVolume(double value) async {
    final target = value.clamp(0.0, 1.0);
    try {
      final aktual = await _channel.invokeMethod<double>('setVolume', {
        'value': target,
      });
      return (aktual ?? target).clamp(0.0, 1.0);
    } catch (_) {
      return target;
    }
  }

  /// `FLAG_KEEP_SCREEN_ON` native; tanpa paket wakelock tambahan.
  static Future<void> setKeepScreenOn(bool nyala) async {
    try {
      await _channel.invokeMethod<void>('setKeepScreenOn', {'value': nyala});
    } catch (_) {}
  }

  static Future<bool> openUrl(String url) async {
    try {
      final ok = await _channel.invokeMethod<bool>('openUrl', {'url': url});
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Serahkan video ke aplikasi pemutar lain ("Putar di aplikasi lain"),
  /// jalan keluar fallback PiP Kotlin untuk HP tanpa dukungan popup.
  static Future<bool> openVideoExternal(String url) async {
    try {
      final ok = await _channel.invokeMethod<bool>('openVideoExternal', {
        'url': url,
      });
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Perangkat mendukung PiP: Android 8+ dan fitur sistemnya ada
  /// (`FEATURE_PICTURE_IN_PICTURE`, sama seperti `pipDidukung` Kotlin).
  static Future<bool> isPipSupported() async {
    try {
      final ok = await _channel.invokeMethod<bool>('isPipSupported');
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> isInPip() async {
    try {
      final ok = await _channel.invokeMethod<bool>('isInPip');
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Sinkronkan keadaan PiP ke native: persenjatai auto-enter saat Home
  /// ditekan (Android 12+ `setAutoEnterEnabled`, di bawahnya
  /// `onUserLeaveHint`), perbarui RemoteAction panel (putar/jeda +
  /// sebelumnya/berikutnya) dan rasio aspek dari video.
  static Future<void> setPipState({
    required bool autoEnter,
    required bool isPlaying,
    required bool hasNext,
    required bool hasPrev,
    required int aspectWidth,
    required int aspectHeight,
  }) async {
    try {
      await _channel.invokeMethod<void>('setPipState', {
        'autoEnter': autoEnter,
        'isPlaying': isPlaying,
        'hasNext': hasNext,
        'hasPrev': hasPrev,
        'aspectWidth': aspectWidth,
        'aspectHeight': aspectHeight,
      });
    } catch (_) {}
  }

  /// Masuk PiP sekarang (tombol PiP). Native mencoba dengan RemoteAction
  /// dulu, jatuh ke popup polos bila sistem menolak, dan mengembalikan
  /// false bila tetap gagal (Dart menampilkan fallback).
  static Future<bool> enterPip({
    required bool isPlaying,
    required bool hasNext,
    required bool hasPrev,
    required int aspectWidth,
    required int aspectHeight,
  }) async {
    try {
      final ok = await _channel.invokeMethod<bool>('enterPip', {
        'isPlaying': isPlaying,
        'hasNext': hasNext,
        'hasPrev': hasPrev,
        'aspectWidth': aspectWidth,
        'aspectHeight': aspectHeight,
      });
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }
}
