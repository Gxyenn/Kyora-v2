import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kyora/core/system_controls.dart';

void main() {
  group('rasioPip', () {
    test('ukuran video umum direduksi jadi pecahan kecil', () {
      expect(rasioPip(1920, 1080), (16, 9));
      expect(rasioPip(1280, 960), (4, 3));
      expect(rasioPip(720, 1280), (9, 16));
    });

    test('rasio ekstrem dijepit ke batas Android 2,39:1', () {
      expect(rasioPip(3440, 1080), (239, 100));
      expect(rasioPip(1080, 3440), (100, 239));
    });

    test('ukuran tak valid jatuh ke 16:9', () {
      expect(rasioPip(0, 0), (16, 9));
      expect(rasioPip(-1920, 1080), (16, 9));
      expect(rasioPip(double.nan, 1080), (16, 9));
      expect(rasioPip(double.infinity, 1080), (16, 9));
    });

    test('ukuran ganjil diskalakan, rasio tetap dekat', () {
      final (w, h) = rasioPip(1919, 1079);
      expect(w, lessThanOrEqualTo(1000));
      expect(h, lessThanOrEqualTo(1000));
      expect(w / h, closeTo(1919 / 1079, 0.01));
    });
  });

  group('putuskanKetukPip', () {
    test('tak didukung selalu fallback, coach atau bukan', () {
      expect(
        putuskanKetukPip(didukung: false, coachSudahTampil: false),
        KeputusanPip.fallback,
      );
      expect(
        putuskanKetukPip(didukung: false, coachSudahTampil: true),
        KeputusanPip.fallback,
      );
    });

    test('coach hanya sekali: pertama coach, berikutnya langsung masuk', () {
      expect(
        putuskanKetukPip(didukung: true, coachSudahTampil: false),
        KeputusanPip.coach,
      );
      expect(
        putuskanKetukPip(didukung: true, coachSudahTampil: true),
        KeputusanPip.masuk,
      );
    });
  });

  group('bolehAutoEnterPip', () {
    test('hanya saat ingin main, siap, tanpa error, belum selesai', () {
      expect(
        bolehAutoEnterPip(
          inginMain: true,
          terinisialisasi: true,
          adaError: false,
          selesai: false,
        ),
        isTrue,
      );
      for (final kasus in [
        (
          inginMain: false,
          terinisialisasi: true,
          adaError: false,
          selesai: false,
        ),
        (
          inginMain: true,
          terinisialisasi: false,
          adaError: false,
          selesai: false,
        ),
        (
          inginMain: true,
          terinisialisasi: true,
          adaError: true,
          selesai: false,
        ),
        (
          inginMain: true,
          terinisialisasi: true,
          adaError: false,
          selesai: true,
        ),
      ]) {
        expect(
          bolehAutoEnterPip(
            inginMain: kasus.inginMain,
            terinisialisasi: kasus.terinisialisasi,
            adaError: kasus.adaError,
            selesai: kasus.selesai,
          ),
          isFalse,
        );
      }
    });
  });

  group('perluKeepScreenOn', () {
    test('nyala selama pemutar siap dan tanpa error', () {
      expect(perluKeepScreenOn(terinisialisasi: true, adaError: false), isTrue);
      expect(
        perluKeepScreenOn(terinisialisasi: false, adaError: false),
        isFalse,
      );
      expect(perluKeepScreenOn(terinisialisasi: true, adaError: true), isFalse);
    });
  });

  group('orientasi', () {
    test('layar penuh mendatar dua sisi (sensor landscape)', () {
      expect(orientasiLayarPenuh, [
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    });

    test('keluar layar penuh sensor penuh, tidak memaksa portrait', () {
      expect(orientasiKeluarLayarPenuh, hasLength(4));
      expect(orientasiKeluarLayarPenuh, containsAll(DeviceOrientation.values));
    });
  });

  group('HUD volume', () {
    test('fraksi dijepit 0..1', () {
      expect(fraksiHud(-0.5), 0);
      expect(fraksiHud(0.42), 0.42);
      expect(fraksiHud(1.5), 1);
    });

    test('ikon bisu pada fraksi <= 0,01 persis Kotlin', () {
      expect(volumeBisu(0), isTrue);
      expect(volumeBisu(0.01), isTrue);
      expect(volumeBisu(0.02), isFalse);
      expect(volumeBisu(1), isFalse);
    });
  });
}
