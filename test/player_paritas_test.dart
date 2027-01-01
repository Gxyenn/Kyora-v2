import 'dart:ui' show Offset, Size;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kyora/data/subtitle_parser.dart';
import 'package:kyora/state/mini_player.dart';
import 'package:kyora/ui/screens/watch_screen.dart';
import 'package:kyora/ui/widgets/pemutar_ui.dart';
import 'package:video_player/video_player.dart';

void main() {
  group('subtitle ASS/SSA', () {
    const ass = '''
[Script Info]
Title: Uji
ScriptType: v4.00+

[V4+ Styles]
Format: Name, Fontname, Fontsize
Style: Default,Arial,20

[Events]
Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text
Dialogue: 0,0:01:02.50,0:01:05.00,Default,,0,0,0,,{\\an8\\pos(10,10)}Halo, dunia\\Nbaris kedua
Comment: 0,0:01:03.00,0:01:04.00,Default,,0,0,0,,jangan tampil
Dialogue: 0,0:00:10.00,0:00:12.25,Default,,0,0,0,,{\\i1}Miring{\\i0} biasa\\hkeras
Dialogue: 0,0:00:20.00,0:00:20.00,Default,,0,0,0,,durasi nol dibuang
''';

    test('dialogue terparse, override dibuang, urut waktu', () {
      final cues = parseSubtitle(ass);
      expect(cues, hasLength(2));
      expect(cues[0].start, const Duration(seconds: 10));
      expect(cues[0].end, const Duration(seconds: 12, milliseconds: 250));
      expect(cues[0].text, 'Miring biasa\u00A0keras');
      expect(
        cues[1].start,
        const Duration(minutes: 1, seconds: 2, milliseconds: 500),
      );
      expect(cues[1].text, 'Halo, dunia\nbaris kedua');
      expect(cueAt(cues, const Duration(seconds: 11)), cues[0].text);
      expect(cueAt(cues, const Duration(seconds: 30)), '');
    });

    test('format field tidak baku tetap dibaca', () {
      const ssa = '''
[Events]
Format: Start, End, Text
Dialogue: 0:00:01.00,0:00:03.00,Teks, dengan koma
''';
      final cues = parseSubtitle(ssa);
      expect(cues, hasLength(1));
      expect(cues.single.text, 'Teks, dengan koma');
    });
  });

  group('subtitle VTT/SRT tidak regresi', () {
    test('VTT', () {
      const vtt = '''
WEBVTT

00:01.000 --> 00:03.500
<b>Halo</b> &amp; selamat

00:04.000 --> 00:05.000 align:start
Baris
''';
      final cues = parseSubtitle(vtt);
      expect(cues, hasLength(2));
      expect(cues[0].text, 'Halo & selamat');
      expect(cues[0].end, const Duration(seconds: 3, milliseconds: 500));
    });

    test('SRT', () {
      const srt = '''
1
00:00:01,000 --> 00:00:02,000
Satu

2
00:00:03,000 --> 00:00:04,000
Dua
''';
      final cues = parseSubtitle(srt);
      expect(cues.map((c) => c.text), ['Satu', 'Dua']);
    });
  });

  group('clamp resume Kotlin', () {
    test('dekat akhir dipotong ke durasi-1dtk, lewat durasi sama', () {
      const dur = Duration(minutes: 24);
      expect(
        clampResumePlayer(
          const Duration(minutes: 23, seconds: 59, milliseconds: 500),
          dur,
        ),
        const Duration(minutes: 23, seconds: 59),
      );
      expect(
        clampResumePlayer(const Duration(minutes: 30), dur),
        const Duration(minutes: 23, seconds: 59),
      );
    });
    test('posisi <=1dtk mulai dari awal', () {
      const dur = Duration(minutes: 24);
      expect(
        clampResumePlayer(const Duration(milliseconds: 800), dur),
        Duration.zero,
      );
      expect(clampResumePlayer(const Duration(seconds: 1), dur), Duration.zero);
      expect(
        clampResumePlayer(const Duration(seconds: 90), dur),
        const Duration(seconds: 90),
      );
    });
  });

  group('klasifikasi error persis Kotlin', () {
    test('jaringan', () {
      final h = klasifikasiErrorPlayer(
        'Unable to connect to host: UnknownHostException',
      );
      expect(h.kelas, KelasErrorPlayer.jaringan);
      expect(h.pesan, 'Koneksi ke server video terputus atau terlalu lambat.');
    });
    test('http dengan kode', () {
      final h = klasifikasiErrorPlayer(
        'InvalidResponseCodeException: Response code: 403',
      );
      expect(h.kelas, KelasErrorPlayer.http);
      expect(h.kodeHttp, 403);
      expect(h.pesan, 'Server video menolak permintaan berkas ini (HTTP 403).');
    });
    test('http tanpa kode', () {
      final h = klasifikasiErrorPlayer('ERROR_CODE_IO_FILE_NOT_FOUND');
      expect(h.pesan, 'Server video menolak permintaan berkas ini.');
    });
    test('dekoder dan parsing', () {
      expect(
        klasifikasiErrorPlayer('Decoder init failed: MediaCodec').pesan,
        'Format video ini tidak didukung oleh perangkat.',
      );
      expect(
        klasifikasiErrorPlayer('ParserException: malformed').pesan,
        'Berkas video rusak atau formatnya tidak dikenal.',
      );
    });
    test('posisi luar rentang dan lain', () {
      expect(
        klasifikasiErrorPlayer(
          'ERROR_CODE_IO_READ_POSITION_OUT_OF_RANGE',
        ).kelas,
        KelasErrorPlayer.posisiLuarRentang,
      );
      expect(
        klasifikasiErrorPlayer(null).pesan,
        'Terjadi kesalahan saat memuat video.',
      );
    });
  });

  group('HLS terenkripsi', () {
    test('EXT-X-KEY AES-128 ditolak, NONE lolos', () {
      expect(
        playlistHlsTerenkripsi(
          '#EXTM3U\n#EXT-X-KEY:METHOD=AES-128,URI="k.key"\nseg.ts',
        ),
        isTrue,
      );
      expect(
        playlistHlsTerenkripsi('#EXTM3U\n#EXT-X-KEY:METHOD=NONE\nseg.ts'),
        isFalse,
      );
      expect(
        playlistHlsTerenkripsi('#EXTM3U\n#EXT-X-TARGETDURATION:6\nseg.ts'),
        isFalse,
      );
    });
    test('SAMPLE-AES dan SESSION-KEY ditolak', () {
      expect(
        playlistHlsTerenkripsi('#EXT-X-KEY:METHOD=SAMPLE-AES,URI="skd://x"'),
        isTrue,
      );
      expect(
        playlistHlsTerenkripsi('#EXT-X-SESSION-KEY:METHOD=AES-128,URI="k"'),
        isTrue,
      );
    });
  });

  group('fraksi buffered', () {
    test('ujung terjauh / durasi, ter-clamp', () {
      final b = [
        DurationRange(Duration.zero, const Duration(seconds: 30)),
        DurationRange(const Duration(seconds: 40), const Duration(seconds: 90)),
      ];
      expect(fraksiBuffered(b, const Duration(seconds: 120)), 0.75);
      expect(fraksiBuffered(b, const Duration(seconds: 60)), 1.0);
      expect(fraksiBuffered(const [], const Duration(seconds: 60)), 0);
      expect(fraksiBuffered(b, Duration.zero), 0);
    });
  });

  group('geseran mini player', () {
    test('ter-clamp di dalam layar', () {
      const layar = Size(400, 800);
      // Jendela 176dp menempel kanan bawah: kanan maks 12, bawah maks 8.
      expect(
        clampGeserMini(const Offset(500, -900), layar),
        const Offset(12, -580),
      );
      expect(
        clampGeserMini(const Offset(-500, 200), layar),
        const Offset(-200, 8),
      );
      expect(
        clampGeserMini(const Offset(-20, -100), layar),
        const Offset(-20, -100),
      );
    });
  });

  group('format & kotak player persis Kotlin', () {
    test('formatWaktuPlayer 00:00 / 05:03 / 1:02:03', () {
      expect(formatWaktuPlayer(Duration.zero), '00:00');
      expect(
        formatWaktuPlayer(const Duration(minutes: 5, seconds: 3)),
        '05:03',
      );
      expect(
        formatWaktuPlayer(const Duration(hours: 1, minutes: 2, seconds: 3)),
        '1:02:03',
      );
    });

    test('formatKecepatanPlayer tanpa nol berlebih', () {
      expect(formatKecepatanPlayer(1), '1');
      expect(formatKecepatanPlayer(0.5), '0.5');
      expect(formatKecepatanPlayer(1.25), '1.25');
      expect(formatKecepatanPlayer(2), '2');
    });

    test('keterangan kualitas sheet resolusi', () {
      expect(keteranganKualitasPlayer('1080p'), 'Full HD');
      expect(keteranganKualitasPlayer('720p'), 'HD');
      expect(keteranganKualitasPlayer('480p'), 'Hemat data');
      expect(keteranganKualitasPlayer('auto'), '');
    });

    test('rasio kotak mengikuti video, Fill membesar 9,5%', () {
      expect(
        rasioKotakPlayer(aspekVideo: 16 / 9, fill: false),
        closeTo(16 / 9, 0.001),
      );
      expect(
        rasioKotakPlayer(aspekVideo: 16 / 9, fill: true),
        closeTo(16 / 9 / 1.095, 0.001),
      );
      expect(rasioKotakPlayer(aspekVideo: 4, fill: false), 2.6);
      expect(rasioKotakPlayer(aspekVideo: 0.5, fill: true), 1);
    });

    testWidgets('subtitle naik di atas kontrol lalu turun lagi', (
      tester,
    ) async {
      Widget app(bool kontrol) => MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              SubtitlePemutar(teks: 'Halo', kontrolTampil: kontrol),
            ],
          ),
        ),
      );
      double bawah() =>
          tester.widget<AnimatedPositioned>(find.byType(AnimatedPositioned)).bottom!;
      await tester.pumpWidget(app(false));
      expect(bawah(), 18);
      await tester.pumpWidget(app(true));
      // Beranimasi, bukan lompat: di tengah jalan belum sampai tujuan.
      await tester.pump(const Duration(milliseconds: 110));
      expect(bawah(), 64);
      final posisiTengah = tester.getBottomLeft(find.text('Halo')).dy;
      await tester.pumpAndSettle();
      final posisiAkhir = tester.getBottomLeft(find.text('Halo')).dy;
      expect(posisiTengah, greaterThan(posisiAkhir));
      await tester.pumpWidget(app(false));
      await tester.pumpAndSettle();
      expect(bawah(), 18);
    });

    test('auto-hide kontrol 4200ms', () {
      expect(durasiAutoHideKontrol, const Duration(milliseconds: 4200));
    });
  });
}
