import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../core/config.dart';
import '../../core/title_pref.dart';
import '../../data/media_upload.dart';
import '../../data/models.dart';
import '../theme.dart';
import 'kyora_komponen.dart';
import 'kyora_logo.dart';
import '../kyora_icons.dart';

export 'kyora_komponen.dart';
export 'kyora_logo.dart';

void message(BuildContext context, Object error) {
  // Toast satu baris permukaan bar (skill §7.5).
  tampilkanToastKyora(context, error is String ? error : friendlyError(error));
}

Future<T?> openPage<T>(BuildContext context, Widget page) =>
    Navigator.of(context).push<T>(
      PageRouteBuilder<T>(
        transitionDuration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : K.motion,
        pageBuilder: (context, animation, secondary) => page,
        transitionsBuilder: (context, animation, secondary, child) =>
            FadeTransition(
              opacity: CurvedAnimation(
                parent: animation,
                curve: Curves.easeOut,
              ),
              child: SlideTransition(
                position: Tween(begin: const Offset(.035, 0), end: Offset.zero)
                    .animate(
                      CurvedAnimation(
                        parent: animation,
                        curve: Curves.easeOutCubic,
                      ),
                    ),
                child: child,
              ),
            ),
      ),
    );

class Brand extends StatelessWidget {
  const Brand({super.key, this.small = false, this.subtitle});
  final bool small;
  final String? subtitle;

  @override
  Widget build(BuildContext context) => KyoraLogo(
    markSize: small ? 34 : 38,
    titleSize: small ? 18 : 20,
    subtitle: subtitle,
  );
}

class Poster extends StatelessWidget {
  const Poster(
    this.url, {
    super.key,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.label = 'Poster anime',
  });
  final String url, label;
  final double? width, height;
  final BoxFit fit;
  @override
  Widget build(BuildContext context) {
    final placeholder = Container(
      color: K.surface2,
      width: width,
      height: height,
      child: Center(
        child: Icon(KyoraIcons.movieCreation, color: K.textMuted, size: 32),
      ),
    );
    return Semantics(
      image: true,
      label: label,
      child: url.isEmpty
          ? placeholder
          : CachedNetworkImage(
              imageUrl: url,
              // Header gambar persis Kotlin (UA browser + Accept tanpa AVIF).
              httpHeaders: headerGambarKyora,
              width: width,
              height: height,
              fit: fit,
              fadeInDuration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : K.motion,
              // Gambar beranimasi (GIF avatar Premium, foto Google, media
              // server tanpa ekstensi) jangan di-resize: dekode ukuran
              // cache membekukan animasinya di bingkai pertama.
              memCacheWidth: mungkinBeranimasi(url)
                  ? null
                  : width == null
                  ? 900
                  : (width! * 3).round().clamp(1, 1600),
              placeholder: (_, _) => placeholder,
              errorWidget: (_, _, _) => placeholder,
            ),
    );
  }
}

class StatusPanel extends StatelessWidget {
  const StatusPanel({
    super.key,
    required this.title,
    this.subtitle,
    this.icon = KyoraIcons.cloudOff,
    this.onRetry,
    this.action = 'Coba lagi',
  });
  final String title, action;
  final String? subtitle;
  final IconData icon;
  final VoidCallback? onRetry;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(24),
    child: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 32, color: K.accentText),
          const SizedBox(height: 16),
          Text(
            title,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: K.textPrimary,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 8),
            Text(
              subtitle!,
              textAlign: TextAlign.center,
              style: KyoraTeks.caption,
            ),
          ],
          if (onRetry != null) ...[
            const SizedBox(height: 16),
            KyoraTombol(
              label: action,
              ikon: KyoraIcons.refresh,
              jenis: KyoraJenisTombol.sekunder,
              onTap: onRetry,
            ),
          ],
        ],
      ),
    ),
  );
}

/// Blok skeleton shimmer — alias [KyoraSkeleton] (dasar 0x1AFFFFFF,
/// radius bawaan 10, sapuan 1,5 dtk) supaya pemanggil lama ikut paritas.
class Skeleton extends StatelessWidget {
  const Skeleton({super.key, this.height = 180, this.width, this.radius});
  final double height;
  final double? width;
  final double? radius;
  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Sedang memuat',
    child: KyoraSkeleton(width: width, height: height, radius: radius ?? 10),
  );
}

