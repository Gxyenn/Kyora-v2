import 'dart:async';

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

/// Kunci navigator akar aplikasi (dipasang di MaterialApp `main.dart`).
final kunciNavigatorKyora = GlobalKey<NavigatorState>();

/// Konteks untuk dialog/sheet dari permukaan overlay global (Kyroom)
/// yang hidup di atas Navigator: Navigator tidak ada di leluhurnya,
/// jadi pakai konteks navigator akar. Di dalam route biasa konteks
/// asal dipakai apa adanya.
BuildContext konteksDialogKyora(BuildContext context) =>
    Navigator.maybeOf(context, rootNavigator: true)?.context ??
    kunciNavigatorKyora.currentContext ??
    context;

void message(BuildContext context, Object error) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(error is String ? error : friendlyError(error))),
  );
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

class Poster extends StatefulWidget {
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
  State<Poster> createState() => _PosterState();
}

class _PosterState extends State<Poster> {
  /// Batas muat ulang otomatis; jedanya 2, 4, lalu 8 detik.
  static const _maksUlang = 3;
  int _ulang = 0;
  Timer? _jadwal;

  @override
  void didUpdateWidget(Poster old) {
    super.didUpdateWidget(old);
    if (old.url != widget.url) {
      _jadwal?.cancel();
      _jadwal = null;
      _ulang = 0;
    }
  }

  @override
  void dispose() {
    _jadwal?.cancel();
    super.dispose();
  }

  void _jadwalkanUlang() {
    if (_jadwal != null || _ulang >= _maksUlang) return;
    final url = widget.url;
    _jadwal = Timer(Duration(seconds: 2 << _ulang), () async {
      try {
        await CachedNetworkImage.evictFromCache(url);
      } catch (_) {
        // Cache tidak bisa dibersihkan; tetap coba muat lagi.
      }
      if (!mounted || widget.url != url) return;
      setState(() {
        _jadwal = null;
        _ulang++;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final url = widget.url;
    final width = widget.width;
    // Bidang polos tanpa ikon, dipakai saat memuat maupun gagal.
    final placeholder = Container(
      color: K.elevated,
      width: width,
      height: widget.height,
    );
    return Semantics(
      image: true,
      label: widget.label,
      child: url.isEmpty
          ? placeholder
          : CachedNetworkImage(
              key: ValueKey('$url#$_ulang'),
              imageUrl: url,
              // Header gambar persis Kotlin (UA browser + Accept tanpa AVIF).
              httpHeaders: headerGambarKyora,
              width: width,
              height: widget.height,
              fit: widget.fit,
              fadeInDuration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : K.motion,
              // Gambar beranimasi (GIF avatar Premium, foto Google, media
              // server tanpa ekstensi) jangan di-resize: dekode ukuran
              // cache membekukan animasinya di bingkai pertama.
              memCacheWidth: mungkinBeranimasi(url)
                  ? null
                  : width == null || !width.isFinite
                  ? 900
                  : (width * 3).round().clamp(1, 1600),
              placeholder: (_, _) => placeholder,
              errorWidget: (_, _, _) {
                _jadwalkanUlang();
                return placeholder;
              },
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
    padding: const EdgeInsets.all(20),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: KyoraGlassPanel(
          radius: K.radiusKartu,
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  gradient: K.primaryBrush,
                  shape: BoxShape.circle,
                  boxShadow: K.bayanganAksen,
                ),
                child: Icon(icon, size: 26, color: Colors.white),
              ),
              const SizedBox(height: 16),
              Text(
                title,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 8),
                Text(
                  subtitle!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: K.muted, height: 1.4),
                ),
              ],
              if (onRetry != null) ...[
                const SizedBox(height: 18),
                OutlinedButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(KyoraIcons.refresh, size: 18),
                  label: Text(action),
                ),
              ],
            ],
          ),
        ),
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
      Skeleton(height: 330),
      SizedBox(height: 24),
      Skeleton(height: 26, width: 160),
      SizedBox(height: 16),
      Skeleton(height: 200),
    ],
  );
}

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
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      KyoraDimensScope.of(context).paddingLayar,
      28,
      KyoraDimensScope.of(context).paddingLayar - 8,
      14,
    ),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: K.text,
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -.2,
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 3),
                Text(
                  subtitle!,
                  style: const TextStyle(color: K.muted, fontSize: 12),
                ),
              ],
            ],
          ),
        ),
        if (onTap != null)
          KyoraClickable(
            tight: true,
            onTap: onTap,
            borderRadius: BorderRadius.circular(K.radiusPil),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: K.kartuTipis,
                borderRadius: BorderRadius.circular(K.radiusPil),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    action ?? 'Lihat semua',
                    style: const TextStyle(
                      color: K.secondaryText,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 3),
                  const Icon(
                    KyoraIcons.chevronRight,
                    size: 15,
                    color: K.secondaryText,
                  ),
                ],
              ),
            ),
          ),
      ],
    ),
  );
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

/// Badge "EP n" / "CH n" di atas poster (port `EpisodeBadge` overPoster):
/// radius 8, hitam 62%, padding 7/3, 10sp w600 ls 0.3.
class EpisodeBadge extends StatelessWidget {
  const EpisodeBadge(this.nomor, {super.key, required this.komik});
  final String nomor;
  final bool komik;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
    decoration: BoxDecoration(
      color: Colors.black.withValues(alpha: .62),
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
      ),
    ),
  );
}

bool slugKomik(String slug) =>
    slug.startsWith('mg--') ||
    slug.startsWith('mw--') ||
    slug.startsWith('mh--');

