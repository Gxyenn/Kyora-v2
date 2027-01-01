import 'package:flutter/material.dart';

import '../theme.dart';
import 'avatar_frame.dart';
import 'podium_papan.dart';

/// Tinggi isi pratinjau banner Explore.
const double tinggiPratinjauPapan = 226;

/// Tinggi tampil banner: mengikuti lebar layar, lebih ringkas dari rancangan.
double tinggiBannerPapan(BuildContext context) =>
    (MediaQuery.sizeOf(context).width * .47).clamp(164.0, 188.0);

/// Pratinjau ringkas papan peringkat: juara 1 besar di kiri, peringkat 2
/// dan 3 sebagai kartu kaca, peringkat 4 dan 5 sebagai baris rapi.
class PratinjauPapan extends StatelessWidget {
  const PratinjauPapan({super.key, required this.baris});
  final List<BarisPapan> baris;

  BarisPapan? _peringkat(int rank) =>
      baris.where((b) => b.rank == rank).firstOrNull;

  @override
  Widget build(BuildContext context) {
    // Disusun pada tinggi rancangan lalu diperkecil seragam, jadi
    // proporsinya tetap dan tidak ada yang meluber.
    final tinggi = tinggiBannerPapan(context);
    return SizedBox(
      height: tinggi,
      child: LayoutBuilder(
        builder: (context, c) => FittedBox(
          fit: BoxFit.fill,
          child: SizedBox(
            width: c.maxWidth * tinggiPratinjauPapan / tinggi,
            height: tinggiPratinjauPapan,
            child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Expanded(flex: 11, child: _Juara(_peringkat(1))),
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
                    color: const Color(0x0DFFFFFF),
                    borderRadius: BorderRadius.circular(14),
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
          ),
        ),
      ),
    );
  }
}

/// Kotak kaca bernuansa medali; isinya mengecil bila font sistem besar.
class _Kotak extends StatelessWidget {
  const _Kotak({required this.posisi, required this.child});
  final int posisi;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final juara = posisi == 1;
    return Container(
      padding: EdgeInsets.all(juara ? 10 : 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        color: juara ? null : const Color(0x0DFFFFFF),
        gradient: juara
            ? LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  K.gold.withValues(alpha: .14),
                  const Color(0x0DFFFFFF),
                ],
              )
            : null,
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
  const _Juara(this.b);
  final BarisPapan? b;

  @override
  Widget build(BuildContext context) {
    final data = b;
    return _Kotak(
      posisi: 1,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
            decoration: BoxDecoration(
              color: K.gold.withValues(alpha: .16),
              borderRadius: BorderRadius.circular(50),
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
          // Ruang cukup untuk bingkai avatar (meluber 1/0,82× foto)
          // supaya border peringkat 1 tidak terpotong.
          SizedBox(
            height: 84,
            width: double.infinity,
            child: Center(
              child: data == null
                  ? null
                  : data.emblemClan != null
                  ? data.emblemClan!(44)
                  : data.lencanaClan != null && data.avatar.isEmpty
                  ? FittedBox(fit: BoxFit.scaleDown, child: data.lencanaClan)
                  : frameById(data.bingkai) != null
                  ? AvatarPapan(
                      url: data.avatar,
                      nama: data.nama,
                      size: 44,
                      bingkai: data.bingkai,
                      userId: data.userId,
                    )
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
                        size: 44,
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
        children: [
          // Ruang cukup untuk bingkai avatar supaya border peringkat
          // 2-3 tidak terpotong cincin medali/kotaknya.
          SizedBox(
            width: 54,
            height: 54,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                if (data != null)
                  Center(
                    child: data.emblemClan != null
                        ? data.emblemClan!(30)
                        : frameById(data.bingkai) != null
                        ? AvatarPapan(
                            url: data.avatar,
                            nama: data.nama,
                            size: 30,
                            bingkai: data.bingkai,
                            userId: data.userId,
                          )
                        : Container(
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
                            size: 30,
                            bingkai: data.bingkai,
                            userId: data.userId,
                          ),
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
                      border: Border.all(color: K.sheetSurface, width: 1.5),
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
          const SizedBox(height: 5),
          NamaBercentangPapan(
            nama: data?.nama ?? '—',
            centang: data?.centang,
            bingkaiCentang: data?.bingkaiCentang,
            frameId: data?.bingkai ?? '',
            fontSize: 12,
            tengah: true,
          ),
          Text(
            data?.nilai ?? '',
            maxLines: 1,
            style: TextStyle(
              color: medali,
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
            ),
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
      height: 38,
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
          const SizedBox(width: 4),
          // Sayap bingkai meluber jauh dari foto, jadi ruangnya dibuat
          // lebih besar daripada foto supaya tidak terpotong/bertumpuk.
          SizedBox(
            width: 34,
            height: 34,
            child: data == null
                ? null
                : Center(
                    child: data.emblemClan != null
                        ? data.emblemClan!(19)
                        : AvatarPapan(
                            url: data.avatar,
                            nama: data.nama,
                            size: 18,
                            bingkai: data.bingkai,
                            userId: data.userId,
                          ),
                  ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: NamaBercentangPapan(
              nama: data?.nama ?? '—',
              centang: data?.centang,
              bingkaiCentang: data?.bingkaiCentang,
              frameId: data?.bingkai ?? '',
              fontSize: 12,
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
