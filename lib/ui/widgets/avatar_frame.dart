import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/lencana_pengguna.dart';
import '../../data/media_upload.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import 'common.dart';
import 'tag_user.dart';
import 'verified_badge.dart';

part 'avatar_frame_gacha.dart';
part 'avatar_frame_legendaris.dart';
part 'avatar_frame_mythic.dart';
part 'avatar_frame_painter.dart';

class AvatarFrameStyle {
  const AvatarFrameStyle(
    this.id,
    this.name,
    this.colors, {
    this.wing = '',
    this.top = '',
    this.particle = 'kerlip',
    this.ring = '',
  });
  final String id, name, wing, top, particle, ring;
  final List<Color> colors;
  bool get premium => id.startsWith('dev_');
}

const List<AvatarFrameStyle> avatarFrames = [
  AvatarFrameStyle(
    'ring',
    'Royal',
    [Color(0xFF60A5FA), Color(0xFF2563EB), Color(0xFFA5B4FC)],
    top: 'mahkota',
    ring: 'ganda',
  ),
  AvatarFrameStyle(
    'glow',
    'Plasma',
    [Color(0xFF22D3EE), Color(0xFF818CF8), Color(0xFFE879F9)],
    particle: 'komet',
    ring: 'gelombang',
  ),
  AvatarFrameStyle('aurora', 'Aurora', [
    Color(0xFF22D3EE),
    Color(0xFFA78BFA),
    Color(0xFF34D399),
  ], wing: 'bulu'),
  AvatarFrameStyle(
    'neon',
    'Neon',
    [Color(0xFFF472B6), Color(0xFF22D3EE), Color(0xFFA3E635)],
    particle: 'komet',
    ring: 'segmen',
  ),
  AvatarFrameStyle(
    'emas',
    'Mahkota',
    [Color(0xFFFDE68A), Color(0xFFF59E0B), Color(0xFFB45309)],
    top: 'mahkota',
    ring: 'laurel',
  ),
  AvatarFrameStyle(
    'es',
    'Kristal Es',
    [Color(0xFFE0F2FE), Color(0xFF38BDF8), Color(0xFF6366F1)],
    wing: 'bilah',
    particle: 'kristal',
    ring: 'duri',
  ),
  AvatarFrameStyle(
    'sakura',
    'Sakura',
    [Color(0xFFFBCFE8), Color(0xFFF472B6), Color(0xFFFDA4AF)],
    particle: 'kelopak',
    ring: 'bunga',
  ),
  AvatarFrameStyle(
    'nyala',
    'Api',
    [Color(0xFFFDE047), Color(0xFFF97316), Color(0xFFDC2626)],
    wing: 'bilah',
    particle: 'bara',
    ring: 'api',
  ),
  AvatarFrameStyle('kilau', 'Bintang', [
    Color(0xFFFEF9C3),
    Color(0xFFC4B5FD),
    Color(0xFF60A5FA),
  ], top: 'halo'),
  AvatarFrameStyle(
    'orbit',
    'Galaksi',
    [Color(0xFF818CF8), Color(0xFF312E81), Color(0xFF22D3EE)],
    particle: 'komet',
    ring: 'ganda',
  ),
  AvatarFrameStyle('gradien', 'Pelangi', [
    Color(0xFFF87171),
    Color(0xFFFBBF24),
    Color(0xFF34D399),
    Color(0xFF38BDF8),
    Color(0xFFA78BFA),
  ], ring: 'segmen'),
  AvatarFrameStyle(
    'denyut',
    'Pulsar',
    [Color(0xFF2DD4BF), Color(0xFF34D399), Color(0xFFBEF264)],
    particle: 'komet',
    ring: 'gelombang',
  ),
  AvatarFrameStyle(
    'segmen',
    'Cyber',
    [Color(0xFF38BDF8), Color(0xFF6366F1), Color(0xFF22D3EE)],
    wing: 'bilah',
    ring: 'segmen',
  ),
  AvatarFrameStyle(
    'perak',
    'Permata',
    [Color(0xFFF8FAFC), Color(0xFF94A3B8), Color(0xFF67E8F9)],
    top: 'mahkota',
    particle: 'kristal',
    ring: 'duri',
  ),
  AvatarFrameStyle(
    'malaikat',
    'Malaikat',
    [Color(0xFFFFFFFF), Color(0xFFBAE6FD), Color(0xFFFDE68A)],
    wing: 'bulu',
    top: 'halo',
  ),
  AvatarFrameStyle(
    'iblis',
    'Iblis',
    [Color(0xFFF87171), Color(0xFF991B1B), Color(0xFFF97316)],
    wing: 'naga',
    top: 'tanduk',
    particle: 'bara',
  ),
  AvatarFrameStyle(
    'naga',
    'Naga',
    [Color(0xFFFCA5A5), Color(0xFFDC2626), Color(0xFFFBBF24)],
    wing: 'naga',
    top: 'tanduk',
    particle: 'bara',
    ring: 'duri',
  ),
  AvatarFrameStyle(
    'kucing',
    'Kucing',
    [Color(0xFFFDA4AF), Color(0xFFC084FC), Color(0xFFF9A8D4)],
    top: 'kucing',
    particle: 'hati',
  ),
  AvatarFrameStyle(
    'cinta',
    'Cinta',
    [Color(0xFFFB7185), Color(0xFFE11D48), Color(0xFFF9A8D4)],
    wing: 'bulu',
    particle: 'hati',
  ),
  AvatarFrameStyle(
    'daun',
    'Laurel',
    [Color(0xFFBBF7D0), Color(0xFF22C55E), Color(0xFFFDE047)],
    particle: 'daun',
    ring: 'laurel',
  ),
  AvatarFrameStyle(
    'petir',
    'Petir',
    [Color(0xFFFEF08A), Color(0xFF38BDF8), Color(0xFF4F46E5)],
    wing: 'bilah',
    particle: 'petir',
  ),
  AvatarFrameStyle(
    'samudra',
    'Samudra',
    [Color(0xFFA5F3FC), Color(0xFF0EA5E9), Color(0xFF1D4ED8)],
    particle: 'gelembung',
    ring: 'gelombang',
  ),
  AvatarFrameStyle(
    'kaisar',
    'Kaisar',
    [Color(0xFFFEF3C7), Color(0xFFFBBF24), Color(0xFF7C3AED)],
    wing: 'bulu',
    top: 'mahkota',
    ring: 'laurel',
  ),
  AvatarFrameStyle(
    'void',
    'Void',
    [Color(0xFFC084FC), Color(0xFF4C1D95), Color(0xFFF472B6)],
    wing: 'bilah',
    particle: 'bara',
    ring: 'duri',
  ),
  AvatarFrameStyle(
    'dev_singgasana',
    'Singgasana',
    [Color(0xFFFFF7D6), Color(0xFFFFC53D), Color(0xFFB7791F)],
    wing: 'bulu',
    top: 'mahkota',
    particle: 'kristal',
    ring: 'laurel',
  ),
  AvatarFrameStyle(
    'dev_dewanaga',
    'Dewa Naga',
    [Color(0xFFFFE08A), Color(0xFFFF5A36), Color(0xFF7F1D1D)],
    wing: 'naga',
    top: 'tanduk',
    particle: 'bara',
    ring: 'api',
  ),
  AvatarFrameStyle(
    'dev_semesta',
    'Semesta',
    [Color(0xFFBAE6FD), Color(0xFF818CF8), Color(0xFFC026D3)],
    wing: 'bilah',
    top: 'halo',
    particle: 'komet',
    ring: 'ganda',
  ),
];