/// Kartu anime — port `AnimeCard.kt`: poster 2:3 radius 14 mengapung tanpa
/// kotak/bingkai, scrim kaki poster, badge episode + skor di dalam poster,
/// judul di bawahnya.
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
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            AspectRatio(
              aspectRatio: 2 / 3,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ColoredBox(color: K.surface),
                    Poster(anime.poster, label: judul(anime)),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          stops: [.62, 1],
                          colors: [Color(0x00000000), Color(0xB3000000)],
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
                            color: Colors.black.withValues(alpha: .68),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            spacing: 3,
                            children: [
                              const Text(
                                '★',
                                style: TextStyle(color: K.gold, fontSize: 10.5),
                              ),
                              Text(
                                formatScore(skor),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    if (rank != null)
                      Positioned(
                        left: 9,
                        top: 9,
                        child: Text(
                          '${rank!}'.padLeft(2, '0'),
                          style: TextStyle(
                            fontSize: 10,
                            color: Colors.white.withValues(alpha: .85),
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1,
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
                  // minLines = 2 di Kotlin: tinggi judul selalu 2 baris.
                  SizedBox(
                    height: 32,
                    child: Text(
                      judul(anime),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: K.text,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        height: 16 / 12.5,
                      ),
                    ),
                  ),
                  if (sub.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      sub,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: K.muted, fontSize: 10),
                    ),
                  ],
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
      color: accent ? K.action : Colors.black.withValues(alpha: .65),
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
            style: const TextStyle(
              fontSize: 10,
              color: Colors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    ),
  );
}

/// Port `KartuUpdate` Kotlin: kartu radius 22, poster penuh setinggi 174,
/// lencana episode di kiri bawah, judul dua baris di dalam kartu.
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
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: KyoraGlassPanel(
          radius: K.radiusKartu,
          padding: EdgeInsets.zero,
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
                            color: Colors.black.withValues(alpha: .65),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            slugKomik(anime.slug) ? 'Ch $ep' : 'Ep $ep',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(11, 9, 11, 9),
                  child: Text(
                    judul(anime),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: K.text,
                      fontSize: 12,
                      height: 15.5 / 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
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
    // Lebar 130: poster 2:3 = 195, judul 2 baris + subjudul di bawahnya.
    height: berkartu ? 232 : 259,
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

/// Satu baris kartu anime horizontal — port `AnimeListRow` di `AnimeCard.kt`.
/// Dipakai oleh seksi Selesai di Beranda dan daftar hasil di Pencarian supaya
/// judul utuh tidak terpotong seperti pada grid sempit.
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
    // Kotlin: totalEpisodes ?: badge episode, lalu suffix " Eps".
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
    const kecil = TextStyle(color: K.muted, fontSize: 12);

    final isi = Padding(
      padding: const EdgeInsets.fromLTRB(12, 5, 12, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 5,
        children: [
          if (eps != null || status.isNotEmpty || tanggal.isNotEmpty)
            Row(
              spacing: 5,
              children: [
                if (eps != null) _InfoChip(eps),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: status.isEmpty
                        ? const SizedBox.shrink()
                        : _InfoChip(status),
                  ),
                ),
                if (tanggal.isNotEmpty) _InfoChip(tanggal),
              ],
            ),
          Text(
            judul(anime),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: K.text,
              fontSize: 16,
              fontWeight: FontWeight.w700,
              height: 21 / 16,
            ),
          ),
          if (anime.genres.isNotEmpty)
            Row(
              spacing: 6,
              children: [
                for (final g in anime.genres.take(2))
                  Flexible(child: _InfoChip(g, netral: true)),
              ],
            ),
          if (studio.isNotEmpty || skor.isNotEmpty)
            Row(
              children: [
                if (studio.isNotEmpty)
                  Flexible(
                    child: Text(
                      studio,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: kecil,
                    ),
                  ),
                if (studio.isNotEmpty && skor.isNotEmpty)
                  const Text('  •  ', style: kecil),
                if (skor.isNotEmpty) ...[
                  const Icon(KyoraIcons.star, size: 13, color: K.gold),
                  const SizedBox(width: 3),
                  Text(
                    formatScore(skor),
                    style: const TextStyle(
                      color: K.text,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          if (sinopsis.isNotEmpty)
            Text(
              sinopsis,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: kecil.copyWith(height: 16 / 12),
            ),
        ],
      ),
    );

    return KyoraGlassPanel(
      radius: K.radiusListCard,
      padding: EdgeInsets.zero,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(K.radiusListCard),
          child: Stack(
            children: [
              Padding(
                padding: const EdgeInsets.only(left: 116),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: 176,
                    minWidth: double.infinity,
                  ),
                  child: isi,
                ),
              ),
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: 116,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Poster(anime.poster, width: 116, label: judul(anime)),
                    if (index != null)
                      Positioned(
                        left: 0,
                        top: 0,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.58),
                            borderRadius: const BorderRadius.only(
                              bottomRight: Radius.circular(12),
                            ),
                          ),
                          child: Text(
                            '${index! + 1}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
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

class _InfoChip extends StatelessWidget {
  const _InfoChip(this.teks, {this.netral = false});
  final String teks;
  final bool netral;

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.symmetric(horizontal: netral ? 8 : 6.5, vertical: 2.5),
    decoration: BoxDecoration(
      color: K.tagIsi,
      borderRadius: BorderRadius.circular(50),
    ),
    child: Text(
      teks,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: netral ? K.muted : K.tagTeks,
        fontSize: netral ? 10 : 9.5,
        height: 13 / (netral ? 10 : 9.5),
        fontWeight: FontWeight.w600,
      ),
    ),
  );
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
