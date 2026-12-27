import 'dart:math' as math;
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
  });
  final String url;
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
        child: url.isEmpty
            ? ColoredBox(
                color: K.elevated,
                child: Icon(
                  KyoraIcons.person,
                  color: widget.badgeColor ?? K.accent,
                  size: size * 0.48,
                ),
              )
            : Poster(url, width: size, height: size, label: 'Foto profil'),
      ),
    );
    if (style == null) return avatar;
    final colors = _frameColors(style, widget.frameId);
    final noWing = widget.frameId.toLowerCase().split(',').contains('nowing');
    return SizedBox(
      width: size,
      height: size,
      child: RepaintBoundary(
        child: CustomPaint(
          painter: style.id.startsWith('mh')
              ? _FramePainter(style, colors, _clock, wings: !noWing)
              : _FullPainter(style, colors, pad, _clock, !noWing),
          foregroundPainter: style.id.startsWith('mh')
              ? _FramePainter(style, colors, _clock, front: true)
              : null,
          child: Center(child: avatar),
        ),
      ),
    );
  }
}

/// Semua lapisan digambar di belakang foto, seperti di Kotlin.
class _FullPainter extends CustomPainter {
  _FullPainter(this.style, this.colors, this.pad, this.clock, this.wings)
    : super(repaint: clock);
  final AvatarFrameStyle style;
  final List<Color> colors;
  final double pad;
  final Animation<double> clock;
  final bool wings;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2 - pad;
    // Avatar diam memakai pose yang sama dengan Kotlin.
    final t = clock.isAnimating ? clock.value : 0.06;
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
      );
    } else {
      _Pelukis(canvas, style, colors, c, r, t, wings).gambar();
    }
  }

  @override
  bool shouldRepaint(_FullPainter old) =>
      old.style != style || old.pad != pad || old.wings != wings;
}

