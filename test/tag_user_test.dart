import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kyora/ui/widgets/tag_user.dart';
import 'package:kyora/ui/widgets/verified_badge.dart';
import 'package:kyora/ui/widgets/warna_nama.dart';

void main() {
  group('katalog tag', () {
    test('jumlah persis Kotlin: 14 warna, 12 bentuk, 15 ikon, 13+4 tema, '
        '8 bingkai, 6 warna centang', () {
      expect(warnaTagUser.length, 14);
      expect(BentukTagUser.values.length, 12);
      expect(ikonTagUser.length, 15);
      expect(temaTagUser.length, 13);
      expect(temaTagUserUtama.length, 4);
      expect(BingkaiTagUser.values.length, 8);
      expect(warnaCentangTagUser.length, 6);
    });

    test('hex kunci', () {
      expect(warnaTagUser.first.warna, const Color(0xFF8B5CF6));
      expect(warnaTagUser.last.id, 'slate');
      expect(
        temaTagUser.firstWhere((e) => e.id == 'aurora').warnaKedua,
        const Color(0xFF22D3EE),
      );
      expect(temaTagUserUtama.first.warnaKedua, const Color(0xFFFFD54A));
      expect(warnaCentangBiru, const Color(0xFF1D9BF0));
    });
  });

  group('parser gayaTagUser', () {
    test('kode lengkap warna.bentuk.ikon.tema.bingkai.c-centang', () {
      final g = gayaTagUser('violet.pita.star.aurora.glow.c-emas');
      expect(g.warna.id, 'violet');
      expect(g.bentuk, BentukTagUser.pita);
      expect(g.ikon.id, 'star');
      expect(g.tema?.id, 'aurora');
      expect(g.bingkai, BingkaiTagUser.glow);
      expect(g.centang, 'emas');
      expect(g.kode, 'violet.pita.star.aurora.glow.c-emas');
    });

    test('kombinasi bebas: semua warna x bentuk x tema round-trip', () {
      for (final w in warnaTagUser) {
        for (final b in BentukTagUser.values) {
          for (final t in [...temaTagUser, ...temaTagUserUtama]) {
            final g = GayaTagUser(
              warna: w,
              bentuk: b,
              ikon: ikonTagUser[3],
              tema: t.id == 'klasik' ? null : t,
              bingkai: BingkaiTagUser.orbit,
              centang: 'ungu',
            );
            expect(gayaTagUser(g.kode), g, reason: g.kode);
          }
        }
      }
    });

    test('preset lama 8 gaya tetap terbaca', () {
      const preset = [
        'violet.pita.star.klasik.bawaan',
        'azure.kapsul.verified.klasik.bawaan',
        'emerald.lancip.verified.klasik.bawaan',
        'amber.pita.mahkota.emas.bawaan',
        'crimson.pita.api.lava.bawaan',
        'cyan.kapsul.petir.aurora.bawaan',
        'pink.kapsul.hati.sakura.bawaan',
        'slate.lurus.kode.klasik.bawaan',
      ];
      for (final kode in preset) {
        final g = gayaTagUser(kode);
        expect(g.warna.id, kode.split('.').first, reason: kode);
        expect(g.ikon.id, kode.split('.')[2], reason: kode);
      }
      expect(gayaTagUser(preset[3]).tema?.id, 'emas');
      expect(gayaTagUser(preset[0]).tema, isNull);
      expect(gayaTagUser(preset[0]).bingkai, isNull);
    });

    test('payload lama: satu kata, alias, kosong, asing', () {
      expect(gayaTagUser('azure').warna.id, 'azure');
      expect(gayaTagUser('azure').bentuk, BentukTagUser.pita);
      expect(gayaTagUser('sunset').warna.id, 'orange');
      expect(gayaTagUser('royal').warna.id, 'indigo');
      expect(gayaTagUser('mint').warna.id, 'teal');
      expect(gayaTagUser('obsidian').warna.id, 'slate');
      expect(gayaTagUser('').kode, 'violet.pita.none');
      expect(gayaTagUser(null).kode, 'violet.pita.none');
      expect(gayaTagUser('neon').warna.id, 'violet'); // asing -> bawaan
      expect(gayaTagUser('gold').warna.id, 'violet');
      expect(gayaTagUser('  ROSE.LANCIP.API  ').warna.id, 'rose');
    });

    test('c-centang di posisi mana pun; off menyembunyikan', () {
      expect(gayaTagUser('rose.kapsul.none.c-pink').centang, 'pink');
      expect(gayaTagUser('rose.kapsul.none.klasik.c-off').centang, 'off');
      expect(warnaCentangDariGaya('rose.kapsul.none.c-off'), isNull);
      expect(
        warnaCentangDariGaya('rose.kapsul.none.c-hijau'),
        const Color(0xFF22C55E),
      );
      expect(
        warnaCentangDariGaya('rose.kapsul.none.c-asing'),
        warnaCentangBiru,
      );
      expect(
        gayaTagUser('rose.kapsul.none.c-pink').kode,
        'rose.kapsul.none.klasik.bawaan.c-pink',
      );
    });

    test('tema utama & bingkai kaisar terbaca di semua perangkat', () {
      final g = gayaTagUser('amber.pita.mahkota.utama.kaisar');
      expect(g.tema?.id, 'utama');
      expect(g.bingkai, BingkaiTagUser.kaisar);
    });

    test('warnaPasangan: tema menang; tanpa tema indeks+2 tanpa slate', () {
      expect(
        warnaPasanganTag(const Color(0xFF8B5CF6)),
        const Color(0xFF3B82F6), // violet -> azure
      );
      expect(
        warnaPasanganTag(
          const Color(0xFF8B5CF6),
          temaTagUser.firstWhere((e) => e.id == 'lava'),
        ),
        const Color(0xFFDC2626),
      );
      // magenta (indeks 12) -> (12+2) % 13 = 1 indigo, slate dilewati.
      expect(
        warnaPasanganTag(const Color(0xFFD946EF)),
        const Color(0xFF6366F1),
      );
    });
  });

  group('izin editor', () {
    test('hanya Developer/Admin boleh atur; Premium tidak', () {
      expect(izinTagUser(developer: true).bolehAtur, isTrue);
      expect(izinTagUser(admin: true).bolehAtur, isTrue);
      expect(izinTagUser(tag: 'Developer').bolehAtur, isTrue);
      expect(izinTagUser(tag: 'PREMIUM').bolehAtur, isFalse);
      expect(izinTagUser().bolehAtur, isFalse);
    });

    test('tema utama & bingkai aurora/kaisar khusus pemilik', () {
      final admin = izinTagUser(admin: true);
      expect(admin.temaBolehDipilih.length, 13);
      expect(admin.bingkaiBolehDipilih.length, 6);
      expect(admin.temaDiizinkan(temaTagUserUtama.first), isFalse);
      expect(admin.bingkaiDiizinkan(BingkaiTagUser.kaisar), isFalse);
      final pemilik = izinTagUser(developer: true, pemilik: true);
      expect(pemilik.temaBolehDipilih.length, 17);
      expect(pemilik.bingkaiBolehDipilih.length, 8);
      expect(pemilik.bingkaiDiizinkan(BingkaiTagUser.aurora), isTrue);
    });
  });

  group('keputusan lencana & centang', () {
    test('developer selalu; admin/tag hanya tampilkanSemua; premium tidak', () {
      expect(lencanaPeranUntuk(developer: true)?.teks, 'DEVELOPER');
      expect(lencanaPeranUntuk(developer: true)?.kode, 'amber.kapsul.none');
      expect(lencanaPeranUntuk(admin: true, tag: 'Moderator'), isNull);
      expect(
        lencanaPeranUntuk(
          admin: true,
          tag: 'Moderator',
          tampilkanSemua: true,
        )?.teks,
        'MODERATOR',
      );
      expect(lencanaPeranUntuk(tag: 'PREMIUM', tampilkanSemua: true), isNull);
      expect(
        lencanaPeranUntuk(tag: 'VIP', tampilkanSemua: true)?.kode,
        'slate.kapsul.none',
      );
      expect(lencanaPeranUntuk(), isNull);
    });

    test(
      'warnaCentang: premium biru, custom hanya dev/admin, off sembunyi',
      () {
        expect(warnaCentang(premium: true), warnaCentangBiru);
        expect(warnaCentang(tag: 'PREMIUM'), warnaCentangBiru);
        expect(warnaCentang(), isNull);
        expect(
          warnaCentang(
            developer: true,
            devTagStyle: 'rose.kapsul.none.klasik.bawaan.c-emas',
          ),
          const Color(0xFFF5B301),
        );
        expect(
          warnaCentang(admin: true, adminTagStyle: 'rose.kapsul.none.c-off'),
          isNull,
        );
        expect(warnaCentang(admin: true), warnaCentangBiru);
      },
    );

    test('bingkaiCentangUntuk mengikuti gaya peran', () {
      expect(
        bingkaiCentangUntuk(
          developer: true,
          devTagStyle: 'amber.pita.none.aurora.orbit',
        ),
        BingkaiTagUser.orbit,
      );
      expect(bingkaiCentangUntuk(tag: 'PREMIUM'), isNull);
    });
  });

  group('warna nama', () {
    test('idWarnaNama dari kode bingkai, asing ditolak', () {
      expect(idWarnaNama('kb001,nc=vb001'), 'vb001');
      expect(idWarnaNama('nc=vl010'), 'vl010');
      expect(idWarnaNama('kb001'), isNull);
      expect(idWarnaNama('nc=xx999'), isNull);
      expect(katalogWarnaNama.length, 50);
    });

    test('timing per raritas', () {
      expect(timingWarnaNama('vb001').kilapMs, 3400);
      expect(timingWarnaNama('ve001').alirMs, 4000);
      expect(timingWarnaNama('vl001').alirMs, 3200);
      expect(timingWarnaNama('vl001').kilapAlpha, .80);
    });
  });

  group('render', () {
    testWidgets('pita semua bentuk tampil dengan teks & ikon', (tester) async {
      for (final bentuk in BentukTagUser.values) {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: TagUserBanner(
                gaya: GayaTagUser(
                  bentuk: bentuk,
                  ikon: ikonTagUser[1],
                  tema: temaTagUser[1],
                ),
                teks: 'DEVELOPER',
                animasi: false,
              ),
            ),
          ),
        );
        expect(find.text('DEVELOPER'), findsOneWidget, reason: bentuk.id);
        expect(find.byIcon(Icons.workspace_premium_rounded), findsOneWidget);
      }
    });

    testWidgets('nama bercentang + bingkai + warna nama', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: NamaBercentangUser(
              nama: 'Nakama',
              centang: warnaCentangBiru,
              bingkai: BingkaiTagUser.kaisar,
              avatarFrame: 'nc=vl001',
            ),
          ),
        ),
      );
      // Nama berwarna dirender sebagai RichText per segmen huruf/emote.
      expect(find.text('Nakama', findRichText: true), findsWidgets);
    });

    testWidgets('lencana peran kosong untuk member/premium', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: LencanaPeranUser(tag: 'PREMIUM')),
        ),
      );
      expect(find.byType(TagUserBanner), findsNothing);
    });
  });
}
