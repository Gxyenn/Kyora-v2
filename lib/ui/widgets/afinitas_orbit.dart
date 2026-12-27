import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../data/extra_models.dart';
import '../theme.dart';
import 'avatar_frame.dart';

/// Warna dan ikon tiap jenis afinitas, dipakai peta orbit dan kartunya.
/// Warna + ikon persis Kotlin AfinitasBanner.kt:68-86: partner pink
/// mawar, friend oranye dua hati, sibling biru kepalan, trusted
/// periwinkle perisai. (Dua hati/kepalan tidak ada di Material; dipakai
/// hati dan sarung tinju terdekat.)
(Color, IconData) gayaAfinitas(AffinityKind kind) => switch (kind.wire) {
  'partner' => (const Color(0xFFFF6B9D), Icons.local_florist_rounded),
  'friend' => (const Color(0xFFFFB347), Icons.favorite_rounded),
  'sibling' => (const Color(0xFF6BA8FF), Icons.sports_mma_rounded),
  _ => (const Color(0xFF9AA6FF), Icons.shield_rounded),
};

/// Ikon kecil satu jenis hubungan (cermin `IkonRelasi` Kotlin).
class IkonRelasiAfinitas extends StatelessWidget {
  const IkonRelasiAfinitas(this.kind, {super.key, this.ukuran = 14});
  final AffinityKind kind;
  final double ukuran;
  @override
  Widget build(BuildContext context) {
    final (warna, ikon) = gayaAfinitas(kind);
    return Icon(ikon, color: warna, size: ukuran);
  }
}

