import 'package:flutter/material.dart';

import '../../data/extra_models.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import 'podium_papan.dart';

/// Etalase halaman Premium: kartu paket terpilih, diskon yang sedang berlaku,
/// pilihan durasi, dan bilah bayar. Semua angka berasal dari paket server,
/// dan pewarnaannya otomatis mengikuti gaya warna di Pengaturan (`K.accent` / `K.action`).

String _rp(int nilai) => 'Rp${formatRupiah(nilai)}';

/// Warna aksen terang yang tetap tajam di atas permukaan gelap.
Color _aksenTerang() => Color.lerp(K.accent, Colors.white, .16)!;

/// Warna teks di atas tombol/pil berwarna aksen pekat.
Color _teksDiAtas(Color latar) =>
    latar.computeLuminance() > .56 ? const Color(0xFF14161C) : Colors.white;

/// Gradien hero kartu paket terpilih mengikuti tema aktif dengan kontras terjaga.
LinearGradient _gradienHero() {
  final atas = Color.alphaBlend(
    K.action.withValues(alpha: .88),
    K.glowTop,
  );
  final tengah = Color.alphaBlend(
    K.accent.withValues(alpha: .72),
    K.action,
  );
  final bawah = Color.alphaBlend(
    Colors.black.withValues(alpha: .16),
    Color.lerp(K.action, K.accent, .45)!,
  );
  return LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [atas, tengah, bawah],
    stops: const [0.0, 0.55, 1.0],
  );
}

/// Paket pembanding hemat: paket 30 hari, bila tidak ada yang terpendek.
PremiumPackage? paketPembanding(List<PremiumPackage> paket) {
  final sah = paket.where((p) => p.durationDays > 0 && p.price > 0).toList()
    ..sort((a, b) => a.durationDays.compareTo(b.durationDays));
  return sah.where((p) => p.durationDays == 30).firstOrNull ?? sah.firstOrNull;
}

/// Persen hemat per hari dibanding [dasar]; 0 bila tidak lebih murah.
int persenHemat(PremiumPackage p, PremiumPackage? dasar) {
  if (dasar == null || p.durationDays <= dasar.durationDays) return 0;
  final rasio =
      (p.price / p.durationDays) / (dasar.price / dasar.durationDays);
  return rasio >= 1 ? 0 : ((1 - rasio) * 100).round();
}

class KartuPaketDipilih extends StatelessWidget {
  const KartuPaketDipilih({super.key, required this.paket});
  final PremiumPackage paket;

  @override
  Widget build(BuildContext context) {
    final aksen = K.accent;
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: _gradienHero(),
        border: Border.all(color: Colors.white.withValues(alpha: .18)),
        boxShadow: [
          BoxShadow(
            color: K.action.withValues(alpha: .24),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(26),
        child: CustomPaint(
          painter: _KilauKartuPremium(aksen),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const _Pil(
                            'PAKET DIPILIH',
                            warna: Color(0x38000000),
                            garis: Color(0x2EFFFFFF),
                          ),
                          const SizedBox(height: 12),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              paket.name,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 30,
                                fontWeight: FontWeight.w900,
                                letterSpacing: -.4,
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Aktif ${paket.durationDays} hari, naik level 3× lebih cepat',
                            style: const TextStyle(
                              color: Color(0xEBFFFFFF),
                              fontSize: 12.5,
                              height: 1.38,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    const SizedBox(
                      width: 92,
                      height: 96,
                      child: CustomPaint(painter: _TiketPremium()),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    const _Pil('3× XP'),
                    const _Pil('Centang biru'),
                    const _Pil('Foto GIF'),
                    if (paket.bonusKyrstal > 0)
                      _Pil('+${formatRupiah(paket.bonusKyrstal)} Kyrstal'),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _KilauKartuPremium extends CustomPainter {
  const _KilauKartuPremium(this.aksen);
  final Color aksen;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final pendar = Rect.fromCircle(
      center: Offset(w * .85, h * .18),
      radius: w * .52,
    );
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.white.withValues(alpha: .16),
            aksen.withValues(alpha: .06),
            Colors.transparent,
          ],
        ).createShader(pendar),
    );
  }

  @override
  bool shouldRepaint(_KilauKartuPremium old) => old.aksen != aksen;
}

class _Pil extends StatelessWidget {
  const _Pil(
    this.teks, {
    this.warna = const Color(0x28FFFFFF),
    this.garis = const Color(0x30FFFFFF),
  });
  final String teks;
  final Color warna;
  final Color garis;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
    decoration: BoxDecoration(
      color: warna,
      borderRadius: BorderRadius.circular(50),
      border: Border.all(color: garis),
    ),
    child: Text(
      teks,
      style: const TextStyle(
        color: Colors.white,
        fontSize: 11,
        fontWeight: FontWeight.w800,
        letterSpacing: .2,
      ),
    ),
  );
}

/// Tiket miring bermahkota.
class _TiketPremium extends CustomPainter {
  const _TiketPremium();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    canvas.save();
    canvas.translate(w / 2, h * .6);
    canvas.rotate(-.26);
    final kotak = Rect.fromCenter(
      center: Offset.zero,
      width: w * .90,
      height: h * .50,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        kotak.shift(const Offset(-5, 6)),
        const Radius.circular(13),
      ),
      Paint()..color = const Color(0x45FFFFFF),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(kotak, const Radius.circular(13)),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFEF08A), Color(0xFFF59E0B)],
        ).createShader(kotak),
    );
    final garis = Paint()
      ..color = const Color(0xA6FFFFFF)
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 3; i++) {
      final y = -h * .1 + i * h * .1;
      canvas.drawLine(
        Offset(-w * .28, y),
        Offset(w * (.26 - i * .1), y),
        garis,
      );
    }
    canvas.restore();
    canvas.save();
    canvas.translate(w * .34, h * .06);
    canvas.rotate(-.16);
    const MahkotaJuara().paint(canvas, Size(w * .46, h * .26));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_TiketPremium old) => false;
}

