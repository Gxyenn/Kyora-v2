/// Public service identifiers match the audited Kotlin app. Shared application
/// keys are provided at build time, never stored in source control.
abstract final class AppConfig {
  static const catalogBase = 'https://velydocs.ai.studio/gxyenn/api/anime';
  static const source = 'kuramanime';
  static const cloudBase =
      'https://exroacinloirouierqkj.supabase.co/functions/v1/kyora';
  static const googleClientId =
      '836836326925-q767ho4qqb306mnlhj13kshl0nm1p493.apps.googleusercontent.com';
  static const catalogKey = String.fromEnvironment('KYORA_CATALOG_KEY');
  static const cloudToken = String.fromEnvironment('KYORA_API_TOKEN');
  static const streamReferer = 'https://v20.kuramanime.ing/';
  static const streamAgent =
      'Mozilla/5.0 (Linux; Android 13; Pixel 6) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/124.0.0.0 Mobile Safari/537.36';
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
