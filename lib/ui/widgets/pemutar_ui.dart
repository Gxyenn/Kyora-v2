import 'dart:async';

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../kyora_icons.dart';
import '../screens/watch_screen.dart' show formatWaktuPlayer;
import '../theme.dart';
import 'kyora_komponen.dart';
import 'efek_ketuk.dart';

/// Kontrol pemutar yang dipakai bersama oleh Watch dan nobar Kyroom.
/// Tema player hitam-putih/abu netral; satu-satunya warna adalah bar
/// progres seekbar yang mengikuti aksen tema.

class PilJudul extends StatelessWidget {
  const PilJudul({
    super.key,
    required this.teks,
    required this.onTap,
    this.ikon = KyoraIcons.arrowBack,
    this.lebarMaks = 136,
  });
  final String teks;
  final IconData ikon;
  final double lebarMaks;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: 'Kembali',
    child: Material(
      color: K.sheetSurface.withValues(alpha: .78),
      borderRadius: BorderRadius.circular(50),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: BoxConstraints(maxWidth: lebarMaks),
          padding: const EdgeInsets.fromLTRB(5, 5, 11, 5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 24,
                height: 24,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                ),
                child: Icon(ikon, color: Colors.black, size: 14),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  teks,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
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

/// Subtitle di atas video (watch + nobar). Saat kontrol player muncul,
/// subtitle naik beranimasi ke atas area seekbar/tombol bawah supaya
/// tidak tertutup kontrol; saat kontrol hilang ia turun lagi. Bar
/// bawah kedua player sama tingginya (atasnya ±46 dari bawah, di
/// portrait maupun fullscreen), jadi posisi naik 64 memberi celah
/// jelas di atasnya dan tetap di bawah tombol Lewati Intro/Outro
/// (bottom 104 saat kontrol tampil).
class SubtitlePemutar extends StatelessWidget {
  const SubtitlePemutar({
    super.key,
    required this.teks,
    this.skala = 1,
    this.gaya = 'bayangan',
  });
  final String teks;
  final double skala;
  final String gaya;

  @override
  Widget build(BuildContext context) {
    // Ukuran mengikuti lebar pemutar, lalu dikali pilihan pengguna.
    final huruf = (MediaQuery.sizeOf(context).width * .034).clamp(12.0, 19.0);
    // Posisinya tetap: tidak ikut naik saat kontrol tampil.
    return Positioned(
      left: 16,
      right: 16,
      bottom: 10,
      child: IgnorePointer(
        child: TeksSubtitle(teks, huruf: huruf * skala, gaya: gaya),
      ),
    );
  }
}

/// Pilihan gaya subtitle: (kode, nama).
const gayaSubtitle = [
  ('bayangan', 'Bayangan'),
  ('tebal', 'Tebal'),
  ('garis', 'Garis tepi'),
  ('kotak', 'Kotak'),
  ('kuning', 'Kuning'),
  ('anime', 'Anime'),
  ('neon', 'Neon'),
  ('miring', 'Miring'),
];

/// Teks subtitle, dipakai pemutar penuh, mini player, dan pratinjau.
class TeksSubtitle extends StatelessWidget {
  const TeksSubtitle(
    this.teks, {
    super.key,
    required this.huruf,
    this.gaya = 'bayangan',
    this.maksBaris,
  });
  final String teks, gaya;
  final double huruf;
  final int? maksBaris;

  /// Garis tepi dari bayangan tajam ke delapan arah.
  List<Shadow> _tepi() {
    final t = huruf * .08;
    return [
      for (final x in [-t, 0.0, t])
        for (final y in [-t, 0.0, t])
          if (x != 0 || y != 0)
            Shadow(color: Colors.black, offset: Offset(x, y)),
    ];
  }

  @override
  Widget build(BuildContext context) {
    if (teks.isEmpty) return const SizedBox.shrink();
    const lembut = [
      Shadow(color: Colors.black, blurRadius: 2),
      Shadow(color: Colors.black, blurRadius: 4),
      Shadow(color: Colors.black, offset: Offset(1, 1)),
    ];
    final tulisan = Text(
      teks,
      textAlign: TextAlign.center,
      textScaler: TextScaler.noScaling,
      maxLines: maksBaris,
      overflow: maksBaris == null ? null : TextOverflow.ellipsis,
      style: TextStyle(
        // Tanpa ini teks di luar Material (mini player) bergaris kuning.
        decoration: TextDecoration.none,
        fontFamily: 'PlusJakartaSans',
        color: gaya == 'kuning' || gaya == 'anime'
            ? const Color(0xFFFFE45C)
            : Colors.white,
        fontSize: huruf,
        fontWeight: gaya == 'tebal' || gaya == 'anime'
            ? FontWeight.w800
            : FontWeight.w600,
        fontStyle: gaya == 'miring' ? FontStyle.italic : FontStyle.normal,
        height: 1.25,
        shadows: switch (gaya) {
          'garis' || 'anime' => _tepi(),
          'neon' => const [
            Shadow(color: Color(0xFF8B5CF6), blurRadius: 4),
            Shadow(color: Color(0xFF8B5CF6), blurRadius: 10),
            Shadow(color: Colors.black, offset: Offset(1, 1)),
          ],
          _ => lembut,
        },
      ),
    );
    return Center(
      heightFactor: 1,
      child: gaya == 'kotak'
          ? ColoredBox(
              color: Colors.black54,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                child: tulisan,
              ),
            )
          : tulisan,
    );
  }
}

/// Tombol bulat gelap di atas video — port `CircleIconButton` & `SideButton`.
/// Saat diketuk ikonnya bergerak sesuai fungsinya.
class TombolPemutar extends StatefulWidget {
  const TombolPemutar({
    super.key,
    required this.label,
    required this.icon,
    required this.ukuran,
    required this.onTap,
    this.ikon,
    this.latar = true,
  });
  final String label;
  final IconData icon;
  final double ukuran;
  final double? ikon;
  final bool latar;
  final VoidCallback? onTap;

