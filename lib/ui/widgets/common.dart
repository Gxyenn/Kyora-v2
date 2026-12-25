import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../core/config.dart';
import '../../data/models.dart';
import '../theme.dart';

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
  const Brand({super.key, this.small = false});
  final bool small;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: small ? 32 : 40,
        height: small ? 32 : 40,
        decoration: BoxDecoration(
          color: K.action,
          borderRadius: BorderRadius.circular(12),
        ),
        child: CustomPaint(painter: _Mark()),
      ),
      const SizedBox(width: 10),
      Text(
        'kyora',
        style: TextStyle(
          fontSize: small ? 24 : 29,
          fontWeight: FontWeight.w800,
          letterSpacing: -1.4,
        ),
      ),
      const SizedBox(width: 8),
      Text(
        'v2',
        style: TextStyle(
          fontSize: 11,
          color: K.accent,
          fontWeight: FontWeight.w700,
        ),
      ),
    ],
  );
}

class _Mark extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = Colors.white
      ..strokeWidth = size.width * .085
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    canvas.drawLine(
      Offset(size.width * .32, size.height * .25),
      Offset(size.width * .32, size.height * .75),
      p,
    );
    canvas.drawLine(
      Offset(size.width * .65, size.height * .26),
      Offset(size.width * .34, size.height * .5),
      p,
    );
    canvas.drawLine(
      Offset(size.width * .37, size.height * .48),
      Offset(size.width * .68, size.height * .75),
      p,
    );
  }

  @override
  bool shouldRepaint(_Mark oldDelegate) => false;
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
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleLarge),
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
                  if (anime.episode.isNotEmpty)
                    Positioned(
                      left: 8,
                      bottom: 8,
                      child: Tag('Ep ${anime.episode}'),
                    ),
                  if (anime.score.isNotEmpty)
                    Positioned(
                      right: 8,
                      top: 8,
                      child: Tag(
                        'Skor ${anime.score}',
                        icon: Icons.star_rounded,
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
                fontWeight: FontWeight.w700,
                fontSize: 13,
                height: 1.45,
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
  const Tag(this.text, {super.key, this.accent = false, this.icon});
  final String text;
  final bool accent;
  final IconData? icon;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
    decoration: BoxDecoration(
      color: accent ? K.action : Colors.black.withValues(alpha: .72),
      borderRadius: BorderRadius.circular(50),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 11, color: Colors.white),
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
      const SliverToBoxAdapter(child: SizedBox(height: 24)),
    ],
  );
}
