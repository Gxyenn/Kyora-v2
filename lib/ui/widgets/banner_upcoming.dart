import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/title_pref.dart';
import '../../data/models.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import 'cahaya_soft.dart';
import 'common.dart';

/// Tinggi kartu banner upcoming; skeleton memakai angka yang sama supaya
/// isi di bawahnya tidak melompat saat data datang.
const double tinggiBannerUpcoming = 204;

/// Banner hero khusus anime akan rilis tahun ini di Beranda mode anime.
///
/// Beda bahasa dari hero Update Terbaru (`KartuSorotan`: poster miring di
/// kiri + angka ringkas): di sini gambar lebar (banner, cadangan poster)
/// memenuhi kartu, label "Akan Rilis (tahun)" menempel di kiri atas, dan
/// judul + tanggal rilis + hitung mundur duduk di atas gradasi gelap di
/// bawah. Datanya daftar upcoming yang sama dengan rail Akan Rilis di
/// Beranda — widget ini tidak meminta apa pun ke server. Ketuk membuka
/// detail lewat [onOpen] (Beranda meneruskan anime-nya sebagai animeAwal).
/// Auto-geser mengikuti hero existing: tiap 5,2 detik, berhenti saat
/// Beranda tidak di depan atau animasi dimatikan.
class BannerUpcomingCarousel extends StatefulWidget {
  const BannerUpcomingCarousel({
    super.key,
    required this.items,
    required this.tahun,
    required this.onOpen,
    this.intervalGeser = const Duration(milliseconds: 5200),
  });

  final List<Anime> items;

  /// Tahun label "Akan Rilis (tahun)", sama dengan tahun data upcoming
  /// yang diminta Beranda.
  final int tahun;
  final ValueChanged<Anime> onOpen;
  final Duration intervalGeser;

  @override
  State<BannerUpcomingCarousel> createState() =>
      _BannerUpcomingCarouselState();
}

