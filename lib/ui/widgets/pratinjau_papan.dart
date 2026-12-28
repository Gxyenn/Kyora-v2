import 'package:flutter/material.dart';

import '../theme.dart';
import 'podium_papan.dart';

/// Tinggi isi pratinjau banner Explore.
const double tinggiPratinjauPapan = 172;

/// Pratinjau ringkas papan peringkat: juara 1 besar di kiri, peringkat 2
/// dan 3 sebagai kartu, peringkat 4 dan 5 sebagai baris.
class PratinjauPapan extends StatelessWidget {
  const PratinjauPapan({super.key, required this.baris});
  final List<BarisPapan> baris;

  BarisPapan? _peringkat(int rank) =>
      baris.where((b) => b.rank == rank).firstOrNull;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: tinggiPratinjauPapan,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        Expanded(flex: 10, child: _Juara(_peringkat(1))),
        Expanded(
          flex: 17,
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
              const SizedBox(height: 4),
              _Baris(_peringkat(4), 4),
              const Divider(height: 1, color: Color(0x1FFFFFFF)),
              _Baris(_peringkat(5), 5),
            ],
          ),
        ),
      ],
    ),
  );
}

/// Kotak bergaris warna medali; isinya mengecil bila font sistem besar.
class _Kotak extends StatelessWidget {
  const _Kotak({required this.posisi, required this.child});
  final int posisi;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final medali = warnaMedali(posisi);
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: medali.withValues(alpha: .7)),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            medali.withValues(alpha: .20),
            medali.withValues(alpha: .05),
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
          SizedBox(
            height: 62,
            width: double.infinity,
            child: Center(
              child: data == null
                  ? null
                  : data.lencanaClan != null
                  ? FittedBox(fit: BoxFit.scaleDown, child: data.lencanaClan)
                  : AvatarPapan(
                      url: data.avatar,
                      nama: data.nama,
                      size: 48,
                      bingkai: data.bingkai,
                      userId: data.userId,
                    ),
            ),
          ),
          const SizedBox(height: 6),
          NamaBercentangPapan(
            nama: data?.nama ?? '—',
            centang: data?.centang,
            bingkaiCentang: data?.bingkaiCentang,
            frameId: data?.bingkai ?? '',
            fontSize: 13,
            tengah: true,
          ),
          Text(
            data?.nilai ?? '',
            maxLines: 1,
            style: const TextStyle(
              color: K.gold,
              fontSize: 16,
              fontWeight: FontWeight.w900,
            ),
          ),
          Text(
            data?.keterangan ?? '',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Color(0x99FFFFFF), fontSize: 10.5),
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
    return _Kotak(
      posisi: posisi,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SizedBox(
                width: 40,
                height: 40,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    if (data != null)
                      AvatarPapan(
                        url: data.avatar,
                        nama: data.nama,
                        size: 36,
                        bingkai: data.bingkai,
                        userId: data.userId,
                      ),
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: Container(
                        width: 17,
                        height: 17,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: warnaMedali(posisi),
                        ),
                        child: Text(
                          '$posisi',
                          textScaler: TextScaler.noScaling,
                          style: const TextStyle(
                            color: Color(0xFF14161C),
                            fontSize: 10,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    data?.nilai ?? '',
                    maxLines: 1,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w900,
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
            fontSize: 12.5,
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
      height: 30,
      child: Row(
        children: [
          SizedBox(
            width: 22,
            child: Text(
              '$rank',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Color(0x99FFFFFF),
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 6),
          SizedBox(
            width: 22,
            height: 22,
            child: data == null
                ? null
                : AvatarPapan(
                    url: data.avatar,
                    nama: data.nama,
                    size: 22,
                    userId: data.userId,
                  ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              data?.nama ?? '—',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: K.text, fontSize: 12.5),
            ),
          ),
          Text(
            data?.nilai ?? '',
            maxLines: 1,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}
