import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kyora/ui/theme.dart';
import 'package:kyora/ui/widgets/papan_clan.dart';
import 'package:kyora/ui/widgets/podium_papan.dart';
import 'package:kyora/ui/widgets/pratinjau_papan.dart';

void main() {
  group('warna peringkat Kotlin (bukan emas/perak/perunggu)', () {
    test('1 aksen, 2 biru, 3 perak, sisanya aksen', () {
      expect(warnaPeringkat(1), K.accent);
      expect(warnaPeringkat(2), const Color(0xFF3B82F6));
      expect(warnaPeringkat(3), const Color(0xFFC0C7D4));
      expect(warnaPeringkat(4), K.accent);
    });

    test('warna tier level 0..9', () {
      expect(warnaTierPapan(0), const Color(0xFF9AA3B2));
      expect(warnaTierPapan(3), K.gold);
      expect(warnaTierPapan(9), const Color(0xFFB794FF));
      expect(warnaTierPapan(99), const Color(0xFFB794FF));
    });
  });

  group('geometri podium', () {
    test('urutan kolom 2-1-3, flex dan tinggi balok', () {
      expect(urutanKolomPodium, [2, 1, 3]);
      expect(flexKolomPodium(1), 112);
      expect(flexKolomPodium(2), 92);
      expect(flexKolomPodium(3), 92);
      expect(tinggiBalokPodium(1), 92);
      expect(tinggiBalokPodium(2), 62);
      expect(tinggiBalokPodium(3), 44);
    });

    test('kemajuan masuk: tengah dulu, kiri, kanan', () {
      expect(kemajuanPodium(0, 1), 0);
      expect(kemajuanPodium(0.15, 2), 0);
      expect(kemajuanPodium(0.30, 3), 0);
      expect(kemajuanPodium(0.575, 2), closeTo(0.5, 1e-9));
      expect(kemajuanPodium(1, 1), 1);
      expect(kemajuanPodium(1, 2), 1);
      expect(kemajuanPodium(1, 3), 1);
    });

    test('daftar di bawah podium hanya peringkat 4..100', () {
      expect(tampilDiDaftarPeringkat(3), isFalse);
      expect(tampilDiDaftarPeringkat(4), isTrue);
      expect(tampilDiDaftarPeringkat(100), isTrue);
      expect(tampilDiDaftarPeringkat(101), isFalse);
    });
  });

  test('formatRupiah ala id-ID', () {
    expect(formatRupiah(0), '0');
    expect(formatRupiah(999), '999');
    expect(formatRupiah(1234567), '1.234.567');
    expect(formatRupiah(-1234), '-1.234');
  });

  group('tingkat clan', () {
    test('tier dan nama per 50 level', () {
      expect(tierDariLevelClan(1), 'bulat');
      expect(namaTingkatLevelClan(1), 'Dasar');
      expect(tierDariLevelClan(50), 'perisai');
      expect(namaTingkatLevelClan(200), 'Imperial');
      expect(tierDariLevelClan(1000), 'abadi');
      expect(namaTingkatLevelClan(1000), 'Abadi');
    });

    test('hash Java untuk palet warna clan', () {
      expect(hashJava(''), 0);
      expect(hashJava('a'), 97);
      expect(hashJava('abc'), 96354);
      expect(hashJava('clan-1') % 5, inInclusiveRange(0, 4));
    });
  });

  testWidgets('BannerTiga menampilkan judul, nama, nilai, angka balok', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: BannerTiga(
            label: 'LEVEL',
            aksen: Color(0xFF7052E8),
            baris: [
              BarisPapan(
                rank: 1,
                nama: 'Satu',
                avatar: '',
                nilai: 'Lv.10',
                keterangan: '1.000 XP',
              ),
              BarisPapan(
                rank: 2,
                nama: 'Dua',
                avatar: '',
                nilai: 'Lv.9',
                keterangan: '900 XP',
              ),
              BarisPapan(
                rank: 3,
                nama: 'Tiga',
                avatar: '',
                nilai: 'Lv.8',
                keterangan: '800 XP',
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Level Teratas'), findsOneWidget);
    expect(find.text('Peringkat Level'), findsOneWidget);
    expect(find.text('Satu'), findsOneWidget);
    expect(find.text('Dua'), findsOneWidget);
    expect(find.text('Tiga'), findsOneWidget);
    expect(find.text('Lv.10'), findsOneWidget);
    expect(find.text('1.000 XP'), findsOneWidget);
    // Angka balok podium 1/2/3 (huruf awal avatar memakai S/D/T).
    expect(find.text('1'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    // Juara di tengah: x Satu di antara Dua dan Tiga.
    final xSatu = tester.getCenter(find.text('Satu')).dx;
    expect(xSatu, greaterThan(tester.getCenter(find.text('Dua')).dx));
    expect(xSatu, lessThan(tester.getCenter(find.text('Tiga')).dx));
  });

  testWidgets('BannerTiga 320dp font besar tanpa overflow', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(
            size: Size(320, 640),
            textScaler: TextScaler.linear(1.3),
          ),
          child: Scaffold(
            body: Padding(
              padding: EdgeInsets.all(12),
              child: BannerTiga(
                label: 'GIVEAWAY',
                aksen: Color(0xFF10B981),
                baris: [
                  BarisPapan(
                    rank: 1,
                    nama: 'NamaSangatPanjangSekaliJuara',
                    avatar: '',
                    nilai: '1.234 hari',
                    keterangan: '567 penerima',
                  ),
                  BarisPapan(
                    rank: 2,
                    nama: 'PeringkatDuaPanjang',
                    avatar: '',
                    nilai: '987 hari',
                    keterangan: '400 penerima',
                  ),
                  BarisPapan(
                    rank: 3,
                    nama: 'PeringkatTigaPanjang',
                    avatar: '',
                    nilai: '876 hari',
                    keterangan: '321 penerima',
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Giveaway Teratas'), findsOneWidget);
    expect(find.text('567 penerima'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('PratinjauPapan 320dp font besar tanpa overflow', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 640),
            textScaler: TextScaler.linear(1.3),
          ),
          child: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(30),
              child: PratinjauPapan(
                baris: [
                  for (var i = 1; i <= 5; i++)
                    BarisPapan(
                      rank: i,
                      nama: 'NamaSangatPanjangSekali$i',
                      avatar: '',
                      nilai: 'Lv.24$i',
                      keterangan: '2.185 anggota',
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.text('NamaSangatPanjangSekali5'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('LencanaPeringkat medali dan netral', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Row(
          children: [
            LencanaPeringkat(2, ukuran: 32),
            LencanaPeringkat(7, ukuran: 32),
          ],
        ),
      ),
    );
    expect(find.text('2'), findsOneWidget);
    expect(find.text('7'), findsOneWidget);
  });
}