/// [front] = lapisan di atas foto (hiasan puncak dan partikel).
class _FramePainter extends CustomPainter {
  _FramePainter(
    this.style,
    this.colors,
    this.clock, {
    this.front = false,
    this.wings = true,
  }) : super(repaint: clock);
  final AvatarFrameStyle style;
  final List<Color> colors;
  final Animation<double> clock;
  final bool front, wings;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    Offset at(double turn, double d) =>
        c +
        Offset(math.cos(turn * 2 * math.pi), math.sin(turn * 2 * math.pi)) *
            (r * d);
    final t = clock.value;
    final a = colors[0], b = colors[1], e = colors[2];
    Paint line(Color color, double w) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = w
      ..color = color;
    if (front) {
      _top(canvas, c, r, a, b);
      _particles(canvas, r, t, a, at);
      return;
    }
    if (wings && style.wing.isNotEmpty) _wings(canvas, c, r, t, a, b, e);
    final ringPaint = line(a, r * .14)
      ..shader = SweepGradient(
        colors: [...colors, colors.first],
        transform: GradientRotation(t * 2 * math.pi),
      ).createShader(Rect.fromCircle(center: c, radius: r));
    if (style.ring == 'segmen') {
      for (var i = 0; i < 8; i++) {
        canvas.drawArc(
          Rect.fromCircle(center: c, radius: r * .9),
          (i / 8 + t) * 2 * math.pi,
          .55,
          false,
          ringPaint..strokeCap = StrokeCap.butt,
        );
      }
    } else {
      canvas.drawCircle(c, r * .9, ringPaint);
    }
    switch (style.ring) {
      case 'ganda':
        canvas.drawCircle(c, r * 1.04, line(b, r * .03));
      case 'gelombang':
        final wave = Path();
        for (var i = 0; i <= 96; i++) {
          final p = at(
            i / 96,
            1.04 + .04 * math.sin((i / 8 + t * 4) * 2 * math.pi),
          );
          i == 0 ? wave.moveTo(p.dx, p.dy) : wave.lineTo(p.dx, p.dy);
        }
        canvas.drawPath(wave, line(b, r * .03));
      case 'api' || 'duri':
        for (var i = 0; i < 16; i++) {
          final flick = style.ring == 'api'
              ? .06 * math.sin((t * 6 + i / 5) * 2 * math.pi)
              : 0.0;
          canvas.drawLine(
            at(i / 16, .96),
            at(i / 16 + (style.ring == 'api' ? .02 : 0), 1.1 + flick),
            line(i.isEven ? b : e, r * .05),
          );
        }
      case 'bunga' || 'laurel':
        for (var i = 0; i < 12; i++) {
          final turn = i / 12 + .04;
          if (style.ring == 'bunga') {
            canvas.drawCircle(at(turn, 1), r * .07, Paint()..color = b);
          } else {
            canvas.drawLine(
              at(turn, .96),
              at(turn + .03, 1.08),
              line(b, r * .07),
            );
          }
        }
    }
  }

  void _wings(
    Canvas canvas,
    Offset c,
    double r,
    double t,
    Color a,
    Color b,
    Color e,
  ) {
    final flap = math.sin(t * 4 * math.pi) * .09;
    for (final side in [-1.0, 1.0]) {
      for (var i = 0; i < 4; i++) {
        final angle = -.55 + i * .3 + flap * (1 - i * .2);
        final length = r * (1.75 - i * .18);
        final root = c + Offset(side * r * .7, r * .05);
        final tip =
            root +
            Offset(side * math.cos(angle), math.sin(angle)) * (length * .7);
        final width = r * (style.wing == 'bilah' ? .09 : .18);
        final path = Path()..moveTo(root.dx, root.dy);
        path.quadraticBezierTo(
          (root.dx + tip.dx) / 2,
          (root.dy + tip.dy) / 2 - width * 1.6,
          tip.dx,
          tip.dy,
        );
        if (style.wing == 'naga') {
          path.lineTo(tip.dx - side * r * .2, tip.dy + r * .32);
        }
        path.quadraticBezierTo(
          (root.dx + tip.dx) / 2,
          (root.dy + tip.dy) / 2 + width,
          root.dx,
          root.dy,
        );
        canvas.drawPath(
          path,
          Paint()..color = [a, b, e, b][i].withValues(alpha: .9),
        );
      }
    }
  }

  void _top(Canvas canvas, Offset c, double r, Color a, Color b) {
    Offset p(double x, double y) => c + Offset(x * r, y * r);
    void shape(List<Offset> points, Color color) => canvas.drawPath(
      Path()..addPolygon(points, true),
      Paint()..color = color,
    );
    switch (style.top) {
      case 'halo':
        canvas.drawOval(
          Rect.fromCenter(center: p(0, -1.22), width: r, height: r * .26),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = r * .08
            ..color = a,
        );
      case 'mahkota':
        shape([
          p(-.38, -.86),
          p(-.44, -1.3),
          p(-.18, -1.08),
          p(0, -1.4),
          p(.18, -1.08),
          p(.44, -1.3),
          p(.38, -.86),
        ], a);
      case 'tanduk':
        for (final s in [-1.0, 1.0]) {
          shape([p(s * .3, -.88), p(s * .82, -1.32), p(s * .62, -.68)], b);
        }
      case 'kucing':
        for (final s in [-1.0, 1.0]) {
          shape([p(s * .24, -.9), p(s * .76, -1.22), p(s * .76, -.58)], b);
          shape([p(s * .42, -.88), p(s * .66, -1.04), p(s * .66, -.74)], a);
        }
    }
  }

  void _particles(
    Canvas canvas,
    double r,
    double t,
    Color color,
    Offset Function(double, double) at,
  ) {
    final kind = style.particle;
    for (var i = 0; i < 5; i++) {
      final turn = i / 5 + t * (kind == 'komet' ? 2 : 1);
      final pulse = .5 + .5 * math.sin((t * 3 + i / 5) * 2 * math.pi);
      final p = at(turn, 1.14);
      final s = r * .05 * (.6 + pulse);
      final fill = Paint()..color = color.withValues(alpha: .45 + .55 * pulse);
      final stroke = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = r * .03
        ..color = fill.color;
      switch (kind) {
        case 'komet':
          canvas.drawLine(at(turn - .05, 1.14), p, stroke);
          canvas.drawCircle(p, s * .8, fill);
        case 'gelembung':
          canvas.drawCircle(p, s * 1.3, stroke);
        case 'petir':
          canvas.drawPoints(ui.PointMode.polygon, [
            at(turn, 1.02),
            at(turn + .03, 1.12),
            at(turn - .01, 1.16),
            p,
          ], stroke);
        case 'kelopak' || 'daun':
          canvas.drawOval(
            Rect.fromCenter(center: p, width: s * 2.6, height: s * 1.4),
            fill,
          );
        case 'hati':
          canvas.drawCircle(p + Offset(-s * .6, 0), s * .8, fill);
          canvas.drawCircle(p + Offset(s * .6, 0), s * .8, fill);
          canvas.drawPath(
            Path()..addPolygon([
              p + Offset(-s * 1.4, s * .2),
              p + Offset(s * 1.4, s * .2),
              p + Offset(0, s * 1.7),
            ], true),
            fill,
          );
        case 'bara':
          canvas.drawCircle(p, s * .9, fill);
        default:
          canvas.drawPath(
            Path()..addPolygon([
              p + Offset(0, -s * 1.8),
              p + Offset(s * .6, 0),
              p + Offset(0, s * 1.8),
              p + Offset(-s * .6, 0),
            ], true),
            fill,
          );
      }
    }
  }

  @override
  bool shouldRepaint(_FramePainter old) =>
      old.style != style || old.wings != wings || old.colors != colors;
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
