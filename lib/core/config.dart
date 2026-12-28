/// Identifier layanan — sama dengan aplikasi Kotlin (`AccountConfig`/`ApiConfig`).
///
/// Server Kyora sekarang berjalan di VPS sendiri. Alamatnya diberikan saat build
/// lewat `--dart-define=KYORA_BACKEND_URL=...` (Kotlin: variabel lingkungan
/// `KYORA_BACKEND_URL` / GitHub `vars.KYORA_BACKEND_URL`), jadi tidak ada alamat
/// server yang dipaku di kode.
///
/// Seluruh katalog lewat proksi backend (`<backend>/anime/...`), bukan penyedia
/// langsung: kunci katalog hanya hidup sebagai secret server. Parameter `source`
/// tidak pernah dikirim (penyedia membalas 404 bila ada).
abstract final class AppConfig {
  /// Developer Utama, sama dengan `AccountConfig.isOwner` di Kotlin. Server
  /// tetap yang menegakkan izinnya; ini hanya menentukan tombol yang tampil.
  static bool isOwner(String email) =>
      email.trim().toLowerCase() == 'gxyenndev@gmail.com';

  static const String _backendMentah = String.fromEnvironment(
    'KYORA_BACKEND_URL',
  );

  /// Alamat backend tanpa garis miring di akhir. Kosong = belum dikonfigurasi.
  static String get backendUrl {
    var v = _backendMentah.trim();
    while (v.endsWith('/')) {
      v = v.substring(0, v.length - 1);
    }
    return v;
  }

  static bool get backendConfigured => backendUrl.isNotEmpty;

  /// Server akun/komentar/sinkronisasi (`KyoraCloud`).
  static String get cloudBase => backendUrl;

  /// Proksi katalog anime di backend (`ApiConfig.CATALOG_BASE + CATALOG_PATH`).
  static String get catalogBase => '$backendUrl/anime';

  static const googleClientId =
      '836836326925-q767ho4qqb306mnlhj13kshl0nm1p493.apps.googleusercontent.com';

  /// Token bersama APK ↔ backend (`x-kyora-token`), bukan token akun.
  static const cloudToken = String.fromEnvironment('KYORA_API_TOKEN');

  /// User-Agent aplikasi saat memanggil katalog.
  static const apiUserAgent = 'Kyora/1.0 (Android)';

  /// User-Agent cadangan berkas video (dipakai bila API tidak mengirim
  /// `stream_headers`). Sama dengan `STREAM_FALLBACK_USER_AGENT` di Kotlin.
  static const streamAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';

  /// Situs resmi & halaman privasi (`KyoraLinks`).
  static const site = 'https://kyorastream.vercel.app';
  static const privacyUrl = '$site/privasi';

  /// Versi aplikasi yang tampil di splash (sama dengan `version` pubspec).
  static const appVersion = String.fromEnvironment(
    'KYORA_VERSION_NAME',
    defaultValue: '3.0.10',
  );
  static const appVersionCode = int.fromEnvironment(
    'KYORA_VERSION_CODE',
    defaultValue: 30010,
  );
}

/// Header video menurut host — port `ApiConfig.headerStream` Kotlin.
/// Mengembalikan `null` bila URL bukan salah satunya (pakai header dari API).
Map<String, String>? headerStream(String url) {
  final u = url.trim().toLowerCase();
  if (u.isEmpty) return null;
  final tanpaSkema = u.contains('://') ? u.split('://')[1] : u;
  final host = tanpaSkema.split('/').first.split('?').first;
  final path = tanpaSkema.contains('/')
      ? tanpaSkema.substring(tanpaSkema.indexOf('/') + 1).split('?').first
      : '';
  const ua = AppConfig.streamAgent;
  if (host == 'ok.ru' ||
      host.endsWith('.ok.ru') ||
      host.contains('okcdn') ||
      host.contains('mycdn.me')) {
    return {
      'Referer': 'https://ok.ru/',
      'Origin': 'https://ok.ru',
      'User-Agent': ua,
    };
  }
  if (host.contains('pixeldrain')) {
    return {'Referer': 'https://pixeldrain.com/', 'User-Agent': ua};
  }
  if (host.contains('yourupload')) {
    return {'Referer': 'https://www.yourupload.com/', 'User-Agent': ua};
  }
  if (host.contains('mp4upload')) {
    return {'Referer': 'https://www.mp4upload.com/', 'User-Agent': ua};
  }
  if (path.endsWith('.m3u8')) {
    return {
      'Referer': 'https://play.xtwap.top/',
      'Origin': 'https://play.xtwap.top',
      'User-Agent': ua,
    };
  }
  return null;
}

class AppFailure implements Exception {
  const AppFailure(this.message, {this.status});
  final String message;
  final int? status;
  @override
  String toString() => message;
}

String friendlyError(Object error) => error is AppFailure
    ? error.message
    : 'Belum bisa terhubung. Periksa koneksi internet lalu coba lagi.';
