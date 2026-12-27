import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../data/extra_models.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import 'avatar_frame.dart';

/// Warna dan ikon tiap jenis afinitas, dipakai peta orbit dan kartunya.
(Color, IconData) gayaAfinitas(AffinityKind kind) => switch (kind.wire) {
  'partner' => (const Color(0xFFF58BD0), Icons.local_florist_rounded),
  'trusted' => (const Color(0xFFF7D978), Icons.handshake_rounded),
  'sibling' => (const Color(0xFF7FD3F5), KyoraIcons.groups),
  // Jenis bawaan mengikuti aksen tema, bukan violet hardcode (§1).
  _ => (K.accent, KyoraIcons.favorite),
};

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
  });

  final String avatarUrl, avatarFrame, userId;
  final List<AffinityEntry> aktif;
  final ValueChanged<AffinityEntry> onBuka;
  final ValueChanged<AffinityKind> onTambah;

  /// Arah tiap jenis (radian): atas, kanan, bawah, kiri.
  static const _arah = [
    (AffinityKind.partner, -math.pi / 2),
    (AffinityKind.trusted, 0.0),
    (AffinityKind.friend, math.pi / 2),
    (AffinityKind.sibling, math.pi),
  ];

  @override
  Widget build(BuildContext context) => Center(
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
              final isi = aktif.where((e) => e.kind.wire == kind.wire).toList();
              for (var i = 0; i < kind.limit; i++) {
                final geser = (i - (kind.limit - 1) / 2) * (math.pi / 10);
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
                            // Tanpa border (§1): slot kosong kaca sedang,
                            // terisi dibedakan avatar di dalamnya.
                            color: e == null
                                ? K.kacaSedang
                                : warna.withValues(alpha: .18),
                          ),
                          alignment: Alignment.center,
                          child: e == null
                              ? Icon(
                                  KyoraIcons.plus,
                                  color: warna,
                                  size: d * .42,
                                )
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
                      color: K.kacaSedang,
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
}

class _PelukisOrbit extends CustomPainter {
  const _PelukisOrbit(this.garis);
  final List<(Offset, Offset, Color)> garis;

  @override
  void paint(Canvas canvas, Size size) {
    final pusat = size.center(Offset.zero);
    final cincin = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = K.hairline;
    canvas.drawCircle(pusat, size.width * .27, cincin);
    canvas.drawCircle(pusat, size.width * .345, cincin);
    for (final (a, b, warna) in garis) {
      canvas.drawLine(
        a,
        b,
        Paint()
          ..strokeWidth = 2
          ..color = warna.withValues(alpha: .5),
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
    final radius = BorderRadius.circular(18);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: K.kacaTipis,
        shape: RoundedRectangleBorder(borderRadius: radius),
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: warna.withValues(alpha: .16),
                  ),
                  child: Icon(ikon, color: warna, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    kind.label,
                    style: const TextStyle(
                      color: K.text,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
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
