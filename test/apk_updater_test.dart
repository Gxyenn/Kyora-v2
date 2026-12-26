import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kyora/core/apk_updater.dart';
import 'package:kyora/data/extra_models.dart';
import 'package:kyora/ui/screens/update_screen.dart';

/// Byte APK palsu yang lolos verifikasi: magic ZIP + isi secukupnya.
List<int> apkBytes([int size = 64 * 1024]) => [
  0x50,
  0x4B,
  0x03,
  0x04,
  ...List.filled(size - 4, 0),
];

http.StreamedResponse streamed(
  List<int> bytes, {
  int status = 200,
  String? contentType = 'application/octet-stream',
  int? contentLength,
  int chunk = 16 * 1024,
}) {
  Stream<List<int>> body() async* {
    for (var i = 0; i < bytes.length; i += chunk) {
      yield bytes.sublist(i, (i + chunk).clamp(0, bytes.length));
    }
  }

  return http.StreamedResponse(
    body(),
    status,
    contentLength: contentLength ?? bytes.length,
    headers: {'content-type': ?contentType},
  );
}

void main() {
  group('ApkUpdateLogic', () {
    test('nama berkas disanitasi seperti Kotlin', () {
      expect(ApkUpdateLogic.apkFileName('3.0.3'), 'Kyora-3.0.3.apk');
      expect(ApkUpdateLogic.apkFileName(''), 'Kyora-latest.apk');
      expect(ApkUpdateLogic.apkFileName('  '), 'Kyora-latest.apk');
      expect(
        ApkUpdateLogic.apkFileName('../../etc/passwd'),
        'Kyora-.._.._etc_passwd.apk',
      );
      expect(ApkUpdateLogic.apkFileName('v1 beta+2'), 'Kyora-v1_beta_2.apk');
    });

    test('magic bytes ZIP', () {
      expect(ApkUpdateLogic.hasZipMagic([0x50, 0x4B, 0x03, 0x04]), isTrue);
      expect(ApkUpdateLogic.hasZipMagic(apkBytes()), isTrue);
      expect(ApkUpdateLogic.hasZipMagic('<html>'.codeUnits), isFalse);
      expect(ApkUpdateLogic.hasZipMagic([0x50, 0x4B]), isFalse);
      expect(ApkUpdateLogic.hasZipMagic(const []), isFalse);
    });

    test('content-type yang diterima/ditolak', () {
      expect(
        ApkUpdateLogic.isAcceptableContentType(
          'application/vnd.android.package-archive',
        ),
        isTrue,
      );
      expect(
        ApkUpdateLogic.isAcceptableContentType(
          'application/octet-stream; charset=binary',
        ),
        isTrue,
      );
      expect(ApkUpdateLogic.isAcceptableContentType(null), isTrue);
      expect(ApkUpdateLogic.isAcceptableContentType(''), isTrue);
      expect(
        ApkUpdateLogic.isAcceptableContentType('text/html; charset=utf-8'),
        isFalse,
      );
      expect(
        ApkUpdateLogic.isAcceptableContentType('application/json'),
        isFalse,
      );
    });

    test('validateDownload: ukuran, kelengkapan, magic', () {
      final header = apkBytes().take(4).toList();
      expect(
        ApkUpdateLogic.validateDownload(
          received: 64 * 1024,
          total: 64 * 1024,
          header: header,
        ),
        isNull,
      );
      // Total tidak diketahui: cukup ukuran + magic.
      expect(
        ApkUpdateLogic.validateDownload(
          received: 64 * 1024,
          total: -1,
          header: header,
        ),
        isNull,
      );
      expect(
        ApkUpdateLogic.validateDownload(
          received: 1000,
          total: 1000,
          header: header,
        ),
        contains('tidak lengkap'),
      );
      expect(
        ApkUpdateLogic.validateDownload(
          received: 40 * 1024,
          total: 64 * 1024,
          header: header,
        ),
        contains('tidak lengkap'),
      );
      expect(
        ApkUpdateLogic.validateDownload(
          received: 64 * 1024,
          total: 64 * 1024,
          header: '<htm'.codeUnits,
        ),
        contains('bukan APK'),
      );
    });

    test('progres: fraksi null bila total tidak diketahui', () {
      expect(
        const ApkDownloadProgress(received: 5, total: -1).fraction,
        isNull,
      );
      expect(const ApkDownloadProgress(received: 1, total: 4).fraction, 0.25);
      expect(const ApkDownloadProgress(received: 9, total: 4).fraction, 1.0);
    });
  });

  group('ApkDownloader', () {
    late Directory base;
    setUp(() async {
      base = await Directory.systemTemp.createTemp('kyora-updater-test');
    });
    tearDown(() async {
      if (await base.exists()) await base.delete(recursive: true);
    });

    ApkDownloader downloader(http.Client client) =>
        ApkDownloader(client: client, baseDirectory: () async => base);

    test(
      'unduh sukses: progres, berkas di update/, APK lama dibersihkan',
      () async {
        final updateDir = Directory('${base.path}/update')
          ..createSync(recursive: true);
        File('${updateDir.path}/Kyora-0.0.1.apk').writeAsBytesSync([1, 2, 3]);
        File('${updateDir.path}/Kyora-0.0.2.apk.part').writeAsBytesSync([1]);
        File('${updateDir.path}/lain.txt').writeAsStringSync('jangan dihapus');

        late http.Request seen;
        final client = MockClient.streaming((request, body) async {
          seen = request as http.Request;
          return streamed(apkBytes());
        });
        final progresses = <ApkDownloadProgress>[];
        final file = await downloader(client).download(
          url: 'https://example.com/Kyora.apk',
          version: '3.0.3',
          onProgress: progresses.add,
        );

        expect(file.path, '${updateDir.path}/Kyora-3.0.3.apk');
        expect(await file.length(), 64 * 1024);
        expect(seen.headers['Accept'], ApkUpdateLogic.apkMime);
        expect(seen.headers['User-Agent'], 'Kyora/Android');
        expect(progresses, isNotEmpty);
        expect(progresses.last.fraction, 1.0);
        expect(
          progresses.map((p) => p.received).toList(),
          orderedEquals([...progresses.map((p) => p.received)]..sort()),
        );
        // APK lama + sisa .part hilang, berkas lain utuh.
        expect(File('${updateDir.path}/Kyora-0.0.1.apk').existsSync(), isFalse);
        expect(
          File('${updateDir.path}/Kyora-0.0.2.apk.part').existsSync(),
          isFalse,
        );
        expect(File('${file.path}.part').existsSync(), isFalse);
        expect(File('${updateDir.path}/lain.txt').existsSync(), isTrue);
      },
    );

    test('HTTP galat ditolak dan .part dibersihkan', () async {
      final client = MockClient.streaming(
        (request, body) async => streamed(
          'not found'.codeUnits,
          status: 404,
          contentType: 'text/plain',
        ),
      );
      await expectLater(
        downloader(
          client,
        ).download(url: 'https://example.com/x.apk', version: '3.0.3'),
        throwsA(
          isA<ApkUpdateException>().having(
            (e) => e.message,
            'message',
            'Unduhan gagal (HTTP 404)',
          ),
        ),
      );
      expect(
        File('${base.path}/update/Kyora-3.0.3.apk.part').existsSync(),
        isFalse,
      );
    });

    test('halaman HTML (content-type) ditolak sebelum disimpan', () async {
      final client = MockClient.streaming(
        (request, body) async =>
            streamed(apkBytes(), contentType: 'text/html; charset=utf-8'),
      );
      await expectLater(
        downloader(
          client,
        ).download(url: 'https://example.com/x.apk', version: '3.0.3'),
        throwsA(
          isA<ApkUpdateException>().having(
            (e) => e.message,
            'message',
            contains('bukan APK'),
          ),
        ),
      );
    });

    test('magic bytes salah ditolak walau content-type meyakinkan', () async {
      final client = MockClient.streaming(
        (request, body) async => streamed(
          List.filled(64 * 1024, 0x3C),
          contentType: ApkUpdateLogic.apkMime,
        ),
      );
      await expectLater(
        downloader(
          client,
        ).download(url: 'https://example.com/x.apk', version: '3.0.3'),
        throwsA(
          isA<ApkUpdateException>().having(
            (e) => e.message,
            'message',
            contains('bukan APK'),
          ),
        ),
      );
      expect(File('${base.path}/update/Kyora-3.0.3.apk').existsSync(), isFalse);
    });

    test('unduhan terpotong (kurang dari content-length) ditolak', () async {
      final client = MockClient.streaming(
        (request, body) async =>
            streamed(apkBytes(40 * 1024), contentLength: 64 * 1024),
      );
      await expectLater(
        downloader(
          client,
        ).download(url: 'https://example.com/x.apk', version: '3.0.3'),
        throwsA(
          isA<ApkUpdateException>().having(
            (e) => e.message,
            'message',
            contains('tidak lengkap'),
          ),
        ),
      );
    });

    test('berkas terlalu kecil ditolak', () async {
      final client = MockClient.streaming(
        (request, body) async => streamed(apkBytes(1024)),
      );
      await expectLater(
        downloader(
          client,
        ).download(url: 'https://example.com/x.apk', version: '3.0.3'),
        throwsA(isA<ApkUpdateException>()),
      );
    });

    test('URL bukan http(s) ditolak tanpa jaringan', () async {
      final client = MockClient.streaming((request, body) async {
        fail('tidak boleh ada permintaan jaringan');
      });
      await expectLater(
        downloader(client).download(url: 'file:///etc/passwd', version: '1'),
        throwsA(isA<ApkUpdateException>()),
      );
    });

    test(
      'cleanOldApks hanya menghapus APK Kyora selain yang disimpan',
      () async {
        final dir = Directory('${base.path}/update')
          ..createSync(recursive: true);
        final keep = File('${dir.path}/Kyora-3.0.3.apk')..writeAsBytesSync([1]);
        File('${dir.path}/Kyora-3.0.2.apk').writeAsBytesSync([1]);
        Directory('${dir.path}/Kyora-folder.apk').createSync();
        await ApkDownloader.cleanOldApks(dir, keepPath: keep.path);
        expect(keep.existsSync(), isTrue);
        expect(File('${dir.path}/Kyora-3.0.2.apk').existsSync(), isFalse);
        expect(Directory('${dir.path}/Kyora-folder.apk').existsSync(), isTrue);
      },
    );
  });

  group('MethodChannelApkInstaller', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = MethodChannel('kyora/updater');
    final calls = <MethodCall>[];

    setUp(() {
      calls.clear();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call);
            return switch (call.method) {
              'canInstall' => true,
              'openInstallPermission' => true,
              _ => null,
            };
          });
    });
    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    test(
      'canInstall/openInstallPermission/install meneruskan ke native',
      () async {
        const installer = MethodChannelApkInstaller();
        expect(await installer.canInstall(), isTrue);
        expect(await installer.openInstallPermission(), isTrue);
        await installer.install(File('/data/files/update/Kyora-3.0.3.apk'));
        expect(calls.map((c) => c.method), [
          'canInstall',
          'openInstallPermission',
          'install',
        ]);
        expect(
          (calls.last.arguments as Map)['path'],
          '/data/files/update/Kyora-3.0.3.apk',
        );
      },
    );

    test('galat native jadi ApkUpdateException berpesan', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            throw PlatformException(
              code: 'INSTALL',
              message: 'Berkas APK tidak valid',
            );
          });
      const installer = MethodChannelApkInstaller();
      await expectLater(
        installer.install(File('/x.apk')),
        throwsA(
          isA<ApkUpdateException>().having(
            (e) => e.message,
            'message',
            'Berkas APK tidak valid',
          ),
        ),
      );
      expect(await installer.canInstall(), isFalse);
    });
  });

  group('UpdateScreen', () {
    final update = AppUpdate.fromJson({
      'version': '3.0.3',
      'version_code': 30003,
      'url': 'https://example.com/Kyora.apk',
      'notes': 'Perbaikan besar.',
      'mandatory': true,
    });

    Widget app(ApkDownloader downloader, ApkInstaller installer) => MaterialApp(
      home: UpdateScreen(
        mandatory: true,
        update: update,
        downloader: downloader,
        installer: installer,
      ),
    );

    testWidgets('auto-unduh lalu auto-instal bila izin sudah ada', (
      tester,
    ) async {
      final downloader = _FakeDownloader();
      final installer = _FakeInstaller(bolehInstal: true);
      await tester.pumpWidget(app(downloader, installer));
      await tester.pump();
      expect(find.text('Pembaruan Kyora'), findsOneWidget);
      expect(find.text('Perbaikan besar.'), findsOneWidget);
      expect(downloader.calls, 1);

      downloader.progress(const ApkDownloadProgress(received: 50, total: 100));
      await tester.pump();
      expect(find.text('Mengunduh… 50%'), findsOneWidget);

      downloader.succeed(File('/data/files/update/Kyora-3.0.3.apk'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pump();
      expect(installer.installed?.path, '/data/files/update/Kyora-3.0.3.apk');
      expect(find.text('Menunggu konfirmasi pemasangan…'), findsOneWidget);
      expect(
        find.text(
          'This update is required. You can use the app again '
          'after installing it.',
        ),
        findsOneWidget,
      );
      // Gerbang wajib: tidak ada tombol tunda.
      expect(find.text('Nanti saja'), findsNothing);
    });

    testWidgets('izin belum ada: layar izin dibuka, lalu instal menyusul', (
      tester,
    ) async {
      final downloader = _FakeDownloader();
      final installer = _FakeInstaller(bolehInstal: false);
      await tester.pumpWidget(app(downloader, installer));
      await tester.pump();
      downloader.succeed(File('/data/files/update/Kyora-3.0.3.apk'));
      await tester.pump();
      expect(find.text('Open install permission'), findsOneWidget);
      // Dibuka otomatis sekali setelah jeda 500 ms.
      await tester.pump(const Duration(milliseconds: 500));
      expect(installer.permissionOpens, 1);
      expect(installer.installed, isNull);

      // Pengguna menekan "sudah" padahal izin masih mati.
      await tester.tap(find.text('I have allowed it'));
      await tester.pump();
      expect(find.text('Install permission is still off'), findsOneWidget);

      // Izin dinyalakan di Setelan, kembali ke aplikasi (resume).
      installer.bolehInstal = true;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pump();
      expect(installer.installed, isNotNull);
    });

    testWidgets('unduhan gagal: pesan + coba lagi mengunduh ulang', (
      tester,
    ) async {
      final downloader = _FakeDownloader();
      final installer = _FakeInstaller(bolehInstal: true);
      await tester.pumpWidget(app(downloader, installer));
      await tester.pump();
      downloader.fail(const ApkUpdateException('Unduhan gagal (HTTP 404)'));
      await tester.pump();
      expect(find.text('Unduhan gagal (HTTP 404)'), findsOneWidget);

      await tester.tap(find.text('Try downloading again'));
      await tester.pump();
      expect(downloader.calls, 2);
      expect(find.text('Mengunduh… 0%'), findsOneWidget);
      // Selesaikan percobaan kedua supaya tidak ada timer menggantung.
      downloader.succeed(File('/data/files/update/Kyora-3.0.3.apk'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pump();
      expect(installer.installed, isNotNull);
    });
  });
}

class _FakeDownloader extends ApkDownloader {
  int calls = 0;
  Completer<File>? _completer;
  void Function(ApkDownloadProgress)? _onProgress;

  @override
  Future<File> download({
    required String url,
    required String version,
    void Function(ApkDownloadProgress progress)? onProgress,
  }) {
    calls++;
    _onProgress = onProgress;
    _completer = Completer<File>();
    return _completer!.future;
  }

  void progress(ApkDownloadProgress p) => _onProgress?.call(p);
  void succeed(File file) => _completer!.complete(file);
  void fail(Object error) => _completer!.completeError(error);
}

class _FakeInstaller implements ApkInstaller {
  _FakeInstaller({required this.bolehInstal});
  bool bolehInstal;
  int permissionOpens = 0;
  File? installed;

  @override
  Future<bool> canInstall() async => bolehInstal;

  @override
  Future<bool> openInstallPermission() async {
    permissionOpens++;
    return true;
  }

  @override
  Future<void> install(File apk) async => installed = apk;
}
