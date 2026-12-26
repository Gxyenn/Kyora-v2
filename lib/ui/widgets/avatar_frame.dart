import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../kyora_icons.dart';
import '../theme.dart';
import 'common.dart';
import 'verified_badge.dart';

class AvatarFrameStyle {
  const AvatarFrameStyle(this.id, this.name, this.colors);
  final String id, name;
  final List<Color> colors;
  bool get premium => id.startsWith('dev_');
}

const List<AvatarFrameStyle> avatarFrames = [
  AvatarFrameStyle('ring', 'Royal', [
    Color(0xFF60A5FA),
    Color(0xFF2563EB),
    Color(0xFFA5B4FC),
  ]),
  AvatarFrameStyle('glow', 'Plasma', [
    Color(0xFF22D3EE),
    Color(0xFF818CF8),
    Color(0xFFE879F9),
  ]),
  AvatarFrameStyle('aurora', 'Aurora', [
    Color(0xFF22D3EE),
    Color(0xFFA78BFA),
    Color(0xFF34D399),
  ]),
  AvatarFrameStyle('neon', 'Neon', [
    Color(0xFFF472B6),
    Color(0xFF22D3EE),
    Color(0xFFA3E635),
  ]),
  AvatarFrameStyle('emas', 'Mahkota', [
    Color(0xFFFDE68A),
    Color(0xFFF59E0B),
    Color(0xFFB45309),
  ]),
  AvatarFrameStyle('es', 'Kristal Es', [
    Color(0xFFE0F2FE),
    Color(0xFF38BDF8),
    Color(0xFF6366F1),
  ]),
  AvatarFrameStyle('sakura', 'Sakura', [
    Color(0xFFFBCFE8),
    Color(0xFFF472B6),
    Color(0xFFFDA4AF),
  ]),
  AvatarFrameStyle('nyala', 'Api', [
    Color(0xFFFDE047),
    Color(0xFFF97316),
    Color(0xFFDC2626),
  ]),
  AvatarFrameStyle('kilau', 'Bintang', [
    Color(0xFFFEF9C3),
    Color(0xFFC4B5FD),
    Color(0xFF60A5FA),
  ]),
  AvatarFrameStyle('orbit', 'Galaksi', [
    Color(0xFF818CF8),
    Color(0xFF312E81),
    Color(0xFF22D3EE),
  ]),
  AvatarFrameStyle('gradien', 'Pelangi', [
    Color(0xFFF87171),
    Color(0xFFFBBF24),
    Color(0xFF34D399),
    Color(0xFF38BDF8),
    Color(0xFFA78BFA),
  ]),
  AvatarFrameStyle('denyut', 'Pulsar', [
    Color(0xFF2DD4BF),
    Color(0xFF34D399),
    Color(0xFFBEF264),
  ]),
  AvatarFrameStyle('segmen', 'Cyber', [
    Color(0xFF38BDF8),
    Color(0xFF6366F1),
    Color(0xFF22D3EE),
  ]),
  AvatarFrameStyle('perak', 'Permata', [
    Color(0xFFF8FAFC),
    Color(0xFF94A3B8),
    Color(0xFF67E8F9),
  ]),
  AvatarFrameStyle('malaikat', 'Malaikat', [
    Color(0xFFFFFFFF),
    Color(0xFFBAE6FD),
    Color(0xFFFDE68A),
  ]),
  AvatarFrameStyle('iblis', 'Iblis', [
    Color(0xFFF87171),
    Color(0xFF991B1B),
    Color(0xFFF97316),
  ]),
  AvatarFrameStyle('naga', 'Naga', [
    Color(0xFFFCA5A5),
    Color(0xFFDC2626),
    Color(0xFFFBBF24),
  ]),
  AvatarFrameStyle('kucing', 'Kucing', [
    Color(0xFFFDA4AF),
    Color(0xFFC084FC),
    Color(0xFFF9A8D4),
  ]),
  AvatarFrameStyle('cinta', 'Cinta', [
    Color(0xFFFB7185),
    Color(0xFFE11D48),
    Color(0xFFF9A8D4),
  ]),
  AvatarFrameStyle('daun', 'Laurel', [
    Color(0xFFBBF7D0),
    Color(0xFF22C55E),
    Color(0xFFFDE047),
  ]),
  AvatarFrameStyle('petir', 'Petir', [
    Color(0xFFFEF08A),
    Color(0xFF38BDF8),
    Color(0xFF4F46E5),
  ]),
  AvatarFrameStyle('samudra', 'Samudra', [
    Color(0xFFA5F3FC),
    Color(0xFF0EA5E9),
    Color(0xFF1D4ED8),
  ]),
  AvatarFrameStyle('kaisar', 'Kaisar', [
    Color(0xFFFEF3C7),
    Color(0xFFFBBF24),
    Color(0xFF7C3AED),
  ]),
  AvatarFrameStyle('void', 'Void', [
    Color(0xFFC084FC),
    Color(0xFF4C1D95),
    Color(0xFFF472B6),
  ]),
  AvatarFrameStyle('dev_singgasana', 'Singgasana', [
    Color(0xFFFFF7D6),
    Color(0xFFFFC53D),
    Color(0xFFB7791F),
  ]),
  AvatarFrameStyle('dev_dewanaga', 'Dewa Naga', [
    Color(0xFFFFE08A),
    Color(0xFFFF5A36),
    Color(0xFF7F1D1D),
  ]),
  AvatarFrameStyle('dev_semesta', 'Semesta', [
    Color(0xFFBAE6FD),
    Color(0xFF818CF8),
    Color(0xFFC026D3),
  ]),
];