  @override
  State<TombolPemutar> createState() => _TombolPemutarState();
}

class _TombolPemutarState extends State<TombolPemutar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _ketuk() {
    if (!MediaQuery.disableAnimationsOf(context)) _c.forward(from: 0);
    widget.onTap!();
  }

  Widget _gerak(BuildContext context, Widget? child) {
    final t = _c.isAnimating ? _c.value : 0.0;
    final pop = math.sin(t * math.pi);
    final icon = widget.icon;
    if (icon == KyoraIcons.skipNext || icon == KyoraIcons.skipPrevious) {
      final arah = icon == KyoraIcons.skipNext ? 1.0 : -1.0;
      return Transform.translate(
        offset: Offset(7 * pop * arah, 0),
        child: child,
      );
    }
    if (icon == KyoraIcons.lock || icon == KyoraIcons.lockOpen) {
      return Transform.rotate(
        angle: math.sin(t * math.pi * 4) * (1 - t) * .4,
        child: child,
      );
    }
    if (icon == KyoraIcons.speed) {
      return Transform.rotate(angle: pop * .9, child: child);
    }
    return Transform.scale(scale: 1 + .28 * pop, child: child);
  }

  @override
  Widget build(BuildContext context) => EfekKetuk(
    warna: Colors.white,
    percikan: false,
    membal: -.08,
    child: IconButton(
      tooltip: widget.label,
      onPressed: widget.onTap == null ? null : _ketuk,
      padding: EdgeInsets.zero,
      style: IconButton.styleFrom(
        backgroundColor: widget.latar
            ? Colors.black.withValues(alpha: .45)
            : Colors.transparent,
        disabledBackgroundColor: Colors.black.withValues(alpha: .3),
        foregroundColor: Colors.white,
        disabledForegroundColor: Colors.white.withValues(alpha: .22),
        minimumSize: Size.square(widget.ukuran),
        fixedSize: Size.square(widget.ukuran),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      icon: AnimatedBuilder(
        animation: _c,
        builder: _gerak,
        child: IkonBerganti(
          icon: widget.icon,
          size: widget.ikon ?? widget.ukuran * .48,
        ),
      ),
    ),
  );
}

/// Ikon yang berputar-membesar saat glyph-nya berganti (putar/jeda, layar
/// penuh).
class IkonBerganti extends StatelessWidget {
  const IkonBerganti({
    super.key,
    required this.icon,
    required this.size,
    this.color,
  });
  final IconData icon;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 240),
    switchInCurve: Curves.easeOutBack,
    switchOutCurve: Curves.easeInCubic,
    transitionBuilder: (child, anim) => RotationTransition(
      turns: Tween(begin: -.2, end: 0.0).animate(anim),
      child: ScaleTransition(scale: anim, child: child),
    ),
    child: Icon(icon, key: ValueKey(icon), size: size, color: color),
  );
}