/// Kode tersimpan bisa berisi beberapa token: `id,nowing,w=RRGGBB-...`.
AvatarFrameStyle? frameById(String? raw) {
  for (final token in (raw ?? '').toLowerCase().split(',')) {
    final id = token.trim();
    for (final f in avatarFrames.followedBy(gachaFrames)) {
      if (f.id == id) return f;
    }
  }
  return null;
}

/// Warna kustom hanya berlaku untuk border Imortal.
List<Color> _frameColors(AvatarFrameStyle style, String raw) {
  if (style.id != 'gi001') return style.colors;
  for (final token in raw.toLowerCase().split(',')) {
    final t = token.trim();
    if (!t.startsWith('w=')) continue;
    final hex = t.substring(2).split('-');
    final values = [
      for (final h in hex)
        if (h.length == 6) int.tryParse(h, radix: 16),
    ];
    if (hex.length == 4 && values.length == 4 && !values.contains(null)) {
      return [for (final v in values) Color(0xFF000000 | v!)];
    }
  }
  return style.colors;
}

/// Warna cincin bingkai untuk foto notifikasi (cermin `FotoNotif` Kotlin).
/// `null` bila kode bingkai tidak dikenal/kosong.
List<Color>? warnaBingkaiNotif(String raw) {
  final style = frameById(raw);
  if (style == null) return null;
  return _frameColors(style, raw);
}