AvatarFrameStyle? frameById(String? raw) {
  final first = (raw ?? '')
      .toLowerCase()
      .split(',')
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .firstOrNull;
  if (first == null) return null;
  for (final f in avatarFrames) {
    if (f.id == first) return f;
  }
  return null;
}

/// Avatar bulat dengan cincin bingkai bergradien (port ringkas `BingkaiAvatar`).
class FramedAvatar extends StatelessWidget {
  const FramedAvatar({
    super.key,
    required this.url,
    required this.size,
    this.frameId = '',
    this.badgeColor,
  });
  final String url;
  final double size;
  final String frameId;
  final Color? badgeColor;

  @override
  Widget build(BuildContext context) {
    final style = frameById(frameId);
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
                  color: badgeColor ?? K.accent,
                  size: size * 0.48,
                ),
              )
            : Poster(url, width: size, height: size, label: 'Foto profil'),
      ),
    );
    if (style == null) return avatar;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: CustomPaint(painter: _RingPainter(style.colors)),
          ),
          avatar,
          Positioned(
            top: -size * 0.03,
            child: Icon(
              Icons.workspace_premium_rounded,
              size: size * 0.24,
              color: style.colors.first,
            ),
          ),
        ],
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.colors);
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2 - 2;
    final rect = Rect.fromCircle(center: center, radius: radius);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(3, size.shortestSide * 0.075)
      ..shader = SweepGradient(
        colors: [...colors, colors.first],
      ).createShader(rect);
    canvas.drawCircle(center, radius, paint);
    final glow = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.5, size.shortestSide * 0.025)
      ..color = colors.first.withValues(alpha: .55)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
    canvas.drawCircle(center, radius + 2, glow);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.colors != colors;
}

class TagStyle {
  const TagStyle(this.code, this.name, this.color);
  final String code, name;
  final Color color;
}

const List<TagStyle> tagStyles = [
  TagStyle('violet.pita.star.klasik.bawaan', 'Violet Pita', Color(0xFF8B5CF6)),
  TagStyle(
    'azure.kapsul.verified.klasik.bawaan',
    'Azure Kapsul',
    Color(0xFF3B82F6),
  ),
  TagStyle(
    'emerald.lancip.verified.klasik.bawaan',
    'Emerald Lancip',
    Color(0xFF10B981),
  ),
  TagStyle('amber.pita.mahkota.emas.bawaan', 'Amber Emas', Color(0xFFF59E0B)),
  TagStyle('crimson.pita.api.lava.bawaan', 'Crimson Lava', Color(0xFFEF4444)),
  TagStyle('cyan.kapsul.petir.aurora.bawaan', 'Cyan Aurora', Color(0xFF22D3EE)),
  TagStyle('pink.kapsul.hati.sakura.bawaan', 'Pink Sakura', Color(0xFFEC4899)),
  TagStyle('slate.lurus.kode.klasik.bawaan', 'Kelabu Kotak', Color(0xFF94A3B8)),
];

Color _tagColor(String? code) {
  final id = (code ?? '').split('.').first.trim().toLowerCase();
  for (final s in tagStyles) {
    if (s.code.split('.').first == id) return s.color;
  }
  return K.admin;
}

/// Pita label role (DEVELOPER/ADMIN) mengikuti kode gaya dari server.
class RoleTag extends StatelessWidget {
  const RoleTag({super.key, required this.label, this.styleCode = ''});
  final String label, styleCode;

  @override
  Widget build(BuildContext context) {
    // PREMIUM cukup ditandai centang biru, tanpa pita.
    if (adalahTagPremium(label)) return const SizedBox.shrink();
    final color = _tagColor(styleCode);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .18),
        borderRadius: BorderRadius.circular(50),
      ),
      child: Text(
        label.toUpperCase(),
        style: TextStyle(
          color: color,
          fontSize: 9.5,
          fontWeight: FontWeight.w900,
          letterSpacing: .5,
        ),
      ),
    );
  }
}
