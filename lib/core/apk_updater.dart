import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

/// Pembaruan APK in-app — port `update/ApkUpdater.kt` + `UpdateScreen.kt`.
///
/// Unduhan sepenuhnya milik aplikasi (progres, ulang), tetapi dialog
/// "Pasang aplikasi ini?" milik sistem Android dan tidak bisa dilewati
/// aplikasi mana pun. Begitu unduhan selesai Kyora langsung membuka dialog
/// itu (lewat FileProvider native) supaya pengguna tinggal menekan "Pasang".
///
/// Berkas disimpan di `filesDir/update/` (persis Kotlin): di Flutter itu
/// [getApplicationSupportDirectory] + `update/`, dan hanya folder itu yang
/// dibuka FileProvider (`res/xml/kyora_paths.xml`).

/// Fase layar pembaruan, cermin `UpdatePhase` Kotlin.
enum ApkUpdatePhase { menyiapkan, mengunduh, siapDipasang, memasang, gagal }

/// Galat updater dengan pesan siap tampil ke pengguna.
class ApkUpdateException implements Exception {
  const ApkUpdateException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Progres unduhan. [total] <= 0 berarti ukuran tidak diketahui server.
class ApkDownloadProgress {
  const ApkDownloadProgress({required this.received, required this.total});
  final int received;
  final int total;

  /// 0..1, atau null bila total tidak diketahui (progres tak tentu).
  double? get fraction => total > 0 ? (received / total).clamp(0.0, 1.0) : null;
}

/// Logika murni updater (tanpa I/O) supaya gampang diuji.
abstract final class ApkUpdateLogic {
  /// APK Kyora jauh lebih besar dari ini; ukuran sekecil ini berarti
  /// unduhan terputus (ambang yang sama dengan Kotlin).
  static const int minApkBytes = 32 * 1024;

  static const String apkMime = 'application/vnd.android.package-archive';

  /// Content-Type yang masih masuk akal untuk berkas APK. GitHub Release
  /// menyajikan aset sebagai `application/octet-stream`; halaman galat
  /// HTML (`text/html`) harus ditolak sebelum disimpan.
  static const Set<String> acceptableContentTypes = {
    apkMime,
    'application/octet-stream',
    'binary/octet-stream',
    'application/zip',
    'application/x-zip-compressed',
    'application/x-download',
  };

  /// Nama berkas tujuan, cermin `targetFile()` Kotlin.
  static String apkFileName(String version) {
    final safe = (version.trim().isEmpty ? 'latest' : version.trim())
        .replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    return 'Kyora-$safe.apk';
  }

  /// APK adalah arsip ZIP: empat byte pertama `PK\x03\x04`.
  static bool hasZipMagic(List<int> header) =>
      header.length >= 4 &&
      header[0] == 0x50 && // P
      header[1] == 0x4B && // K
      header[2] == 0x03 &&
      header[3] == 0x04;

  /// Kosong/tidak dikirim server masih diterima — magic bytes yang
  /// menentukan. Yang ditolak hanya tipe yang jelas bukan berkas biner.
  static bool isAcceptableContentType(String? contentType) {
    if (contentType == null) return true;
    final type = contentType.split(';').first.trim().toLowerCase();
    return type.isEmpty || acceptableContentTypes.contains(type);
  }

  /// Pesan galat bila hasil unduhan tidak layak dipasang, null bila layak.
  static String? validateDownload({
    required int received,
    required int total,
    required List<int> header,
  }) {
    if (total > 0 && received != total) {
      return 'Berkas APK tidak lengkap — coba unduh lagi';
    }
    if (received < minApkBytes) {
      return 'Berkas APK tidak lengkap — coba unduh lagi';
    }
    if (!hasZipMagic(header)) {
      return 'Berkas unduhan bukan APK — coba unduh lagi';
    }
    return null;
  }
}

/// Mengunduh APK rilis ke `filesDir/update/` dengan progres.
///
/// Ditulis ke berkas `.part` dulu lalu diganti nama setelah lolos
/// verifikasi, jadi berkas setengah jadi tidak pernah diserahkan ke
/// pemasang (Kotlin menulis langsung; ini pengaman tambahan).
class ApkDownloader {
  ApkDownloader({
    http.Client? client,
    Future<Directory> Function()? baseDirectory,
  }) : _client = client,
       _baseDirectory = baseDirectory ?? getApplicationSupportDirectory;

  final http.Client? _client;
  final Future<Directory> Function() _baseDirectory;

  /// Folder `update/` di penyimpanan internal aplikasi.
  Future<Directory> updateDirectory() async {
    final base = await _baseDirectory();
    final dir = Directory('${base.path}/update');
    await dir.create(recursive: true);
    return dir;
  }

  /// Hapus APK lama (dan sisa `.part`) selain [keepPath] bila diberikan.
  /// Kegagalan menghapus diabaikan: berkas lama tidak boleh menggagalkan
  /// pembaruan.
  static Future<void> cleanOldApks(Directory dir, {String? keepPath}) async {
    if (!await dir.exists()) return;
    await for (final entry in dir.list()) {
      if (entry is! File) continue;
      final name = entry.uri.pathSegments.last;
      final isApk =
          name.startsWith('Kyora-') &&
          (name.endsWith('.apk') || name.endsWith('.apk.part'));
      if (!isApk || entry.path == keepPath) continue;
      try {
        await entry.delete();
      } catch (_) {}
    }
  }

