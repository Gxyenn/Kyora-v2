import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../core/config.dart';
import '../../data/models.dart';
import '../theme.dart';
import 'kyora_logo.dart';

export 'kyora_logo.dart';

void message(BuildContext context, Object error) {
  ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(friendlyError(error))));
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
      color: K.elevated,
      width: width,
      height: height,
      child: const Center(
        child: Icon(Icons.movie_outlined, color: K.muted, size: 32),
      ),
    );
    return Semantics(
      image: true,
      label: label,
      child: url.isEmpty
          ? placeholder
          : CachedNetworkImage(
              imageUrl: url,
              width: width,
              height: height,
              fit: fit,
              fadeInDuration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : K.motion,
              memCacheWidth: width == null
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
    this.icon = Icons.wifi_off_rounded,
    this.onRetry,
    this.action = 'Coba lagi',
  });
  final String title, action;
  final String? subtitle;
  final IconData icon;
  final VoidCallback? onRetry;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(28),
    child: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 42, color: K.accent),
          const SizedBox(height: 18),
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
              style: const TextStyle(color: K.muted),
            ),
          ],
          if (onRetry != null) ...[
            const SizedBox(height: 20),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: Text(action),
            ),
          ],
        ],
      ),
    ),
  );
}

class Skeleton extends StatelessWidget {
  const Skeleton({super.key, this.height = 180, this.width});
  final double height;
  final double? width;
  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Sedang memuat',
    child: Container(
      height: height,
      width: width,
      decoration: BoxDecoration(
        color: K.surface,
        borderRadius: BorderRadius.circular(K.radius),
      ),
    ),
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
        Container(
          width: 4,
          height: 18,
          decoration: BoxDecoration(
            gradient: K.primaryBrush,
            borderRadius: BorderRadius.circular(50),
          ),
        ),
        const SizedBox(width: 10),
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
          TextButton(onPressed: onTap, child: Text(action ?? 'Lihat semua')),
      ],
    ),
  );
}

class AnimeTile extends StatelessWidget {
  const AnimeTile(this.anime, {super.key, required this.onTap, this.rank});
  final Anime anime;
  final VoidCallback onTap;
  final int? rank;
  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label:
        '${anime.title}${anime.episode.isEmpty ? '' : ', episode ${anime.episode}'}',
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Poster(anime.poster, label: anime.title),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: [0.62, 1],
                        colors: [Colors.transparent, Color(0xB3000000)],
                      ),
                    ),
                  ),
                  if (anime.episode.isNotEmpty)
                    Positioned(
                      left: 8,
                      bottom: 8,
                      child: Tag(
                        anime.episode.toLowerCase().contains('ep')
                            ? anime.episode
                            : 'EP ${anime.episode}',
                      ),
                    ),
                  if (anime.score.isNotEmpty)
                    Positioned(
                      right: 8,
                      top: 8,
                      child: Tag(
                        anime.score,
                        icon: Icons.star_rounded,
                        iconColor: K.gold,
                      ),
                    ),
                  if (rank != null)
                    Positioned(
                      left: 9,
                      top: 6,
                      child: Text(
                        '${rank!}'.padLeft(2, '0'),
                        style: const TextStyle(
                          fontSize: 28,
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          shadows: [Shadow(blurRadius: 8, color: Colors.black)],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 10, right: 3),
            child: Text(
              anime.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: K.text,
                fontWeight: FontWeight.w600,
                fontSize: 12.5,
                height: 1.28,
              ),
            ),
          ),
          const SizedBox(height: 3),
          Text(
            anime.type.isEmpty ? 'Anime' : anime.type,
            style: const TextStyle(color: K.muted, fontSize: 11),
          ),
        ],
      ),
    ),
  );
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

class AnimeRail extends StatelessWidget {
  const AnimeRail(
    this.items, {
    super.key,
    required this.onOpen,
    this.ranked = false,
  });
  final List<Anime> items;
  final ValueChanged<Anime> onOpen;
  final bool ranked;
  @override
  Widget build(BuildContext context) => SizedBox(
    height: 268,
    child: ListView.separated(
      padding: EdgeInsets.symmetric(
        horizontal: KyoraDimensScope.of(context).paddingLayar,
      ),
      scrollDirection: Axis.horizontal,
      itemCount: items.length,
      separatorBuilder: (_, _) => const SizedBox(width: 14),
      itemBuilder: (_, i) => SizedBox(
        width: 142,
        child: AnimeTile(
          items[i],
          onTap: () => onOpen(items[i]),
          rank: ranked ? i + 1 : null,
        ),
      ),
    ),
  );
}

class AnimeGrid extends StatelessWidget {
  const AnimeGrid(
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
  Widget build(BuildContext context) => CustomScrollView(
    controller: controller,
    slivers: [
      if (header != null) SliverToBoxAdapter(child: header),
      SliverPadding(
        padding: const EdgeInsets.all(24),
        sliver: SliverLayoutBuilder(
          builder: (context, constraints) => SliverGrid(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: (constraints.crossAxisExtent / 166).floor().clamp(
                2,
                6,
              ),
              mainAxisSpacing: 24,
              crossAxisSpacing: 14,
              childAspectRatio: .55,
            ),
            delegate: SliverChildBuilderDelegate(
              (context, i) =>
                  AnimeTile(items[i], onTap: () => onOpen(items[i])),
              childCount: items.length,
            ),
          ),
        ),
      ),
      if (footer != null) SliverToBoxAdapter(child: footer),
      SliverToBoxAdapter(
        child: SizedBox(height: 24 + MediaQuery.paddingOf(context).bottom),
      ),
    ],
  );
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

  String? _labelEpisode(String raw) {
    final t = raw.trim();
    if (t.isEmpty) return null;
    if (t.toLowerCase().contains('ep')) return t;
    return '$t Eps';
  }

  @override
  Widget build(BuildContext context) {
    final eps = _labelEpisode(anime.episode);
    final status = anime.status.trim();
    final tipe = anime.type.trim();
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
          if (eps != null || status.isNotEmpty || tipe.isNotEmpty)
            Row(
              spacing: 5,
              children: [
                if (eps != null) _InfoChip(eps),
                if (status.isNotEmpty) Flexible(child: _InfoChip(status)),
                const Spacer(),
                if (tipe.isNotEmpty) _InfoChip(tipe),
              ],
            ),
          Text(
            anime.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: K.text,
              fontSize: 17,
              fontWeight: FontWeight.w700,
              height: 21 / 17,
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
                  const Icon(Icons.star_rounded, size: 13, color: K.gold),
                  const SizedBox(width: 3),
                  Text(
                    skor,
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
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: kecil.copyWith(height: 16 / 12),
            ),
        ],
      ),
    );

    return Material(
      color: const Color(0x0DFFFFFF),
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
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
                  Poster(anime.poster, width: 116, label: anime.title),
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
    );
  }
}

class _InfoChip extends StatelessWidget {
  const _InfoChip(this.teks, {this.netral = false});
  final String teks;
  final bool netral;

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.symmetric(
      horizontal: netral ? 8 : 6.5,
      vertical: 2.5,
    ),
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
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}

class AnimeListSkeleton extends StatelessWidget {
  const AnimeListSkeleton({super.key, this.count = 5});
  final int count;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (var i = 0; i < count; i++)
        const Padding(
          padding: EdgeInsets.only(bottom: 10),
          child: Skeleton(height: 176),
        ),
    ],
  );
}