/// Pil ikon + teks di atas video.
class PilPemutar extends StatelessWidget {
  const PilPemutar({
    super.key,
    required this.label,
    required this.icon,
    required this.teks,
    required this.onTap,
    this.aktif = false,
  });
  final String label, teks;
  final IconData icon;
  final bool aktif;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: label,
    child: Material(
      color: aktif ? Colors.white : Colors.black.withValues(alpha: .45),
      borderRadius: BorderRadius.circular(50),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 14,
                color: aktif ? Colors.black : Colors.white,
              ),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  teks,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: aktif ? Colors.black : Colors.white,
                    fontSize: 9.5,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.4,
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

/// Seekbar port `SeekBar` Kotlin: tinggi 26, rel putih 0.20, buffered
/// putih 0.30, progres aksen, tebal 4 (6 saat digeser), radius 3, thumb
/// putih 13 (18 saat digeser) dengan pendar aksen 0.22.
class SeekBarPemutar extends StatefulWidget {
  const SeekBarPemutar({
    super.key,
    required this.position,
    required this.duration,
    required this.bufferedFraction,
    required this.onSeek,
  });
  final Duration position, duration;
  final double bufferedFraction;
  final ValueChanged<Duration> onSeek;

  @override
  State<SeekBarPemutar> createState() => _SeekBarPemutarState();
}

class _SeekBarPemutarState extends State<SeekBarPemutar> {
  double _dragFraction = -1;
  // Gelembung waktu tujuan: mengikuti jari, bertahan 1200ms setelah
  // jari diangkat (GelembungWaktu Kotlin, lebar 68, offset -42).
  double? _pratinjau;
  bool _gelembungTampil = false;
  Timer? _gelembungTimer;

  @override
  void dispose() {
    _gelembungTimer?.cancel();
    super.dispose();
  }

  void _tampilPratinjau(double fraction) {
    _gelembungTimer?.cancel();
    _pratinjau = fraction;
    _gelembungTampil = true;
  }

  void _sembunyiPratinjau() {
    _gelembungTimer?.cancel();
    _gelembungTimer = Timer(const Duration(milliseconds: 1200), () {
      if (mounted) setState(() => _gelembungTampil = false);
    });
  }

  double get _progress => widget.duration.inMilliseconds > 0
      ? (widget.position.inMilliseconds / widget.duration.inMilliseconds).clamp(
          0.0,
          1.0,
        )
      : 0;