/// Avatar bulat dengan bingkai beranimasi (port ringkas `BingkaiAvatar`).
/// Ornamen sengaja keluar dari kotak, jadi jangan dibungkus widget pemotong.
///
/// Foto GIF (unggahan Premium) selalu bergerak. Foto Google bisa berupa
/// GIF: hanya bergerak bila pemiliknya Premium/admin/Developer
/// (`bolehGifAvatar` Kotlin) — tentukan lewat [bolehGif], atau [userId]
/// pemiliknya (diri sendiri mengikuti `premiumAccess`, pengguna lain
/// mengikuti catatan server). Tanpa keduanya, foto Google ditampilkan
/// statis (bingkai pertama), persis Kotlin.
class FramedAvatar extends StatefulWidget {
  const FramedAvatar({
    super.key,
    required this.url,
    required this.size,
    this.frameId = '',
    this.badgeColor,
    this.userId = '',
    this.bolehGif,
    this.bytes,
  });
  final String url;

  /// Foto lokal yang belum diunggah (pratinjau Edit Profil); menang atas
  /// [url] bila terisi.
  final Uint8List? bytes;
  final double size;
  final String frameId;
  final Color? badgeColor;

  /// Id pemilik foto, untuk gating GIF Google.
  final String userId;

  /// Paksa boleh/tidak GIF bergerak; `null` = tentukan dari [userId].
  final bool? bolehGif;

  @override
  State<FramedAvatar> createState() => _FramedAvatarState();
}

class _FramedAvatarState extends State<FramedAvatar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _clock = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 8),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(FramedAvatar old) {
    super.didUpdateWidget(old);
    _sync();
  }

  /// Bingkai beranimasi di semua ukuran (Kotlin tidak pernah mematikannya
  /// untuk daftar); hanya diam bila animasi sistem dimatikan.
  void _sync() {
    final move =
        frameById(widget.frameId) != null &&
        !MediaQuery.disableAnimationsOf(context);
    if (!move) {
      _clock.stop();
    } else if (!_clock.isAnimating) {
      _clock.repeat();
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  String _urlTampil(BuildContext context) {
    final url = widget.url;
    if (url.isEmpty || !urlGoogle(url)) return url;
    final boleh = widget.bolehGif;
    if (boleh != null) return boleh ? url : urlAvatarStatis(url);
    if (widget.userId.isEmpty) return urlAvatarStatis(url);
    // Diri sendiri: hak Premium saat ini yang menentukan.
    AppState? app;
    try {
      app = context.read<AppState>();
    } catch (_) {
      app = null; // Di luar pohon app (pratinjau/test): pakai catatan server.
    }
    if (app?.user?.id == widget.userId) {
      return app!.premiumAccess ? url : urlAvatarStatis(url);
    }
    return aksesGifAvatar.value[widget.userId] == true
        ? url
        : urlAvatarStatis(url);
  }

  @override
  Widget build(BuildContext context) {
    // Foto Google pengguna lain: ikut berubah saat catatan hak GIF tiba.
    if (widget.bolehGif == null &&
        widget.userId.isNotEmpty &&
        urlGoogle(widget.url)) {
      return ValueListenableBuilder(
        valueListenable: aksesGifAvatar,
        builder: (context, _, _) => _isi(context),
      );
    }
    return _isi(context);
  }

  Widget _isi(BuildContext context) {
    final size = widget.size;
    final style = frameById(widget.frameId);
    final url = _urlTampil(context);
    final pad = style == null ? 0.0 : size * 0.09;
    final avatar = ClipOval(
      child: SizedBox(
        width: size - pad * 2,
        height: size - pad * 2,
        child: widget.bytes != null
            ? Image.memory(
                widget.bytes!,
                fit: BoxFit.cover,
                gaplessPlayback: true,
              )
            : url.isEmpty
            ? ColoredBox(
                color: K.permukaanTinggi,
                child: Icon(
                  KyoraIcons.person,
                  color: widget.badgeColor ?? K.accent,
                  size: size * 0.48,
                ),
              )
            : Poster(url, width: size, height: size, label: 'Foto profil'),
      ),
    );
    if (style == null) {
      // Tanpa bingkai gacha pun avatar tetap berlapis gaya foto:
      // cincin gradasi ungu elektrik + pendar lembut (ukuran total sama).
      final cincin = (size * 0.035).clamp(1.5, 4.5);
      return SizedBox(
        width: size,
        height: size,
        child: Container(
          padding: EdgeInsets.all(cincin),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color.lerp(K.accent, Colors.white, 0.35)!,
                K.action,
                K.gold,
              ],
            ),
            boxShadow: size >= 64
                ? [
                    BoxShadow(
                      color: K.accent.withValues(alpha: 0.38),
                      blurRadius: size * 0.22,
                      offset: Offset(0, size * 0.06),
                    ),
                  ]
                : null,
          ),
          child: ClipOval(child: avatar),
        ),
      );
    }
    final colors = _frameColors(style, widget.frameId);
    final noWing = widget.frameId.toLowerCase().split(',').contains('nowing');
    return SizedBox(
      width: size,
      height: size,
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _FullPainter(
            style,
            colors,
            pad,
            _clock,
            !noWing,
            MediaQuery.devicePixelRatioOf(context),
          ),
          child: Center(child: avatar),
        ),
      ),
    );
  }
}

