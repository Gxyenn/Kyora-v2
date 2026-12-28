import 'package:flutter/material.dart';

import '../theme.dart';
import 'podium_papan.dart';

/// Tinggi isi pratinjau banner Explore.
const double tinggiPratinjauPapan = 178;

/// Pratinjau ringkas papan peringkat: juara 1 besar di kiri, peringkat 2
/// dan 3 sebagai kartu kaca, peringkat 4 dan 5 sebagai baris rapi.
class PratinjauPapan extends StatelessWidget {
  const PratinjauPapan({super.key, required this.baris, this.aksen});
  final List<BarisPapan> baris;
  final Color? aksen;

  BarisPapan? _peringkat(int rank) =>
      baris.where((b) => b.rank == rank).firstOrNull;

  @override
  Widget build(BuildContext context) {
    final warna = aksen ?? K.accent;
    return SizedBox(
      height: tinggiPratinjauPapan,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Expanded(flex: 11, child: _Juara(_peringkat(1), aksen: warna)),
          Expanded(
            flex: 16,
            child: Column(
              children: [
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 8,
                    children: [
                      Expanded(child: _Runner(_peringkat(2), 2)),
                      Expanded(child: _Runner(_peringkat(3), 3)),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0x0FFFFFFF),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0x18FFFFFF)),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _Baris(_peringkat(4), 4),
                      const Divider(height: 1, color: Color(0x14FFFFFF)),
                      _Baris(_peringkat(5), 5),
                    ],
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

/// Kotak kaca bernuansa medali; isinya mengecil bila font sistem besar.
class _Kotak extends StatelessWidget {
  const _Kotak({required this.posisi, required this.child, this.aksen});
  final int posisi;
  final Widget child;
  final Color? aksen;

  @override
  Widget build(BuildContext context) {
    final medali = warnaMedali(posisi);
    final juara = posisi == 1;
    final dasar = Color.alphaBlend(
      (aksen ?? medali).withValues(alpha: juara ? .10 : .05),
      K.sheetSurface,
    );
    return Container(
      padding: EdgeInsets.all(juara ? 10 : 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: medali.withValues(alpha: juara ? .48 : .30),
        ),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.alphaBlend(
              medali.withValues(alpha: juara ? .18 : .12),
              dasar,
            ),
            Color.alphaBlend(
              medali.withValues(alpha: .03),
              K.latarBawah.withValues(alpha: .88),
            ),
          ],
        ),
      ),
      child: LayoutBuilder(
        builder: (context, c) => Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: SizedBox(width: c.maxWidth, child: child),
          ),
        ),
      ),
    );
  }
}

class _Juara extends StatelessWidget {
  const _Juara(this.b, {required this.aksen});
  final BarisPapan? b;
  final Color aksen;

  @override
  Widget build(BuildContext context) {
    final data = b;
    return _Kotak(
      posisi: 1,
      aksen: aksen,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
            decoration: BoxDecoration(
              color: K.gold.withValues(alpha: .16),
              borderRadius: BorderRadius.circular(50),
              border: Border.all(color: K.gold.withValues(alpha: .40)),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                CustomPaint(size: Size(11, 8), painter: MahkotaJuara()),
                SizedBox(width: 4),
                Text(
                  '#1',
                  textScaler: TextScaler.noScaling,
                  style: TextStyle(
                    color: Color(0xFFFDE68A),
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: 54,
            width: double.infinity,
            child: Center(
              child: data == null
                  ? null
                  : data.lencanaClan != null && data.avatar.isEmpty
                  ? FittedBox(fit: BoxFit.scaleDown, child: data.lencanaClan)
                  : Container(
                      padding: const EdgeInsets.all(2),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Color(0xFFFEF08A), Color(0xFFF59E0B)],
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: K.gold.withValues(alpha: .28),
                            blurRadius: 10,
                          ),
                        ],
                      ),
                      child: AvatarPapan(
                        url: data.avatar,
                        nama: data.nama,
                        size: 46,
                        bingkai: data.bingkai,
                        userId: data.userId,
                      ),
                    ),
            ),
          ),
          const SizedBox(height: 6),
          NamaBercentangPapan(
            nama: data?.nama ?? '—',
            centang: data?.centang,
            bingkaiCentang: data?.bingkaiCentang,
            frameId: data?.bingkai ?? '',
            fontSize: 12.5,
            tengah: true,
          ),
          const SizedBox(height: 2),
          Text(
            data?.nilai ?? '',
            maxLines: 1,
            style: const TextStyle(
              color: Color(0xFFFDE68A),
              fontSize: 15,
              fontWeight: FontWeight.w900,
            ),
          ),
          if (data != null && data.keterangan.isNotEmpty)
            Text(
              data.keterangan,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: K.muted, fontSize: 10),
            ),
        ],
      ),
    );
  }
}

class _Runner extends StatelessWidget {
  const _Runner(this.b, this.posisi);
  final BarisPapan? b;
  final int posisi;

  @override
  Widget build(BuildContext context) {
    final data = b;
    final medali = warnaMedali(posisi);
    return _Kotak(
      posisi: posisi,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SizedBox(
                width: 38,
                height: 38,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    if (data != null)
                      Container(
                        padding: const EdgeInsets.all(1.5),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: medali.withValues(alpha: .55),
                            width: 1.5,
                          ),
                        ),
                        child: AvatarPapan(
                          url: data.avatar,
                          nama: data.nama,
                          size: 32,
                          bingkai: data.bingkai,
                          userId: data.userId,
                        ),
                      ),
                    Positioned(
                      right: -1,
                      bottom: -1,
                      child: Container(
                        width: 17,
                        height: 17,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: medali,
                          border: Border.all(
                            color: K.sheetSurface,
                            width: 1.5,
                          ),
                        ),
                        child: Text(
                          '$posisi',
                          textScaler: TextScaler.noScaling,
                          style: const TextStyle(
                            color: Color(0xFF14161C),
                            fontSize: 9.5,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    data?.nilai ?? '',
                    maxLines: 1,
                    style: const TextStyle(
                      color: K.text,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          NamaBercentangPapan(
            nama: data?.nama ?? '—',
            centang: data?.centang,
            bingkaiCentang: data?.bingkaiCentang,
            frameId: data?.bingkai ?? '',
            fontSize: 12,
          ),
        ],
      ),
    );
  }
}

class _Baris extends StatelessWidget {
  const _Baris(this.b, this.rank);
  final BarisPapan? b;
  final int rank;

  @override
  Widget build(BuildContext context) {
    final data = b;
    return SizedBox(
      height: 29,
      child: Row(
        children: [
          Container(
            width: 18,
            height: 18,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: Color(0x16FFFFFF),
            ),
            child: Text(
              '$rank',
              textScaler: TextScaler.noScaling,
              style: const TextStyle(
                color: K.muted,
                fontSize: 10,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 5),
          SizedBox(
            width: 20,
            height: 20,
            child: data == null
                ? null
                : AvatarPapan(
                    url: data.avatar,
                    nama: data.nama,
                    size: 20,
                    userId: data.userId,
                  ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              data?.nama ?? '—',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: K.text,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 4),
          Flexible(
            flex: 0,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 64),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Text(
                  data?.nilai ?? '',
                  maxLines: 1,
                  style: const TextStyle(
                    color: K.secondaryText,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