/// Hanya tampil bila server memang memberi diskon. Hitung mundur muncul bila
/// diskonnya punya batas waktu.
class KartuDiskonPremium extends StatelessWidget {
  const KartuDiskonPremium({
    super.key,
    required this.paket,
    required this.kini,
    required this.terpilih,
    required this.onPilih,
  });

  /// Paket berdiskon saja.
  final List<PremiumPackage> paket;
  final int kini;
  final String? terpilih;
  final ValueChanged<String> onPilih;

  @override
  Widget build(BuildContext context) {
    final aksen = _aksenTerang();
    final urut = [...paket]
      ..sort((a, b) => b.discountPercent.compareTo(a.discountPercent));
    final batas = [
      for (final p in paket)
        if (p.discountUntil > kini) p.discountUntil,
    ]..sort();
    final sisa = batas.isEmpty ? 0 : (batas.first - kini) ~/ 1000;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: K.accent.withValues(alpha: .36)),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.alphaBlend(K.action.withValues(alpha: .22), K.sheetSurface),
            Color.alphaBlend(K.gold.withValues(alpha: .10), K.sheetSurface),
          ],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 8,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(KyoraIcons.speed, color: K.gold, size: 20),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      sisa > 0 ? 'FLASH SALE' : 'DISKON',
                      style: const TextStyle(
                        color: K.text,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w900,
                        letterSpacing: .4,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2.5,
                    ),
                    decoration: BoxDecoration(
                      color: K.gold,
                      borderRadius: BorderRadius.circular(50),
                    ),
                    child: Text(
                      '-${urut.first.discountPercent}%',
                      style: const TextStyle(
                        color: Color(0xFF14161C),
                        fontSize: 11,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ],
              ),
              if (sisa > 0) _HitungMundur(sisa),
            ],
          ),
          const SizedBox(height: 12),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [
                for (final p in urut.take(3))
                  Expanded(
                    child: Material(
                      color: p.id == terpilih
                          ? K.action.withValues(alpha: .26)
                          : const Color(0x0FFFFFFF),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: BorderSide(
                          color: p.id == terpilih
                              ? aksen.withValues(alpha: .65)
                              : const Color(0x18FFFFFF),
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => onPilih(p.id),
                        child: Padding(
                          padding: const EdgeInsets.all(9),
                          child: Column(
                            spacing: 2,
                            children: [
                              _Kecil(p.name, aksen, 12, tebal: true),
                              _Kecil(
                                _rp(p.normalPrice),
                                K.muted,
                                10.5,
                                coret: true,
                              ),
                              _Kecil(_rp(p.price), K.text, 14, tebal: true),
                              _Kecil(
                                'Hemat ${p.discountPercent}%',
                                K.gold,
                                10,
                                tebal: true,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Kecil extends StatelessWidget {
  const _Kecil(
    this.teks,
    this.warna,
    this.ukuran, {
    this.tebal = false,
    this.coret = false,
  });
  final String teks;
  final Color warna;
  final double ukuran;
  final bool tebal, coret;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Text(
      teks,
      maxLines: 1,
      style: TextStyle(
        color: warna,
        fontSize: ukuran,
        fontWeight: tebal ? FontWeight.w800 : FontWeight.w500,
        decoration: coret ? TextDecoration.lineThrough : null,
      ),
    ),
  );
}

class _HitungMundur extends StatelessWidget {
  const _HitungMundur(this.detik);
  final int detik;

  @override
  Widget build(BuildContext context) {
    if (detik >= 48 * 3600) {
      return Text(
        'Berakhir ${detik ~/ 86400} hari lagi',
        style: const TextStyle(color: K.muted, fontSize: 11),
      );
    }
    String dua(int v) => v.toString().padLeft(2, '0');
    return Text(
      'Berakhir ${dua(detik ~/ 3600)}:${dua(detik % 3600 ~/ 60)}:'
      '${dua(detik % 60)}',
      style: const TextStyle(
        color: K.text,
        fontSize: 12,
        fontWeight: FontWeight.w800,
        fontFeatures: [FontFeature.tabularFigures()],
      ),
    );
  }
}

/// Pilihan durasi dua kolom.
class GridDurasiPremium extends StatelessWidget {
  const GridDurasiPremium({
    super.key,
    required this.paket,
    required this.terpilih,
    required this.onPilih,
  });

  final List<PremiumPackage> paket;
  final String? terpilih;
  final ValueChanged<String> onPilih;

  @override
  Widget build(BuildContext context) {
    final dasar = paketPembanding(paket);
    final terhemat = paket.fold<int>(0, (m, p) {
      final h = persenHemat(p, dasar);
      return h > m ? h : m;
    });
    Widget kartu(PremiumPackage p) {
      final hemat = persenHemat(p, dasar);
      return _KartuDurasi(
        paket: p,
        hemat: hemat,
        emas: hemat > 0 && hemat == terhemat,
        aktif: p.id == terpilih,
        onTap: () => onPilih(p.id),
      );
    }

    return Column(
      spacing: 10,
      children: [
        for (var i = 0; i < paket.length; i += 2)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 10,
              children: [
                Expanded(child: kartu(paket[i])),
                Expanded(
                  child: i + 1 < paket.length
                      ? kartu(paket[i + 1])
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _KartuDurasi extends StatelessWidget {
  const _KartuDurasi({
    required this.paket,
    required this.hemat,
    required this.emas,
    required this.aktif,
    required this.onTap,
  });

  final PremiumPackage paket;
  final int hemat;
  final bool emas, aktif;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = paket;
    final aksen = _aksenTerang();
    final lencana = emas ? K.gold : aksen;
    return Semantics(
      button: true,
      selected: aktif,
      child: Material(
        color: aktif
            ? Color.alphaBlend(K.action.withValues(alpha: .22), K.sheetSurface)
            : K.kartuTipis,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
            color: aktif ? aksen.withValues(alpha: .85) : K.hairline,
            width: aktif ? 1.8 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 4,
              children: [
                SizedBox(
                  height: 22,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      if (aktif)
                        Icon(KyoraIcons.checkCircle, color: aksen, size: 19)
                      else
                        Container(
                          width: 17,
                          height: 17,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: Colors.white.withValues(alpha: .24),
                              width: 1.4,
                            ),
                          ),
                        ),
                      if (hemat > 0)
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2.5,
                              ),
                              decoration: BoxDecoration(
                                color: lencana,
                                borderRadius: BorderRadius.circular(50),
                              ),
                              child: Text(
                                'HEMAT $hemat%',
                                textScaler: TextScaler.noScaling,
                                style: TextStyle(
                                  color: _teksDiAtas(lencana),
                                  fontSize: 10,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 2),
                _Kecil(p.name, K.text, 14.5, tebal: true),
                _Kecil(
                  _rp(p.price),
                  aktif ? aksen : K.text,
                  18.5,
                  tebal: true,
                ),
                if (p.discountPercent > 0 && p.normalPrice > p.price)
                  _Kecil(_rp(p.normalPrice), K.muted, 11, coret: true),
                if (p.durationDays >= 60)
                  _Kecil(
                    '${_rp((p.price * 30 / p.durationDays).round())}/bln',
                    K.muted,
                    11,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Ringkasan pilihan + tombol bayar yang menempel di bawah layar.
class BilahBayarPremium extends StatelessWidget {
  const BilahBayarPremium({
    super.key,
    required this.paket,
    required this.onBayar,
    this.loading = false,
    this.galat,
  });

  final PremiumPackage paket;
  final VoidCallback onBayar;
  final bool loading;
  final String? galat;

  @override
  Widget build(BuildContext context) {
    final warnaTombol = K.action;
    final warnaTeks = _teksDiAtas(warnaTombol);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: K.sheetSurface,
        border: Border(
          top: BorderSide(color: K.accent.withValues(alpha: .20)),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (galat != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    galat!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Color(0xFFF87171),
                      fontSize: 12,
                    ),
                  ),
                ),
              Row(
                spacing: 12,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _Kecil('Premium · ${paket.name}', K.muted, 11.5),
                        _Kecil(_rp(paket.price), K.text, 20, tebal: true),
                      ],
                    ),
                  ),
                  Flexible(
                    child: Material(
                      color: Colors.transparent,
                      borderRadius: BorderRadius.circular(50),
                      clipBehavior: Clip.antiAlias,
                      child: Ink(
                        decoration: BoxDecoration(
                          gradient: K.primaryBrush,
                          borderRadius: BorderRadius.circular(50),
                          boxShadow: [
                            BoxShadow(
                              color: warnaTombol.withValues(alpha: .28),
                              blurRadius: 14,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: InkWell(
                          onTap: loading ? null : onBayar,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 22,
                              vertical: 14,
                            ),
                            child: loading
                                ? SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      color: warnaTeks,
                                      strokeWidth: 2,
                                    ),
                                  )
                                : _Kecil(
                                    'Lanjut Bayar →',
                                    warnaTeks,
                                    14,
                                    tebal: true,
                                  ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