/// Semua lapisan digambar di belakang foto, seperti di Kotlin.
class _FullPainter extends CustomPainter {
  _FullPainter(
    this.style,
    this.colors,
    this.pad,
    this.clock,
    this.wings,
    this.dpr,
  ) : super(repaint: clock);
  final AvatarFrameStyle style;
  final List<Color> colors;
  final double pad, dpr;
  final Animation<double> clock;
  final bool wings;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2 - pad;
    // Avatar diam memakai pose yang sama dengan Kotlin.
    final t = clock.isAnimating ? clock.value : 0.06;
    // Halo pendar di belakang sayap/ornamen (hanya avatar cukup besar).
    if (r >= 34) {
      final halo = Rect.fromCircle(center: c, radius: r * 1.45);
      canvas.drawCircle(
        c,
        r * 1.45,
        Paint()
          ..shader = RadialGradient(
            colors: [
              colors.first.withValues(alpha: 0.30),
              colors.last.withValues(alpha: 0.10),
              Colors.transparent,
            ],
            stops: const [0, 0.55, 1],
          ).createShader(halo),
      );
    }
    if (RegExp(r'^kl0(0[1-9]|10)$').hasMatch(style.id)) {
      _paintLegendaris(canvas, c, r, t, int.parse(style.id.substring(2)) - 1);
    } else if (RegExp(r'^mh0(0[1-9]|1[0-9]|20)$').hasMatch(style.id)) {
      final idx = int.parse(style.id.substring(2));
      _paintMythic(
        canvas,
        c,
        r,
        t,
        (idx >= 11 ? idx - 11 : idx - 1).clamp(0, 9),
        dpr,
      );
    } else {
      _Pelukis(canvas, style, colors, c, r, t, wings).gambar();
    }
  }

  @override
  bool shouldRepaint(_FullPainter old) =>
      old.style != style ||
      old.pad != pad ||
      old.wings != wings ||
      old.dpr != dpr;
}

/// Pita label role (DEVELOPER/ADMIN) mengikuti kode gaya dari server.
/// Render penuh (warna/bentuk/ikon/tema) ada di `tag_user.dart`.
class RoleTag extends StatelessWidget {
  const RoleTag({
    super.key,
    required this.label,
    this.styleCode = '',
    this.fontSize = 9.5,
  });
  final String label, styleCode;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    // PREMIUM cukup ditandai centang biru, tanpa pita.
    if (adalahTagPremium(label) || label.trim().isEmpty) {
      return const SizedBox.shrink();
    }
    return TagUserBanner.dariKode(
      styleCode,
      teks: label.trim().toUpperCase(),
      fontSize: fontSize,
    );
  }
}