  /// Unduh [url] sebagai APK versi [version]. [onProgress] dipanggil
  /// selama byte mengalir; lempar [ApkUpdateException] bila gagal.
  Future<File> download({
    required String url,
    required String version,
    void Function(ApkDownloadProgress progress)? onProgress,
  }) async {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
      throw const ApkUpdateException('Tautan unduhan tidak valid');
    }
    final dir = await updateDirectory();
    final target = File('${dir.path}/${ApkUpdateLogic.apkFileName(version)}');
    final part = File('${target.path}.part');
    // APK versi lain/sisa unduhan lama dibersihkan sebelum mulai.
    await cleanOldApks(dir, keepPath: target.path);
    if (await part.exists()) {
      try {
        await part.delete();
      } catch (_) {}
    }

    final client = _client ?? http.Client();
    try {
      final request = http.Request('GET', uri)
        ..headers['Accept'] = ApkUpdateLogic.apkMime
        ..headers['User-Agent'] = 'Kyora/Android';
      final response = await client
          .send(request)
          .timeout(const Duration(seconds: 60));
      if (response.statusCode != 200) {
        // Buang badan galat supaya koneksi tidak menggantung.
        unawaited(response.stream.drain<void>().catchError((_) {}));
        throw ApkUpdateException('Unduhan gagal (HTTP ${response.statusCode})');
      }
      final contentType = response.headers['content-type'];
      if (!ApkUpdateLogic.isAcceptableContentType(contentType)) {
        unawaited(response.stream.drain<void>().catchError((_) {}));
        throw const ApkUpdateException(
          'Berkas unduhan bukan APK — coba unduh lagi',
        );
      }
      final total = response.contentLength ?? -1;
      var received = 0;
      final header = <int>[];
      final sink = part.openWrite();
      try {
        // Rilis APK bisa puluhan MB: yang dibatasi jeda antar-byte
        // (setara readTimeout 120 detik di Kotlin), bukan total waktu.
        await for (final chunk in response.stream.timeout(
          const Duration(seconds: 120),
        )) {
          if (header.length < 4) {
            header.addAll(chunk.take(4 - header.length));
          }
          sink.add(chunk);
          received += chunk.length;
          onProgress?.call(
            ApkDownloadProgress(received: received, total: total),
          );
        }
      } finally {
        await sink.close();
      }
      if (received == 0) {
        throw const ApkUpdateException('Badan unduhan kosong');
      }
      final problem = ApkUpdateLogic.validateDownload(
        received: received,
        total: total,
        header: header,
      );
      if (problem != null) throw ApkUpdateException(problem);
      if (total > 0) {
        onProgress?.call(ApkDownloadProgress(received: total, total: total));
      }
      if (await target.exists()) await target.delete();
      final file = await part.rename(target.path);
      await cleanOldApks(dir, keepPath: file.path);
      return file;
    } on ApkUpdateException {
      await _deleteQuietly(part);
      rethrow;
    } on TimeoutException {
      await _deleteQuietly(part);
      throw const ApkUpdateException('Unduhan terputus — coba unduh lagi');
    } catch (e) {
      await _deleteQuietly(part);
      throw ApkUpdateException('Unduhan gagal: $e');
    } finally {
      if (_client == null) client.close();
    }
  }

  static Future<void> _deleteQuietly(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {}
  }
}

/// Jembatan ke pemasang paket Android (native `update/ApkUpdater.kt`).
abstract interface class ApkInstaller {
  /// Apakah Android mengizinkan Kyora memasang APK (izin "sumber tidak
  /// dikenal"); selalu true sebelum Android 8.
  Future<bool> canInstall();

  /// Buka Setelan → izin pemasangan untuk Kyora. True bila layar terbuka.
  Future<bool> openInstallPermission();

  /// Serahkan berkas APK ke pemasang bawaan Android lewat FileProvider.
  /// Lempar [ApkUpdateException] bila dialog pemasang gagal dibuka.
  Future<void> install(File apk);
}

class MethodChannelApkInstaller implements ApkInstaller {
  const MethodChannelApkInstaller();

  static const _channel = MethodChannel('kyora/updater');

  @override
  Future<bool> canInstall() async {
    try {
      return await _channel.invokeMethod<bool>('canInstall') ?? false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> openInstallPermission() async {
    try {
      return await _channel.invokeMethod<bool>('openInstallPermission') ??
          false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> install(File apk) async {
    try {
      await _channel.invokeMethod<void>('install', {'path': apk.path});
    } on PlatformException catch (e) {
      throw ApkUpdateException(
        e.message ?? 'Cannot open the package installer',
      );
    } on MissingPluginException {
      throw const ApkUpdateException(
        'Pemasang tidak tersedia di perangkat ini',
      );
    }
  }
}