  void _seekFraction(double fraction) {
    if (widget.duration <= Duration.zero) return;
    widget.onSeek(
      Duration(
        milliseconds: (widget.duration.inMilliseconds * fraction.clamp(0, 1))
            .round(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final shown = _dragFraction >= 0 ? _dragFraction : _progress;
    final dragging = _dragFraction >= 0;
    final tebal = dragging ? 6.0 : 4.0;
    final thumb = dragging ? 18.0 : 13.0;
    return Semantics(
      slider: true,
      value: '${(shown * 100).round()}%',
      onIncrease: () => _seekFraction(shown + 0.05),
      onDecrease: () => _seekFraction(shown - 0.05),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          double fractionAt(double dx) =>
              width <= 0 ? 0 : (dx / width).clamp(0.0, 1.0);
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) => _seekFraction(fractionAt(d.localPosition.dx)),
            onHorizontalDragStart: (d) => setState(() {
              _dragFraction = fractionAt(d.localPosition.dx);
              _tampilPratinjau(_dragFraction);
            }),
            onHorizontalDragUpdate: (d) => setState(() {
              _dragFraction = (_dragFraction + d.delta.dx / width).clamp(
                0.0,
                1.0,
              );
              _tampilPratinjau(_dragFraction);
            }),
            onHorizontalDragEnd: (_) {
              if (_dragFraction >= 0) _seekFraction(_dragFraction);
              setState(() => _dragFraction = -1);
              _sembunyiPratinjau();
            },
            onHorizontalDragCancel: () {
              setState(() => _dragFraction = -1);
              _sembunyiPratinjau();
            },
            child: SizedBox(
              height: 26,
              child: Stack(
                alignment: Alignment.centerLeft,
                clipBehavior: Clip.none,
                children: [
                  if (_pratinjau != null && _gelembungTampil)
                    Positioned(
                      left: (_pratinjau! * width - 34).clamp(
                        0.0,
                        width - 68 < 0 ? 0.0 : width - 68,
                      ),
                      top: -42,
                      child: Container(
                        width: 68,
                        padding: const EdgeInsets.symmetric(vertical: 5),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: .80),
                          borderRadius: BorderRadius.circular(50),
                        ),
                        child: Text(
                          formatWaktuPlayer(
                            Duration(
                              milliseconds:
                                  (widget.duration.inMilliseconds * _pratinjau!)
                                      .round(),
                            ),
                          ),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  Container(
                    height: tebal,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: .20),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                  FractionallySizedBox(
                    widthFactor: widget.bufferedFraction,
                    child: Container(
                      height: tebal,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: .30),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
                  FractionallySizedBox(
                    widthFactor: shown,
                    child: Container(
                      height: tebal,
                      decoration: BoxDecoration(
                        gradient: K.ikonBrush,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
                  Positioned(
                    left: (shown * width - (thumb + 10) / 2).clamp(
                      0.0,
                      width - thumb - 10 < 0 ? 0.0 : width - thumb - 10,
                    ),
                    child: Container(
                      width: thumb + 10,
                      height: thumb + 10,
                      decoration: BoxDecoration(
                        color: K.accent.withValues(alpha: .22),
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: K.accent.withValues(alpha: .45),
                            blurRadius: 10,
                          ),
                        ],
                      ),
                      alignment: Alignment.center,
                      child: Container(
                        width: thumb,
                        height: thumb,
                        decoration: const BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Loading video: cincin putih berputar dengan ikon play di tengah,
/// di atas lingkaran kaca gelap. Tanpa logo.
class LoadingVideo extends StatefulWidget {
  const LoadingVideo({super.key, this.size = 64});
  final double size;

  @override
  State<LoadingVideo> createState() => _LoadingVideoState();
}

class _LoadingVideoState extends State<LoadingVideo>
    with SingleTickerProviderStateMixin {
  late final AnimationController _putar = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat();

  @override
  void dispose() {
    _putar.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final diam = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      label: 'Memuat video',
      child: Container(
        width: widget.size,
        height: widget.size,
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: .42),
          shape: BoxShape.circle,
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            AnimatedBuilder(
              animation: _putar,
              builder: (_, _) => CustomPaint(
                size: Size.square(widget.size * .78),
                painter: _PelukisCincinLoading(
                  fase: diam ? .25 : _putar.value,
                  warna: Colors.white,
                ),
              ),
            ),
            Icon(
              KyoraIcons.playArrow,
              color: Colors.white,
              size: widget.size * .34,
            ),
          ],
        ),
      ),
    );
  }
}

class _PelukisCincinLoading extends CustomPainter {
  const _PelukisCincinLoading({required this.fase, required this.warna});
  final double fase;
  final Color warna;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rel = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..color = Colors.white.withValues(alpha: .16);
    canvas.drawArc(rect, 0, 6.283185307179586, false, rel);
    final busur = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..color = warna;
    canvas.drawArc(rect, fase * 6.283185307179586, 4.2, false, busur);
  }

  @override
  bool shouldRepaint(_PelukisCincinLoading old) =>
      old.fase != fase || old.warna != warna;
}

/// Kepala sheet pemutar: ikon dalam kotak abu netral, judul, subjudul.
/// Dipakai sheet Watch dan nobar supaya popupnya satu bahasa visual.
class KepalaSheetPemutar extends StatelessWidget {
  const KepalaSheetPemutar({
    super.key,
    required this.ikon,
    required this.judul,
    this.subjudul = '',
  });
  final IconData ikon;
  final String judul, subjudul;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .1),
          borderRadius: BorderRadius.circular(13),
        ),
        child: Icon(ikon, color: Colors.white, size: 19),
      ),
      const SizedBox(width: 11),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 1,
          children: [
            Text(
              judul,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: K.text,
                fontSize: 17,
                fontWeight: FontWeight.w800,
                letterSpacing: -.2,
              ),
            ),
            if (subjudul.isNotEmpty)
              Text(
                subjudul,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: K.muted, fontSize: 11.5),
              ),
          ],
        ),
      ),
    ],
  );
}

/// Baris pilihan sheet pemutar: abu tipis, terpilih abu terang dengan
/// lingkaran centang putih. Tanpa warna dan tanpa garis tepi.
class BarisPilihanPemutar extends StatelessWidget {
  const BarisPilihanPemutar({
    super.key,
    required this.label,
    required this.terpilih,
    required this.onTap,
    this.keterangan = '',
    this.aktif = true,
  });
  final String label, keterangan;
  final bool terpilih, aktif;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.transparent,
    borderRadius: BorderRadius.circular(16),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: aktif ? onTap : null,
      child: AnimatedContainer(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          color: terpilih
              ? Colors.white.withValues(alpha: .16)
              : Colors.white.withValues(alpha: .08),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: aktif ? 1 : .38),
                  fontSize: 14.5,
                  fontWeight: terpilih ? FontWeight.w800 : FontWeight.w600,
                ),
              ),
            ),
            if (keterangan.isNotEmpty) ...[
              const SizedBox(width: 10),
              Text(
                keterangan,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: aktif ? .55 : .3),
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(width: 12),
            AnimatedContainer(
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 240),
              curve: Curves.easeOutCubic,
              width: 21,
              height: 21,
              decoration: BoxDecoration(
                color: terpilih
                    ? Colors.white
                    : Colors.white.withValues(alpha: .08),
                shape: BoxShape.circle,
              ),
              child: AnimatedScale(
                scale: terpilih ? 1 : .4,
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 240),
                curve: Curves.easeOutBack,
                child: terpilih
                    ? const Icon(
                        Icons.check_rounded,
                        color: Colors.black,
                        size: 14,
                      )
                    : null,
              ),
            ),
          ],
        ),
        ),
      ),
    ),
  );
}

