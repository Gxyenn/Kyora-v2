import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kyora/data/clan.dart';
import 'package:kyora/ui/kyora_icons.dart';
import 'package:kyora/ui/screens/clan_beranda.dart';
import 'package:kyora/ui/screens/clan_cari.dart';
import 'package:kyora/ui/theme.dart';
import 'package:kyora/ui/widgets/chat_ui.dart';
import 'package:kyora/ui/widgets/clan_ui.dart';
import 'package:kyora/ui/widgets/gacha_ui.dart';
import 'package:kyora/ui/widgets/kyora_komponen.dart';
import 'package:kyora/ui/widgets/podium_papan.dart';

/// Gerbang redesign area sosial: kontras color block §2.3, baris
/// leaderboard/clan min56 §8, dan 320dp + font 200% tanpa overflow.

double _luminansi(Color c) {
  double kanal(double v) =>
      v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * kanal(c.r) + 0.7152 * kanal(c.g) + 0.0722 * kanal(c.b);
}

double _kontras(Color a, Color b) {
  final la = _luminansi(a), lb = _luminansi(b);
  final terang = math.max(la, lb), gelap = math.min(la, lb);
  return (terang + 0.05) / (gelap + 0.05);
}

Widget _bungkus(Widget anak, {double lebar = 390, double skalaFont = 1}) =>
    MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(
          size: Size(lebar, 800),
          textScaler: TextScaler.linear(skalaFont),
          disableAnimations: true,
        ),
        child: KyoraDimensScope(
          dimens: KyoraDimens.hitung(lebar),
          child: Scaffold(
            body: SingleChildScrollView(
              child: SizedBox(width: lebar, child: anak),
            ),
          ),
        ),
      ),
    );

Clan _clanPanjang() => Clan.fromJson({
  'id': 'c1',
  'name': 'Clan Penjaga Langit Malam Yang Sangat Panjang Sekali',
  'tag': 'KYORA',
  'level': 987,
  'member_count': 1234,
  'max_members': 2000,
  'min_level': 500,
  'equipped_color_hex': '#F5B301',
  'equipped_emblem_icon': 'naga',
});

ClanMember _anggotaPanjang() => ClanMember.fromJson({
  'user_id': 'u1',
  'name': 'Nama Anggota Yang Sangat Panjang Sekali',
  'role': 'officer',
  'level': 1234,
  'online': true,
  'bio': 'Bio yang juga sangat panjang dan tidak muat satu baris sama sekali',
});