/// Baris chip ikon per jenis + jumlahnya (cermin `BarisChipJenis`
/// Kotlin): hanya jenis yang terisi; kosong = tidak tampil.
class BarisChipJenisAfinitas extends StatelessWidget {
  const BarisChipJenisAfinitas(this.hubungan, {super.key});
  final List<AffinityEntry> hubungan;
  @override
  Widget build(BuildContext context) {
    final perJenis = [
      for (final k in AffinityKind.semua)
        if (hubungan.any((e) => e.kind.wire == k.wire))
          (k, hubungan.where((e) => e.kind.wire == k.wire).length),
    ];
    if (perJenis.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Row(
        children: [
          for (final (kind, jumlah) in perJenis) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
              decoration: BoxDecoration(
                color: gayaAfinitas(kind).$1.withValues(alpha: .16),
                borderRadius: BorderRadius.circular(50),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IkonRelasiAfinitas(kind),
                  const SizedBox(width: 5),
                  Text(
                    '$jumlah',
                    style: TextStyle(
                      color: gayaAfinitas(kind).$1,
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
          ],
        ],
      ),
    );
  }
}

/// Pilihan satu jenis hubungan di dialog minta afinitas (cermin
/// `PilihJenis` Kotlin): ikon berwarna + label + batas slot.
class PilihJenisAfinitas extends StatelessWidget {
  const PilihJenisAfinitas({super.key, required this.kind, this.onTap});
  final AffinityKind kind;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final (warna, ikon) = gayaAfinitas(kind);
    return Material(
      color: warna.withValues(alpha: .16),
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Icon(ikon, color: warna, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      kind.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: K.text,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      'Maksimal ${kind.limit} orang',
                      style: TextStyle(color: K.labelRedup, fontSize: 12.5),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Peta orbit: foto sendiri di tengah, empat simpul jenis, dan slot di
/// lingkar luar. Semua ukuran proporsional terhadap lebar yang tersedia.
class AfinitasOrbit extends StatelessWidget {
  const AfinitasOrbit({
    super.key,
    required this.avatarUrl,
    required this.avatarFrame,
    required this.userId,
    required this.aktif,
    required this.onBuka,
    required this.onTambah,
    this.hanyaTerisi = false,
    this.namaPusat = '',
    this.keterangan,
  });

  final String avatarUrl, avatarFrame, userId;
  final List<AffinityEntry> aktif;
  final ValueChanged<AffinityEntry> onBuka;
  final ValueChanged<AffinityKind> onTambah;

  /// Mode profil (Kotlin `PetaAfinitas`): slot luar hanya sebanyak
  /// anggota tiap jenis (jenis kosong = satu simpul ajakan), bukan
  /// seluruh batas slot. Bawaan false = perilaku layar Afinitas lama.
  final bool hanyaTerisi;
  final String namaPusat;
  final String? keterangan;

  /// Arah tiap jenis (radian): atas, kanan, bawah, kiri.
  static const _arah = [
    (AffinityKind.partner, -math.pi / 2),
    (AffinityKind.trusted, 0.0),
    (AffinityKind.friend, math.pi / 2),
    (AffinityKind.sibling, math.pi),
  ];

  @override
  Widget build(BuildContext context) {
    final peta = Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: AspectRatio(
          aspectRatio: 1,
          child: LayoutBuilder(
            builder: (context, c) {
              final s = c.maxWidth;
              final pusat = Offset(s / 2, s / 2);
              Offset titik(double sudut, double r) =>
                  pusat + Offset(math.cos(sudut), math.sin(sudut)) * (s * r);
              final garis = <(Offset, Offset, Color)>[];
              final anak = <Widget>[];

              Widget di(Offset o, double d, Widget child) => Positioned(
                left: o.dx - d / 2,
                top: o.dy - d / 2,
                width: d,
                height: d,
                child: child,
              );

              for (final (kind, sudut) in _arah) {
                final (warna, ikon) = gayaAfinitas(kind);
                final simpul = titik(sudut, .27);
                final isi = aktif
                    .where((e) => e.kind.wire == kind.wire)
                    .toList();
                final jumlahSlot = hanyaTerisi
                    ? (isi.isEmpty ? 1 : isi.length)
                    : kind.limit;
                for (var i = 0; i < jumlahSlot; i++) {
                  final geser = (i - (jumlahSlot - 1) / 2) * (math.pi / 10);
                  final posisi = titik(sudut + geser, .435);
                  final e = i < isi.length ? isi[i] : null;
                  final d = s * .115;
                  garis.add((simpul, posisi, warna));
                  anak.add(
                    di(
                      posisi,
                      d,
                      Semantics(
                        button: true,
                        label: e?.name ?? 'Tambah ${kind.label}',
                        child: GestureDetector(
                          onTap: () => e == null ? onTambah(kind) : onBuka(e),
                          child: Container(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: K.permukaanKartu,
                              border: Border.all(color: warna, width: 2),
                              boxShadow: [
                                BoxShadow(
                                  color: warna.withValues(alpha: 0.35),
                                  blurRadius: 12,
                                ),
                              ],
                            ),
                            alignment: Alignment.center,
                            child: e == null
                                ? (hanyaTerisi
                                      ? Icon(
                                          Icons.add_rounded,
                                          color: warna.withValues(alpha: .7),
                                          size: d * .45,
                                        )
                                      : null)
                                : FramedAvatar(
                                    url: e.avatarUrl,
                                    size: d * .82,
                                    frameId: e.avatarFrame,
                                    userId: e.userId,
                                  ),
                          ),
                        ),
                      ),
                    ),
                  );
                }
                anak.add(
                  di(
                    simpul,
                    s * .14,
                    DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: K.permukaanTinggi,
                        border: Border.all(
                          color: warna.withValues(alpha: .55),
                          width: 1.6,
                        ),
                      ),
                      child: Icon(ikon, color: warna, size: s * .07),
                    ),
                  ),
                );
              }

              return Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: CustomPaint(painter: _PelukisOrbit(garis)),
                  ),
                  ...anak,
                  di(
                    pusat,
                    s * .27,
                    Center(
                      child: FramedAvatar(
                        url: avatarUrl,
                        size: s * .24,
                        frameId: avatarFrame,
                        userId: userId,
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
    if (namaPusat.isEmpty && keterangan == null) return peta;
    return Column(
      children: [
        peta,
        if (namaPusat.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Text(
              namaPusat,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: K.text,
                fontSize: 15,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        if (keterangan != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 0),
            child: Text(
              keterangan!,
              textAlign: TextAlign.center,
              style: TextStyle(color: K.labelRedup, fontSize: 12.5),
            ),
          ),
      ],
    );
  }
}

class _PelukisOrbit extends CustomPainter {
  const _PelukisOrbit(this.garis);
  final List<(Offset, Offset, Color)> garis;

  @override
  void paint(Canvas canvas, Size size) {
    final pusat = size.center(Offset.zero);
    // Taburan bintang halus di latar orbit (deterministik).
    for (var i = 0; i < 30; i++) {
      final hx = ((i * 2654435761) % 1000) / 1000;
      final hy = ((i * 40503 + 777) % 1000) / 1000;
      canvas.drawCircle(
        Offset(hx * size.width, hy * size.height),
        0.8 + (i % 3) * 0.5,
        Paint()..color = Colors.white.withValues(alpha: 0.14 + (i % 4) * 0.07),
      );
    }
    final cincin = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..color = K.accent.withValues(alpha: .28);
    canvas.drawCircle(pusat, size.width * .27, cincin);
    canvas.drawCircle(pusat, size.width * .345, cincin);
    canvas.drawCircle(pusat, size.width * .435, cincin);
    for (final (a, b, warna) in garis) {
      canvas.drawLine(
        a,
        b,
        Paint()
          ..strokeWidth = 2.4
          ..strokeCap = StrokeCap.round
          ..color = warna.withValues(alpha: .62),
      );
    }
  }

  @override
  bool shouldRepaint(_PelukisOrbit old) => true;
}

/// Kartu ringkasan satu jenis: ikon, nama, dan slot terisi.
class KartuJenisAfinitas extends StatelessWidget {
  const KartuJenisAfinitas({
    super.key,
    required this.kind,
    required this.jumlah,
    this.onTap,
  });

  final AffinityKind kind;
  final int jumlah;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final (warna, ikon) = gayaAfinitas(kind);
    final radius = BorderRadius.circular(28);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: K.permukaanKartu,
        shape: RoundedRectangleBorder(borderRadius: radius),
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: warna.withValues(alpha: .18),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Icon(ikon, color: warna, size: 25),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    kind.label,
                    style: const TextStyle(
                      color: K.text,
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: warna.withValues(alpha: .16),
                    borderRadius: BorderRadius.circular(50),
                  ),
                  child: Text(
                    '$jumlah/${kind.limit}',
                    style: TextStyle(
                      color: warna,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