typedef OpsiPemutar = ({String label, bool terpilih, VoidCallback? onTap});

/// Menu daftar kecil tepat di bawah tombol: dipakai tombol Ganti di watch
/// dan pilihan resolusi di popup unduh.
Future<void> tampilMenuPilihan(
  BuildContext tombol,
  List<OpsiPemutar> opsi,
) async {
  final kotak = tombol.findRenderObject()! as RenderBox;
  final layar =
      Navigator.of(tombol).overlay!.context.findRenderObject()! as RenderBox;
  final kiriAtas = kotak.localToGlobal(Offset.zero, ancestor: layar);
  final pilih = await showMenu<VoidCallback>(
    context: tombol,
    color: K.sheetSurface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(20),
      side: const BorderSide(color: K.hairline),
    ),
    constraints: BoxConstraints(minWidth: kotak.size.width),
    position: RelativeRect.fromLTRB(
      kiriAtas.dx,
      kiriAtas.dy + kotak.size.height + 6,
      layar.size.width - kiriAtas.dx - kotak.size.width,
      0,
    ),
    items: [
      for (final o in opsi)
        PopupMenuItem(
          value: o.onTap,
          enabled: o.onTap != null,
          child: Row(
            spacing: 10,
            children: [
              Expanded(
                child: Text(
                  o.label,
                  style: TextStyle(
                    color: o.onTap == null ? K.muted : K.text,
                    fontSize: 14,
                    fontWeight: o.terpilih ? FontWeight.w800 : FontWeight.w600,
                  ),
                ),
              ),
              if (o.terpilih)
                const Icon(Icons.check_rounded, size: 18, color: Colors.white),
            ],
          ),
        ),
    ],
  );
  if (tombol.mounted) pilih?.call();
}
typedef TabPemutar = ({String judul, List<OpsiPemutar> opsi});

