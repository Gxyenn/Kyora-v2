import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kyora/data/clan.dart';
import 'package:kyora/ui/widgets/gacha_ui.dart';

void main() {
  group('raritas personal', () {
    test('hex persis Kotlin', () {
      expect(warnaRaritasKode('basic'), const Color(0xFF9CA3C7));
      expect(warnaRaritasKode('langka'), const Color(0xFF4ADE80));
      expect(warnaRaritasKode('super'), const Color(0xFF5EA8FF));
      expect(warnaRaritasKode('epik'), const Color(0xFFB06BFF));
      expect(warnaRaritasKode('legendaris'), const Color(0xFFFFC53D));
      expect(warnaRaritasKode('mythic'), const Color(0xFFFF4D6D));
      expect(warnaRaritasKode('imortal'), const Color(0xFF7DF9FF));
      expect(warnaRaritasKode('aneh'), const Color(0xFF9CA3C7));
    });

    test('label + urutan + awalan katalog', () {
      expect(labelRaritasKode('super'), 'Super Langka');
      expect(urutanRaritasKode('imortal'), 6);
      expect(urutanRaritasKode('basic'), 0);
      expect(raritasWarnaNama('vb001'), 'basic');
      expect(raritasWarnaNama('ve001'), 'epik');
      expect(raritasWarnaNama('vl001'), 'legendaris');
      expect(raritasBorderGacha('kb001'), 'basic');
      expect(raritasBorderGacha('ke001'), 'epik');
      expect(raritasBorderGacha('kl001'), 'legendaris');
      expect(raritasBorderGacha('mh011'), 'mythic');
      expect(raritasBorderGacha('gm001'), 'mythic');
      expect(raritasBorderGacha('gi001'), 'imortal');
    });

    test('jeda reveal per raritas', () {
      expect(jedaRevealPersonal('imortal').inMilliseconds, 2200);
      expect(jedaRevealPersonal('mythic').inMilliseconds, 1500);
      expect(jedaRevealPersonal('legendaris').inMilliseconds, 1100);
      expect(jedaRevealPersonal('epik').inMilliseconds, 700);
      expect(jedaRevealPersonal('basic').inMilliseconds, 260);
    });
  });

  group('raritas clan', () {
    test('hex + label + urutan C/R/E/L/M/I', () {
      expect(warnaRarityClan('C'), const Color(0xFF9CA3C7));
      expect(warnaRarityClan('R'), const Color(0xFF4ADE80));
      expect(warnaRarityClan('E'), const Color(0xFFB06BFF));
      expect(warnaRarityClan('L'), const Color(0xFFFFC53D));
      expect(warnaRarityClan('M'), const Color(0xFFFF4D6D));
      expect(warnaRarityClan('I'), const Color(0xFF7DF9FF));
      expect(labelRarityClan('R'), 'Langka');
      expect(labelRarityClan('X'), 'X');
      expect(urutanRarityClan('I'), 6);
      expect(urutanRarityClan('C'), 1);
    });

    test('jeda reveal clan', () {
      expect(jedaRevealClan('I').inMilliseconds, 2000);
      expect(jedaRevealClan('M').inMilliseconds, 1600);
      expect(jedaRevealClan('L').inMilliseconds, 1100);
      expect(jedaRevealClan('E').inMilliseconds, 680);
      expect(jedaRevealClan('C').inMilliseconds, 260);
    });
  });

  group('harga, saldo, pity', () {
    test('format angka Indonesia', () {
      expect(formatAngkaGacha(2700), '2.700');
      expect(formatAngkaGacha(1000000), '1.000.000');
      expect(formatAngkaGacha(500), '500');
      expect(formatAngkaGacha(-1500), '-1.500');
    });

    test('label harga summon', () {
      expect(labelHargaSummon(500), '500');
      expect(labelHargaSummon(2000), '2K');
      expect(labelHargaSummon(2500), '2.500');
      expect(labelHargaSummon(2000, bebas: true), 'Gratis');
    });

    test('bisa summon hanya bila cukup & tak sibuk', () {
      expect(bisaSummon(saldo: 500, harga: 500), isTrue);
      expect(bisaSummon(saldo: 499, harga: 500), isFalse);
      expect(bisaSummon(saldo: 0, harga: 500, takTerbatas: true), isTrue);
      expect(bisaSummon(saldo: 9999, harga: 500, sibuk: true), isFalse);
    });

    test('progres pity terclamp + persen', () {
      expect(progresPity(25, 50), .5);
      expect(progresPity(80, 50), 1);
      expect(progresPity(5, 0), 0);
      expect(persenGacha(1.5), '1,5');
      expect(persenGacha(90), '90');
      expect(persenGacha(.25), '0,25');
    });
  });

  group('model gacha clan', () {
    test('riwayat membaca icon emblem', () {
      final h = ClanGachaHistory.fromJson({
        'id': '1',
        'item_id': 'e1',
        'item_name': 'Mata',
        'kind': 'emblem',
        'rarity': 'E',
        'color_hex': '#A66BFF',
        'icon': 'e_101',
        'is_duplicate': true,
        'refund_kyrstal': 250,
      });
      expect(h.icon, 'e_101');
      expect(h.isDuplicate, isTrue);
      expect(h.refundKyrstal, 250);
    });
  });
}