void main() {
  group('kontras color block §2.3', () {
    test('bubble sendiri accent + onAccent lolos 4.5', () {
      expect(dekorasiGelembung(dariAku: true).color, K.accent);
      expect(dekorasiGelembung(dariAku: false).color, K.surface1);
      expect(_kontras(K.onAccent, K.accent), greaterThanOrEqualTo(4.5));
    });

    test('podium peringkat 1-3 onColor lolos 4.5', () {
      for (var rank = 1; rank <= 3; rank++) {
        final medali = warnaPeringkat(rank);
        expect(
          _kontras(onColor(medali), medali),
          greaterThanOrEqualTo(4.5),
          reason: 'rank $rank',
        );
      }
    });

    testWidgets('plat clan warna terang: teks putih lolos di gradien', (
      tester,
    ) async {
      await tester.pumpWidget(
        _bungkus(
          const PlatClan(
            tag: 'KYR',
            emblem: 'naga',
            warna: Color(0xFFF5B301),
            level: 10,
          ),
        ),
      );
      final gradien = tester
          .widgetList<Container>(find.byType(Container))
          .map((c) => c.decoration)
          .whereType<BoxDecoration>()
          .map((d) => d.gradient)
          .whereType<LinearGradient>()
          .single;
      for (final ujung in gradien.colors) {
        expect(
          _kontras(Colors.white, ujung),
          greaterThanOrEqualTo(4.5),
          reason: 'ujung $ujung',
        );
      }
    });

    test('chip tingkat gacha terpilih onColor lolos 4.5', () {
      for (final warna in warnaRaritasGacha.values) {
        expect(_kontras(onColor(warna), warna), greaterThanOrEqualTo(4.5));
      }
    });
  });

  group('ukuran baris §8', () {
    testWidgets('baris clan min56', (tester) async {
      await tester.pumpWidget(
        _bungkus(BarisClan(_clanPanjang(), nomor: 4, onTap: () {})),
      );
      expect(
        tester.getSize(find.byType(BarisClan)).height,
        greaterThanOrEqualTo(56),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('baris anggota clan min56', (tester) async {
      await tester.pumpWidget(
        _bungkus(
          BarisAnggotaClan(
            member: _anggotaPanjang(),
            weeklyXp: 123456,
            totalXp: 987654,
            onTap: () {},
          ),
        ),
      );
      expect(
        tester.getSize(find.byType(BarisAnggotaClan)).height,
        greaterThanOrEqualTo(56),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('KyoraListRow grup menu clan min56', (tester) async {
      await tester.pumpWidget(
        _bungkus(
          KyoraListGroup(
            label: 'Menu clan',
            baris: [
              KyoraListRow(
                judul: 'Chat',
                ikon: KyoraIcons.forum,
                warnaIkon: K.accentText,
                onTap: () {},
              ),
              KyoraListRow(
                judul: 'Keluarkan dari clan',
                subjudul: 'Tindakan ini tidak bisa dibatalkan',
                ikon: KyoraIcons.logout,
                jenis: KyoraJenisBaris.merusak,
                onTap: () {},
              ),
            ],
          ),
        ),
      );
      for (final baris in find.byType(KyoraListRow).evaluate()) {
        expect(
          tester.getSize(find.byWidget(baris.widget)).height,
          greaterThanOrEqualTo(56),
        );
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('kartu aksi gacha baris min56', (tester) async {
      await tester.pumpWidget(
        _bungkus(
          KartuAksiGacha(
            judul: 'Riwayat Tempa',
            sub: 'Hasil tempa terakhir clan',
            aksen: K.premium,
            onClick: () {},
          ),
        ),
      );
      expect(
        tester.getSize(find.byType(KartuAksiGacha)).height,
        greaterThanOrEqualTo(56),
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('320dp font 200%', () {
    Future<void> cek(WidgetTester tester, Widget anak) async {
      await tester.pumpWidget(_bungkus(anak, lebar: 320, skalaFont: 2));
      await tester.pump();
      expect(tester.takeException(), isNull);
    }

    testWidgets('baris clan nama/tag panjang', (tester) async {
      await cek(tester, BarisClan(_clanPanjang(), nomor: 12, onTap: () {}));
    });

    testWidgets('baris anggota clan nama/bio/XP panjang', (tester) async {
      await cek(
        tester,
        BarisAnggotaClan(
          member: _anggotaPanjang(),
          weeklyXp: 123456789,
          totalXp: 987654321,
          onTap: () {},
        ),
      );
    });

    testWidgets('banner podium tiga nama/nilai panjang', (tester) async {
      await cek(
        tester,
        BannerTiga(
          label: 'Giveaway',
          aksen: K.premium,
          baris: const [
            BarisPapan(
              rank: 1,
              nama: 'Nama Juara Pertama Yang Panjang',
              avatar: '',
              nilai: '1.234.567',
              keterangan: 'Kyrstal',
            ),
            BarisPapan(
              rank: 2,
              nama: 'Nama Juara Kedua Yang Panjang',
              avatar: '',
              nilai: '987.654',
              keterangan: 'Kyrstal',
            ),
            BarisPapan(
              rank: 3,
              nama: 'Nama Juara Ketiga Yang Panjang',
              avatar: '',
              nilai: '876.543',
              keterangan: 'Kyrstal',
            ),
          ],
        ),
      );
    });

    testWidgets('podium clan tiga clan panjang', (tester) async {
      await cek(
        tester,
        PodiumClan([
          _clanPanjang(),
          _clanPanjang(),
          _clanPanjang(),
        ], onTap: (_) {}),
      );
    });

    testWidgets('tombol summon + tab gacha', (tester) async {
      await cek(
        tester,
        Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: TombolSummonClan(
                    label: 'Tempa 10x',
                    emas: true,
                    harga: 123456,
                    aktif: true,
                    aksen: K.premium,
                    onClick: () {},
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TombolSummon(
                    label: 'Summon 10x',
                    utama: true,
                    harga: 123456,
                    bebas: false,
                    aktif: false,
                    aksen: K.accent,
                    onClick: () {},
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TabJenisGacha(pilih: 0, onPilih: (_) {}),
          ],
        ),
      );
    });

    testWidgets('popup gacha modal + strip raritas', (tester) async {
      await tester.pumpWidget(
        _bungkus(
          PopupGacha(
            judul: 'Hasil Tempa Clan Yang Panjang',
            aksen: K.premium,
            ikon: const Icon(KyoraIcons.gift, size: 40),
            onTutup: () {},
            child: const Text('Isi hasil tempa'),
          ),
          lebar: 320,
          skalaFont: 2,
        ),
      );
      await tester.pump();
      expect(find.byType(KyoraSurface), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