class _BannerUpcomingCarouselState extends State<BannerUpcomingCarousel> {
  // < 1 supaya kartu berikutnya mengintip, sama seperti hero existing.
  final PageController _controller = PageController(viewportFraction: .92);
  Timer? _timer;
  int _index = 0;
  bool _tickerAktif = true;
  bool _ruteAktif = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tickerAktif = TickerMode.of(context);
    _ruteAktif = ModalRoute.of(context)?.isCurrent ?? true;
    _jadwalGeser();
  }

  @override
  void didUpdateWidget(BannerUpcomingCarousel old) {
    super.didUpdateWidget(old);
    if (old.items.length != widget.items.length) {
      // Refresh katalog bisa menyusutkan daftar: jangan sampai indeks
      // menunjuk halaman yang sudah tidak ada.
      if (_index >= widget.items.length) {
        _index = widget.items.isEmpty ? 0 : widget.items.length - 1;
        if (_controller.hasClients) _controller.jumpToPage(_index);
      }
      _jadwalGeser();
    }
  }

  void _jadwalGeser() {
    _timer?.cancel();
    if (MediaQuery.disableAnimationsOf(context) || widget.items.length < 2) {
      return;
    }
    _timer = Timer.periodic(widget.intervalGeser, (_) {
      if (_controller.hasClients && mounted && _tickerAktif && _ruteAktif) {
        _controller.animateToPage(
          (_index + 1) % widget.items.length,
          duration: const Duration(milliseconds: 450),
          curve: Curves.easeInOutCubic,
        );
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      SizedBox(
        height: tinggiBannerUpcoming,
        child: PageView.builder(
          controller: _controller,
          padEnds: false,
          clipBehavior: Clip.none,
          itemCount: widget.items.length,
          onPageChanged: (v) => setState(() => _index = v),
          itemBuilder: (context, i) {
            final anime = widget.items[i];
            return Padding(
              padding: const EdgeInsets.only(right: 10),
              child: KartuBannerUpcoming(
                anime: anime,
                tahun: widget.tahun,
                onTap: () => widget.onOpen(anime),
              ),
            );
          },
        ),
      ),
      if (widget.items.length > 1) ...[
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(widget.items.length, (i) {
            final active = i == _index;
            return GestureDetector(
              onTap: () => _controller.animateToPage(
                i,
                duration: const Duration(milliseconds: 350),
                curve: Curves.easeOutCubic,
              ),
              child: AnimatedContainer(
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 360),
                curve: Curves.easeOutCubic,
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: active ? 20 : 7,
                height: 7,
                decoration: BoxDecoration(
                  color: active ? K.accent : K.muted.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            );
          }),
        ),
      ],
    ],
  );
}

/// Satu kartu banner upcoming: gambar lebar penuh, label tahun, lalu
/// judul + tanggal + hitung mundur. Tanpa border; label dan chip hitung
/// mundur solid, cahaya soft aksen berkumpul di labelnya.
class KartuBannerUpcoming extends StatelessWidget {
  const KartuBannerUpcoming({
    super.key,
    required this.anime,
    required this.tahun,
    required this.onTap,
  });

  final Anime anime;
  final int tahun;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final gambar = anime.banner.isNotEmpty ? anime.banner : anime.poster;
    final tanggal = anime.labelRilis;
    final hitungMundur = anime.countdownText;
    final meta = [
      anime.type,
      ...anime.genres.take(2),
    ].where((s) => s.isNotEmpty).join(' · ');
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(K.radiusKartu),
          child: Stack(
            fit: StackFit.expand,
            children: [
              Poster(gambar, slug: anime.slug, label: judul(anime)),
              // Gradasi gelap dari bawah supaya judul/tanggal terbaca di
              // gambar apa pun; bagian atas gambar tetap bersih.
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: [.42, 1],
                    colors: [Colors.transparent, Color(0xE6000000)],
                  ),
                ),
              ),
              Positioned(
                left: 12,
                top: 12,
                child: CahayaSoft(
                  warna: K.accent,
                  intensitas: .8,
                  sebaran: 14,
                  posisi: const Alignment(-.6, 0),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      gradient: K.primaryBrush,
                      borderRadius: BorderRadius.circular(50),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          KyoraIcons.newReleases,
                          size: 13,
                          color: Colors.white,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          'Akan Rilis $tahun',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: .2,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 14,
                right: 14,
                bottom: 12,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (meta.isNotEmpty)
                      Text(
                        meta,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFFD8DCE8),
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    Text(
                      judul(anime),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        height: 1.15,
                        letterSpacing: -0.3,
                      ),
                    ),
                    if (tanggal.isNotEmpty || hitungMundur.isNotEmpty) ...[
                      const SizedBox(height: 7),
                      Row(
                        children: [
                          if (tanggal.isNotEmpty) ...[
                            const Icon(
                              KyoraIcons.calendarMonth,
                              size: 14,
                              color: Color(0xFFD8DCE8),
                            ),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                tanggal,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Color(0xFFD8DCE8),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                          if (hitungMundur.isNotEmpty) ...[
                            if (tanggal.isNotEmpty) const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: K.action,
                                borderRadius: BorderRadius.circular(50),
                              ),
                              child: Text(
                                hitungMundur,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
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

/// Skeleton banner upcoming seukuran carousel aslinya: kartu
/// [tinggiBannerUpcoming] + baris titik indikator di bawahnya.
class SkeletonBannerUpcoming extends StatelessWidget {
  const SkeletonBannerUpcoming({super.key});

  @override
  Widget build(BuildContext context) => const Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Skeleton(height: tinggiBannerUpcoming, radius: K.radiusKartu),
      SizedBox(height: 10),
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Skeleton(width: 20, height: 7, radius: 4),
          SizedBox(width: 6),
          Skeleton(width: 7, height: 7, radius: 4),
          SizedBox(width: 6),
          Skeleton(width: 7, height: 7, radius: 4),
        ],
      ),
    ],
  );
}