/// Popup pengaturan pemutar yang ringkas: deretan tab di atas, hanya isi tab
/// aktif yang tampil. Dipakai Watch dan nobar.
void tampilPengaturanPemutar(
  BuildContext context, {
  required List<TabPemutar> tab,
  String awal = '',
  VoidCallback? onTutup,
  Widget? Function(String judul, String label)? pratinjau,
}) {
  if (tab.isEmpty) return;
  var aktif = tab.indexWhere((t) => t.judul == awal);
  if (aktif < 0) aktif = 0;
  Widget pil(String teks, bool nyala, VoidCallback? onTap, Color latar) =>
      Material(
        color: nyala ? Colors.white : latar,
        borderRadius: BorderRadius.circular(50),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
            child: Text(
              teks,
              style: TextStyle(
                color: onTap == null
                    ? Colors.white38
                    : nyala
                    ? Colors.black
                    : Colors.white,
                fontSize: 13,
                fontWeight: nyala ? FontWeight.w800 : FontWeight.w600,
              ),
            ),
          ),
        ),
      );
  showSheetHalus<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: K.sheetSurface,
    builder: (sheet) => StatefulBuilder(
      builder: (sheet, set) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(sheet).height * .7,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 16,
              children: [
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    spacing: 6,
                    children: [
                      for (var i = 0; i < tab.length; i++)
                        pil(
                          tab[i].judul,
                          i == aktif,
                          () => set(() => aktif = i),
                          Colors.transparent,
                        ),
                    ],
                  ),
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final o in tab[aktif].opsi)
                      if (pratinjau?.call(tab[aktif].judul, o.label)
                          case final contoh?)
                        _KartuContoh(
                          label: o.label,
                          terpilih: o.terpilih,
                          onTap: () {
                            Navigator.pop(sheet);
                            o.onTap?.call();
                          },
                          child: contoh,
                        )
                      else
                        pil(
                        o.label,
                        o.terpilih,
                        o.onTap == null
                            ? null
                            : () {
                                Navigator.pop(sheet);
                                o.onTap!();
                              },
                        Colors.white.withValues(alpha: .07),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  ).then((_) => onTutup?.call());
}

/// Pilihan dengan contoh tampilan di atas latar mirip adegan video.
class _KartuContoh extends StatelessWidget {
  const _KartuContoh({
    required this.label,
    required this.terpilih,
    required this.onTap,
    required this.child,
  });
  final String label;
  final bool terpilih;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      width: 148,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: terpilih ? Colors.white : Colors.transparent,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Container(
            height: 58,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(13),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF5B7C99), Color(0xFF2E3B2F)],
              ),
            ),
            child: child,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Text(
              label,
              style: TextStyle(
                color: terpilih ? Colors.black : Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