class LoadingPage extends StatelessWidget {
  const LoadingPage({super.key});
  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(24),
    children: const [
      Skeleton(height: 212, radius: K.radiusKartu),
      SizedBox(height: 24),
      Skeleton(height: 26, width: 160),
      SizedBox(height: 16),
      Skeleton(height: 200),
    ],
  );
}

/// Judul seksi katalog (skill §5): 16 ExtraBold, aksi teks aksen
/// target sentuh min 48. Jarak atas 24 / bawah 12 dari widget ini.
class SectionTitle extends StatelessWidget {
  const SectionTitle(
    this.title, {
    super.key,
    this.subtitle,
    this.action,
    this.onTap,
  });
  final String title;
  final String? subtitle, action;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final pad = KyoraDimensScope.of(context).paddingLayar;
    return Padding(
      padding: EdgeInsets.fromLTRB(pad, 24, pad - 8, 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: KyoraTeks.judulSeksi,
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: KyoraTeks.caption,
                  ),
                ],
              ],
            ),
          ),
          if (onTap != null)
            Semantics(
              button: true,
              label: action ?? 'Lihat semua',
              child: KyoraClickable(
                onTap: onTap,
                borderRadius: BorderRadius.circular(K.radiusPil),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        action ?? 'Lihat semua',
                        style: TextStyle(
                          color: K.accentText,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Icon(
                        KyoraIcons.chevronRight,
                        size: 18,
                        color: K.accentText,
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Nilai episode yang layak jadi badge (port `EpisodeBadgeText` Kotlin):
/// awalan Episode/Eps/Ep/Ch dibuang, sisanya harus mengandung angka.
String? episodeBadgeText(String raw) {
  var t = raw.trim();
  if (t.isEmpty) return null;
  final rendah = t.toLowerCase();
  for (final awalan in const ['episode', 'chapter', 'eps', 'ep', 'ch']) {
    if (rendah.startsWith(awalan)) {
      t = t.substring(awalan.length);
      break;
    }
  }
  t = t.trim().replaceFirst(RegExp(r'^[.:\-\s]+'), '');
  return (t.isNotEmpty && t.contains(RegExp(r'\d'))) ? t : null;
}

/// "9.30" -> "9.3"; bukan angka dibiarkan apa adanya (port `formatScore`).
String formatScore(String raw) {
  final v = double.tryParse(raw.trim());
  return v == null ? raw : v.toStringAsFixed(1);
}

/// Badge "EP n" / "CH n" di atas poster: radius 8, mediaScrim 60%,
/// padding 7/3, 10sp w600 tabular.
class EpisodeBadge extends StatelessWidget {
  const EpisodeBadge(this.nomor, {super.key, required this.komik});
  final String nomor;
  final bool komik;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
    decoration: BoxDecoration(
      color: K.mediaScrim,
      borderRadius: BorderRadius.circular(8),
    ),
    child: Text(
      komik ? 'CH $nomor' : 'EP $nomor',
      maxLines: 1,
      style: const TextStyle(
        color: Colors.white,
        fontSize: 10,
        fontWeight: FontWeight.w600,
        letterSpacing: .3,
        fontFeatures: KyoraTeks.fiturAngkaTabular,
      ),
    ),
  );
}

bool slugKomik(String slug) =>
    slug.startsWith('mg--') ||
    slug.startsWith('mw--') ||
    slug.startsWith('mh--');

/// Kartu anime katalog: poster 2:3 radius 16 (media, skill §4) tidak
/// di belakang glass, scrim kaki ≥60% di belakang badge episode,
/// badge skor/peringkat mediaScrim angka tabular, judul 13 SemiBold
/// dua baris + subjudul 11 muted di bawah poster. Lebar 130 → tinggi
/// 263 (poster 195 + teks 68); skeleton kartu mengikuti persis.
class AnimeTile extends StatelessWidget {
  const AnimeTile(this.anime, {super.key, required this.onTap, this.rank});
  final Anime anime;
  final VoidCallback onTap;
  final int? rank;
  @override
  Widget build(BuildContext context) {
    final ep = episodeBadgeText(anime.episode);
    final skor = anime.score.trim();
    final sub = anime.type.trim().isNotEmpty
        ? anime.type.trim()
        : anime.status.trim();
    return Semantics(
      button: true,
      label: '${judul(anime)}${ep == null ? '' : ', episode $ep'}',
      child: KyoraClickable(
        onTap: onTap,
        borderRadius: BorderRadius.circular(K.radiusPoster),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            AspectRatio(
              aspectRatio: 2 / 3,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(K.radiusPoster),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ColoredBox(color: K.surface1),
                    if (anime.poster.isNotEmpty)
                      Poster(anime.poster, label: judul(anime))
                    else
                      Center(
                        child: Icon(
                          KyoraIcons.brokenImage,
                          color: K.textMuted,
                          size: 20,
                        ),
                      ),
                    // Scrim kaki: ≥60% hitam di zona badge bawah.
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          stops: [.55, .82, 1],
                          colors: [
                            Color(0x00000000),
                            Color(0x99000000),
                            Color(0xB3000000),
                          ],
                        ),
                      ),
                    ),
                    if (ep != null)
                      Positioned(
                        left: 7,
                        bottom: 7,
                        child: EpisodeBadge(ep, komik: slugKomik(anime.slug)),
                      ),
                    if (skor.isNotEmpty)
                      Positioned(
                        right: 7,
                        top: 7,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: K.mediaScrim,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            spacing: 3,
                            children: [
                              Icon(KyoraIcons.star, size: 11, color: K.premium),
                              Text(
                                formatScore(skor),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                  fontFeatures: KyoraTeks.fiturAngkaTabular,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    if (rank != null)
                      Positioned(
                        left: 7,
                        top: 7,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: K.mediaScrim,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '${rank!}'.padLeft(2, '0'),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              fontFeatures: KyoraTeks.fiturAngkaTabular,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Tinggi judul selalu dua baris supaya rel/grid rata;
                  // ikut skala font supaya font 200% tidak terpotong.
                  SizedBox(
                    height: MediaQuery.textScalerOf(context).scale(36),
                    child: Text(
                      judul(anime),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: K.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        height: 18 / 13,
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  // Baris subjudul selalu ada (kosong = spasi) demi
                  // tinggi kartu konsisten antarjudul.
                  Text(
                    sub.isEmpty ? ' ' : sub,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: K.textMuted,
                      fontSize: 11,
                      height: 14 / 11,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class Tag extends StatelessWidget {
  const Tag(
    this.text, {
    super.key,
    this.accent = false,
    this.icon,
    this.iconColor = Colors.white,
  });
  final String text;
  final bool accent;
  final IconData? icon;
  final Color iconColor;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
    decoration: BoxDecoration(
      color: accent ? K.accentTint : K.mediaScrim,
      borderRadius: BorderRadius.circular(8),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 11, color: iconColor),
          const SizedBox(width: 3),
        ],
        Flexible(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10,
              color: accent ? K.textPrimary : Colors.white,
              fontWeight: FontWeight.w700,
              fontFeatures: KyoraTeks.fiturAngkaTabular,
            ),
          ),
        ),
      ],
    ),
  );
}

/// Kartu Update Terbaru: kartu fitur radius 22 surface1, poster penuh
/// setinggi 174 (tidak di belakang glass), badge episode mediaScrim
/// di kiri bawah poster, judul dua baris di dalam kartu. Rel 130×232.
class KartuUpdate extends StatelessWidget {
  const KartuUpdate(this.anime, {super.key, required this.onTap});
  final Anime anime;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ep = episodeBadgeText(anime.episode);
    return Semantics(
      button: true,
      label: '${judul(anime)}${ep == null ? '' : ', episode $ep'}',
      child: KyoraClickable(
        onTap: onTap,
        borderRadius: BorderRadius.circular(K.radiusKartu),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(K.radiusKartu),
          child: ColoredBox(
            color: K.surface1,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: 174,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Poster(anime.poster, label: judul(anime)),
                      if (ep != null)
                        Positioned(
                          left: 9,
                          bottom: 9,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: K.mediaScrim,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              slugKomik(anime.slug) ? 'Ch $ep' : 'Ep $ep',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                fontFeatures: KyoraTeks.fiturAngkaTabular,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                    child: Text(
                      judul(anime),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: K.textPrimary,
                        fontSize: 13,
                        height: 18 / 13,
                        fontWeight: FontWeight.w700,
                      ),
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

class AnimeRail extends StatelessWidget {
  const AnimeRail(
    this.items, {
    super.key,
    required this.onOpen,
    this.ranked = false,
    this.berkartu = false,
  });
  final List<Anime> items;
  final ValueChanged<Anime> onOpen;
  final bool ranked;

  /// Pakai [KartuUpdate] (rail Update Terbaru di Beranda).
  final bool berkartu;
  @override
  Widget build(BuildContext context) => SizedBox(
    // Lebar 130: poster 2:3 = 195, judul 2 baris + subjudul = 263 di
    // font normal; kartu update 232. Keduanya tumbuh mengikuti skala
    // font (judul tidak terpotong di font 200%).
    height: berkartu
        ? 196 + MediaQuery.textScalerOf(context).scale(36)
        : 211 + MediaQuery.textScalerOf(context).scale(52),
    child: ListView.separated(
      padding: EdgeInsets.symmetric(
        horizontal: KyoraDimensScope.of(context).paddingLayar,
      ),
      scrollDirection: Axis.horizontal,
      itemCount: items.length,
      separatorBuilder: (_, _) => const SizedBox(width: 12),
      itemBuilder: (_, i) => SizedBox(
        width: 130,
        child: berkartu
            ? KartuUpdate(items[i], onTap: () => onOpen(items[i]))
            : AnimeTile(
                items[i],
                onTap: () => onOpen(items[i]),
                rank: ranked ? i + 1 : null,
              ),
      ),
    ),
  );
}

/// Daftar kartu baris, sama dengan seksi Selesai Tayang di Beranda.
class AnimeRows extends StatelessWidget {
  const AnimeRows(
    this.items, {
    super.key,
    required this.onOpen,
    this.controller,
    this.footer,
    this.header,
  });
  final List<Anime> items;
  final ValueChanged<Anime> onOpen;
  final ScrollController? controller;
  final Widget? footer, header;
  @override
  Widget build(BuildContext context) {
    final pad = KyoraDimensScope.of(context).paddingLayar;
    return CustomScrollView(
      controller: controller,
      slivers: [
        if (header != null) SliverToBoxAdapter(child: header),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(pad, 4, pad, 0),
          sliver: SliverList.separated(
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, i) =>
                AnimeListRow(anime: items[i], onTap: () => onOpen(items[i])),
          ),
        ),
        if (footer != null) SliverToBoxAdapter(child: footer),
        SliverToBoxAdapter(
          child: SizedBox(height: 24 + MediaQuery.paddingOf(context).bottom),
        ),
      ],
    );
  }
}

/// Satu baris kartu anime horizontal katalog (Beranda Selesai Tayang,
/// hasil Pencarian, Jadwal, jelajah): kartu fitur radius 22 surface1,
/// poster inset 104×156 radius 16 (tidak di belakang glass), isi
/// tenang — judul dua baris, satu baris meta (status · episode ·
/// skor tabular), genre satu baris, sinopsis maks dua baris.
/// Tinggi 180 di ukuran font normal; di font besar isi tumbuh,
/// poster tetap, tidak ada teks terpotong paksa.
class AnimeListRow extends StatelessWidget {
  const AnimeListRow({
    super.key,
    required this.anime,
    required this.onTap,
    this.index,
  });

  final Anime anime;
  final VoidCallback onTap;
  final int? index;

  String? _labelEpisode(Anime a) {
    final t =
        (a.totalEpisodes.trim().isNotEmpty
                ? a.totalEpisodes.trim()
                : episodeBadgeText(a.episode) ?? '')
            .trim();
    if (t.isEmpty) return null;
    return t.toLowerCase().contains('eps') ? t : '$t Eps';
  }

  @override
  Widget build(BuildContext context) {
    final eps = _labelEpisode(anime);
    final status = anime.status.trim();
    final tanggal = anime.tanggal.trim();
    final skor = anime.score.trim();
    final sinopsis = anime.synopsis.trim();
    final studio = anime.studio.trim();
    final genre = anime.genres.take(3).join(' · ');
    final meta = [
      if (status.isNotEmpty) status,
      ?eps,
      if (tanggal.isNotEmpty) tanggal,
    ].join('  ·  ');

    return Semantics(
      button: true,
      label: judul(anime),
      child: Material(
        color: K.surface1,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(K.radiusKartu),
          side: K.edge == null ? BorderSide.none : BorderSide(color: K.edge!),
        ),
        clipBehavior: Clip.antiAlias,
        child: KyoraClickable(
          onTap: onTap,
          borderRadius: BorderRadius.circular(K.radiusKartu),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 180),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Stack(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(K.radiusPoster),
                        child: Poster(
                          anime.poster,
                          width: 104,
                          height: 156,
                          label: judul(anime),
                        ),
                      ),
                      if (index != null)
                        Positioned(
                          left: 6,
                          top: 6,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: K.mediaScrim,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '${index! + 1}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                fontFeatures: KyoraTeks.fiturAngkaTabular,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          judul(anime),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: K.textPrimary,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            height: 20 / 15,
                          ),
                        ),
                        if (meta.isNotEmpty || skor.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              if (meta.isNotEmpty)
                                Flexible(
                                  child: Text(
                                    meta,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: K.textSecondary,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      fontFeatures: KyoraTeks.fiturAngkaTabular,
                                    ),
                                  ),
                                ),
                              if (skor.isNotEmpty) ...[
                                if (meta.isNotEmpty) const SizedBox(width: 8),
                                Icon(
                                  KyoraIcons.star,
                                  size: 13,
                                  color: K.premium,
                                ),
                                const SizedBox(width: 3),
                                Text(
                                  formatScore(skor),
                                  style: TextStyle(
                                    color: K.textPrimary,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    fontFeatures: KyoraTeks.fiturAngkaTabular,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ],
                        if (genre.isNotEmpty || studio.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            [
                              if (genre.isNotEmpty) genre,
                              if (studio.isNotEmpty) studio,
                            ].join('  ·  '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: KyoraTeks.caption,
                          ),
                        ],
                        if (sinopsis.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text(
                            sinopsis,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: K.textMuted,
                              fontSize: 12,
                              height: 16 / 12,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Daftar skeleton baris — geometri `AnimeListSkeleton` Kotlin lewat
/// [KyoraListSkeleton]. [tepi] bawaan 0 karena pemanggil Flutter sudah
/// memberi padding layar sendiri (Kotlin: 13 di dalam lebarkan 16).
class AnimeListSkeleton extends StatelessWidget {
  const AnimeListSkeleton({super.key, this.count = 8, this.tepi = 0});
  final int count;
  final double tepi;

  @override
  Widget build(BuildContext context) =>
      KyoraListSkeleton(count: count, tepi: tepi);
}

/// Menjalankan animasi [child] (bingkai, warna nama, tag) hanya saat terlihat
/// di layar dan setelah transisi buka halaman selesai.
class AnimasiHemat extends StatefulWidget {
  const AnimasiHemat({super.key, required this.child});
  final Widget child;

  @override
  State<AnimasiHemat> createState() => _AnimasiHematState();
}

class _AnimasiHematState extends State<AnimasiHemat> {
  ScrollPosition? _posisi;
  Animation<double>? _transisi;
  bool _aktif = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _posisi?.removeListener(_cek);
    _posisi = Scrollable.maybeOf(context)?.position?..addListener(_cek);
    _transisi?.removeStatusListener(_status);
    _transisi = ModalRoute.of(context)?.animation?..addStatusListener(_status);
    _nanti();
  }

  @override
  void didUpdateWidget(AnimasiHemat old) {
    super.didUpdateWidget(old);
    _nanti();
  }

  void _status(AnimationStatus _) => _nanti();

  void _nanti() => WidgetsBinding.instance.addPostFrameCallback((_) => _cek());

  void _cek() {
    if (!mounted) return;
    final kotak = context.findRenderObject();
    final layar = Scrollable.maybeOf(context)?.context.findRenderObject();
    var terlihat = _transisi?.isCompleted ?? true;
    if (terlihat && kotak is RenderBox && layar is RenderBox) {
      final y = kotak.localToGlobal(Offset.zero, ancestor: layar).dy;
      terlihat = y < layar.size.height && y + kotak.size.height > 0;
    }
    if (terlihat != _aktif) setState(() => _aktif = terlihat);
  }

  @override
  void dispose() {
    _posisi?.removeListener(_cek);
    _transisi?.removeStatusListener(_status);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TickerMode(
    enabled: _aktif,
    child: RepaintBoundary(child: widget.child),
  );
}
