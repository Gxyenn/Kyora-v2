import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/kyora_logo.dart';
import '../kyora_icons.dart';
import '../widgets/kyora_komponen.dart';
import '../widgets/profile_backdrop.dart';

/// Alur pembuka setelah splash — port `OnboardingScreen` di `AuthScreens.kt`.
///
/// 1. **Kebijakan** — layar tunggal (Tolak / Setuju). Tolak menutup aplikasi.
/// 2. **Perkenalan** — tiga halaman pager; tombol bundar memanjang jadi
///    "Mulai" di halaman akhir.
///
/// Tanpa garis tepi: bidang dibedakan lewat isian kaca saja.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key, required this.onAccepted});
  final VoidCallback onAccepted;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

const Curve _lembut = Cubic(0.22, 1, 0.36, 1);

const _poinKebijakan = [
  'Kyora hanya aplikasi streaming. Kyora tidak menyimpan videonya.',
  'Data seminimal mungkin: hanya nama, email, dan foto Google untuk masuk dan menandai komentar.',
  'Bookmark, riwayat, dan komentar disimpan di server dan tersinkron ke akunmu.',
  'Admin dapat menghapus komentar yang melanggar aturan.',
  'Notifikasi dan cache bisa kamu atur kapan saja di Pengaturan.',
  'Kamu bisa meminta datamu dihapus kapan saja lewat Kontak di halaman privasi.',
];

class _OnboardingScreenState extends State<OnboardingScreen> {
  bool _kebijakanSelesai = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 300),
        reverseDuration: const Duration(milliseconds: 300),
        switchInCurve: Curves.easeOutCubic,
        child: _kebijakanSelesai
            ? _LangkahPenyambut(
                key: const ValueKey('langkah'),
                onSelesai: widget.onAccepted,
              )
            : _KebijakanFase(
                key: const ValueKey('kebijakan'),
                onTolak: () => SystemNavigator.pop(),
                onSetuju: () async {
                  await context.read<AppState>().acceptTerms(true);
                  if (mounted) setState(() => _kebijakanSelesai = true);
                },
              ),
      ),
    );
  }
}

/// Lembar kebijakan privasi di dalam aplikasi (Kotlin: dialog WebView).
void showPrivacySheet(BuildContext context) {
  showKyoraSheet<void>(
    context,
    tinggiMaks: 0.92,
    builder: (_) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text(
          'Kebijakan Privasi',
          style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 14),
        for (final baris in _poinKebijakan) _Poin(baris),
        const SizedBox(height: 8),
        const Text(
          'Versi lengkap dan terbaru:',
          style: TextStyle(color: K.muted, fontSize: 12.5),
        ),
        const SizedBox(height: 4),
        SelectableText(
          AppConfig.privacyUrl,
          style: TextStyle(
            color: K.accent,
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    ),
  );
}

class _Poin extends StatelessWidget {
  const _Poin(this.teks);
  final String teks;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          margin: const EdgeInsets.only(top: 7),
          width: 5,
          height: 5,
          decoration: BoxDecoration(color: K.accent, shape: BoxShape.circle),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            teks,
            style: TextStyle(
              color: K.text.withValues(alpha: 0.82),
              fontSize: 14.5,
              height: 1.5,
            ),
          ),
        ),
      ],
    ),
  );
}

/// Gerak mengambang pelan (-1..1) yang dipakai logo di layar pembuka.
class Mengambang extends StatefulWidget {
  const Mengambang({super.key, required this.jarak, required this.child});
  final double jarak;
  final Widget child;

  @override
  State<Mengambang> createState() => _MengambangState();
}

class _MengambangState extends State<Mengambang>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2800),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return widget.child;
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) => Transform.translate(
        offset: Offset(
          0,
          (Curves.easeInOut.transform(_c.value) * 2 - 1) * widget.jarak,
        ),
        child: child,
      ),
      child: widget.child,
    );
  }
}

/// Masuk memudar sambil naik tipis.
class MasukHalus extends StatefulWidget {
  const MasukHalus({
    super.key,
    required this.child,
    this.delay = Duration.zero,
    this.naik = 16,
    this.durasi = const Duration(milliseconds: 900),
  });
  final Widget child;
  final Duration delay;
  final double naik;
  final Duration durasi;

  @override
  State<MasukHalus> createState() => _MasukHalusState();
}

class _MasukHalusState extends State<MasukHalus>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: widget.durasi);
    Future.delayed(widget.delay, () {
      if (mounted) _c.forward();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return widget.child;
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) {
        final t = _lembut.transform(_c.value);
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, (1 - t) * widget.naik),
            child: child,
          ),
        );
      },
      child: widget.child,
    );
  }
}

/// Tombol bulat besar tanpa garis tepi; menyusut halus saat ditekan.
class TombolBulat extends StatefulWidget {
  const TombolBulat({
    super.key,
    required this.label,
    required this.onTap,
    this.isi,
    this.warnaTeks = Colors.white,
    this.ikon,
    this.leading,
    this.tinggi = 60,
  });
  final String label;
  final VoidCallback? onTap;
  final Gradient? isi;
  final Color warnaTeks;
  final IconData? ikon;
  final Widget? leading;
  final double tinggi;

  @override
  State<TombolBulat> createState() => _TombolBulatState();
}

class _TombolBulatState extends State<TombolBulat> {
  bool _tekan = false;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: widget.onTap != null,
      label: widget.label,
      child: GestureDetector(
        onTapDown: (_) => setState(() => _tekan = true),
        onTapCancel: () => setState(() => _tekan = false),
        onTapUp: (_) => setState(() => _tekan = false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _tekan && !MediaQuery.disableAnimationsOf(context) ? 0.97 : 1,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          child: Container(
            height: widget.tinggi,
            decoration: BoxDecoration(
              gradient: widget.isi ?? K.primaryBrush,
              borderRadius: BorderRadius.circular(widget.tinggi),
            ),
            alignment: Alignment.center,
            child: ExcludeSemantics(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (widget.leading != null) ...[
                    widget.leading!,
                    const SizedBox(width: 12),
                  ],
                  Flexible(
                    child: Text(
                      widget.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: widget.warnaTeks,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  if (widget.ikon != null) ...[
                    const SizedBox(width: 8),
                    Icon(widget.ikon, color: widget.warnaTeks, size: 19),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Fase 1 — kebijakan: judul tengah, kartu kaca, lalu Tolak / Setuju.
class _KebijakanFase extends StatelessWidget {
  const _KebijakanFase({
    super.key,
    required this.onTolak,
    required this.onSetuju,
  });
  final VoidCallback onTolak;
  final VoidCallback onSetuju;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          children: [
            Expanded(
              child: LayoutBuilder(
                builder: (context, c) => SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: c.maxHeight - 40),
                    child: MasukHalus(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Mengambang(
                            jarak: 6,
                            child: KyoraMascotCard(size: 84),
                          ),
                          const SizedBox(height: 20),
                          const Text(
                            'Konten aman & privasi',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: K.text,
                              fontSize: 32,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.7,
                              height: 1.12,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Baca singkat dulu sebelum mulai, ya.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: mutedFoto, fontSize: 14.5),
                          ),
                          const SizedBox(height: 22),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 22,
                              vertical: 22,
                            ),
                            decoration: BoxDecoration(
                              color: kartuFoto,
                              borderRadius: BorderRadius.circular(radiusFoto),
                              boxShadow: K.bayanganKartu,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                for (final b in _poinKebijakan) _Poin(b),
                                InkWell(
                                  borderRadius: BorderRadius.circular(12),
                                  onTap: () => showPrivacySheet(context),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 6,
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          KyoraIcons.info,
                                          size: 15,
                                          color: K.accent,
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          'Baca Kebijakan Privasi lengkap',
                                          style: TextStyle(
                                            color: K.accent,
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700,
                                            decoration:
                                                TextDecoration.underline,
                                            decorationColor: K.accent,
                                          ),
                                        ),
                                      ],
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
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  flex: 8,
                  child: TombolBulat(
                    label: 'Tolak',
                    onTap: onTolak,
                    isi: LinearGradient(
                      colors: [
                        K.rose.withValues(alpha: 0.14),
                        K.rose.withValues(alpha: 0.14),
                      ],
                    ),
                    warnaTeks: K.rose,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 12,
                  child: TombolBulat(label: 'Setuju', onTap: onSetuju),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              'Kyora · Nonton dengan nyaman',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: K.muted.withValues(alpha: 0.8),
                fontSize: 12.5,
              ),
            ),
            const SizedBox(height: 22),
          ],
        ),
      ),
    );
  }
}

const _introSteps = [
  ('Tonton tanpa gangguan', 'Layar penuh, tanpa iklan, dan bisa diunduh.'),
  ('Profilmu, gayamu', 'Foto, nama, bingkai, dan lencana.'),
  ('Koleksimu aman', 'Bookmark dan riwayat ikut ke mana pun kamu pergi.'),
];

/// Fase 2 — perkenalan tiga langkah dengan pager berlapis (parallax).
class _LangkahPenyambut extends StatefulWidget {
  const _LangkahPenyambut({super.key, required this.onSelesai});
  final VoidCallback onSelesai;

  @override
  State<_LangkahPenyambut> createState() => _LangkahPenyambutState();
}

class _LangkahPenyambutState extends State<_LangkahPenyambut> {
  final PageController _pager = PageController();
  double _posisi = 0;

  @override
  void initState() {
    super.initState();
    _pager.addListener(() {
      if (_pager.hasClients && _pager.page != null) {
        setState(() => _posisi = _pager.page!);
      }
    });
  }

  @override
  void dispose() {
    _pager.dispose();
    super.dispose();
  }

  int get _halaman => _posisi.round();
  bool get _terakhir => _halaman == _introSteps.length - 1;

  void _ke(int n) {
    if (MediaQuery.disableAnimationsOf(context)) {
      _pager.jumpToPage(n);
    } else {
      _pager.animateToPage(
        n,
        duration: const Duration(milliseconds: 550),
        curve: _lembut,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: Column(
          children: [
            const SizedBox(height: 20),
            SizedBox(
              height: 44,
              child: Row(
                children: [
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 350),
                    child: Row(
                      key: ValueKey(_halaman),
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text(
                          '0${_halaman + 1}',
                          style: const TextStyle(
                            color: K.text,
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          ' / 0${_introSteps.length}',
                          style: const TextStyle(
                            color: K.muted,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  AnimatedOpacity(
                    duration: const Duration(milliseconds: 400),
                    opacity: _terakhir ? 0 : 1,
                    child: IgnorePointer(
                      ignoring: _terakhir,
                      child: TextButton(
                        onPressed: () => _ke(_introSteps.length - 1),
                        child: const Text(
                          'Lewati',
                          style: TextStyle(
                            color: K.muted,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _pager,
                itemCount: _introSteps.length,
                itemBuilder: (context, i) {
                  final o = _posisi - i;
                  final a = 1 - o.abs().clamp(0.0, 1.0);
                  final s = _introSteps[i];
                  return LayoutBuilder(
                    builder: (context, c) => SingleChildScrollView(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(minHeight: c.maxHeight),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Opacity(
                              opacity: a,
                              child: Transform.translate(
                                offset: Offset(-o * c.maxWidth * 0.35, 0),
                                child: Transform.scale(
                                  scale: 0.88 + 0.12 * a,
                                  child: Mengambang(
                                    jarak: 7,
                                    child: switch (i) {
                                      0 => const _HeroPemutar(),
                                      1 => const _HeroProfil(),
                                      _ => const _HeroKoleksi(),
                                    },
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 36),
                            Opacity(
                              opacity: (1 - o.abs() * 1.6).clamp(0.0, 1.0),
                              child: Transform.translate(
                                offset: Offset(-o * c.maxWidth * 0.12, 0),
                                child: Column(
                                  children: [
                                    Text(
                                      s.$1,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        color: K.text,
                                        fontSize: 34,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: -0.7,
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    Text(
                                      s.$2,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        color: K.muted,
                                        fontSize: 15,
                                        height: 1.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      for (var i = 0; i < _introSteps.length; i++)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: GestureDetector(
                            onTap: () => _ke(i),
                            child: Builder(
                              builder: (context) {
                                final dekat =
                                    1 - (i - _posisi).abs().clamp(0.0, 1.0);
                                return Container(
                                  width: 8 + 22 * dekat,
                                  height: 8,
                                  decoration: BoxDecoration(
                                    color: Color.lerp(
                                      Colors.white.withValues(alpha: 0.2),
                                      K.accent,
                                      dekat,
                                    ),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                Semantics(
                  button: true,
                  label: _terakhir ? 'Mulai' : 'Berikutnya',
                  child: GestureDetector(
                    onTap: () =>
                        _terakhir ? widget.onSelesai() : _ke(_halaman + 1),
                    child: AnimatedContainer(
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 300),
                      curve: _lembut,
                      width: _terakhir ? 150 : 64,
                      height: 64,
                      decoration: BoxDecoration(
                        gradient: K.primaryBrush,
                        borderRadius: BorderRadius.circular(64),
                      ),
                      child: ClipRect(
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (_terakhir)
                              const Flexible(
                                child: Padding(
                                  padding: EdgeInsets.only(right: 8),
                                  child: Text(
                                    'Mulai',
                                    maxLines: 1,
                                    overflow: TextOverflow.clip,
                                    softWrap: false,
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 17,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ),
                            const Icon(
                              KyoraIcons.chevronRight,
                              color: Colors.white,
                              size: 22,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 28),
          ],
        ),
      ),
    );
  }
}

const _kartuGelap = LinearGradient(colors: kLatarIkon);

Widget _garis(double lebar, double tinggi, double alfa) => Container(
  width: lebar,
  height: tinggi,
  decoration: BoxDecoration(
    color: Colors.white.withValues(alpha: alfa),
    borderRadius: BorderRadius.circular(tinggi),
  ),
);

class _CahayaHero extends StatelessWidget {
  const _CahayaHero();
  @override
  Widget build(BuildContext context) => Container(
    width: 230,
    height: 230,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      gradient: RadialGradient(
        colors: [K.accent.withValues(alpha: 0.22), Colors.transparent],
      ),
    ),
  );
}

/// Langkah 1: kartu pemutar bersusun, tombol putar, dan bilah progres.
class _HeroPemutar extends StatelessWidget {
  const _HeroPemutar();
  @override
  Widget build(BuildContext context) => SizedBox(
    width: 260,
    height: 220,
    child: Stack(
      alignment: Alignment.center,
      children: [
        const _CahayaHero(),
        Transform.translate(
          offset: const Offset(0, -42),
          child: Container(
            width: 200,
            height: 110,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.07),
              borderRadius: BorderRadius.circular(28),
            ),
          ),
        ),
        Transform.translate(
          offset: const Offset(0, -22),
          child: Container(
            width: 222,
            height: 120,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(30),
            ),
          ),
        ),
        Transform.translate(
          offset: const Offset(0, 14),
          child: Container(
            width: 240,
            height: 140,
            decoration: BoxDecoration(
              gradient: _kartuGelap,
              borderRadius: BorderRadius.circular(32),
            ),
            child: Stack(
              children: [
                Positioned(left: 16, top: 16, child: _garis(56, 8, 0.18)),
                Center(
                  child: Container(
                    width: 54,
                    height: 54,
                    decoration: BoxDecoration(
                      gradient: K.primaryBrush,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      KyoraIcons.playArrow,
                      color: Colors.white,
                      size: 28,
                    ),
                  ),
                ),
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: 14,
                  child: Container(
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: 0.42,
                      child: Container(
                        decoration: BoxDecoration(
                          gradient: K.primaryBrush,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

/// Langkah 2: kartu profil — avatar bercincin, nama, level, dan centang.
class _HeroProfil extends StatelessWidget {
  const _HeroProfil();
  @override
  Widget build(BuildContext context) => SizedBox(
    width: 260,
    height: 220,
    child: Stack(
      alignment: Alignment.center,
      children: [
        const _CahayaHero(),
        Container(
          width: 244,
          height: 112,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          decoration: BoxDecoration(
            gradient: _kartuGelap,
            borderRadius: BorderRadius.circular(28),
          ),
          child: Row(
            children: [
              Container(
                width: 66,
                height: 66,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: [K.accent, const Color(0xFFF5C451)],
                  ),
                ),
                child: Container(
                  width: 56,
                  height: 56,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: Color(0xFF221F2C),
                  ),
                  child: const Icon(
                    KyoraIcons.person,
                    color: K.muted,
                    size: 28,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _garis(98, 12, 0.85),
                  const SizedBox(height: 9),
                  _garis(64, 8, 0.22),
                  const SizedBox(height: 9),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: K.accent.withValues(alpha: 0.85),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Text(
                          'Lv.1',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Icon(KyoraIcons.verified, color: K.accent, size: 16),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// Langkah 3: tiga baris koleksi bersusun dengan penanda bookmark.
class _HeroKoleksi extends StatelessWidget {
  const _HeroKoleksi();
  @override
  Widget build(BuildContext context) {
    final warna = [
      (const Color(0xFF7052E8), const Color(0xFF4A52C9)),
      (const Color(0xFFF5C451), const Color(0xFFDC9D2E)),
      (const Color(0xFF34D399), const Color(0xFF0EA5A4)),
    ];
    const geser = [0.0, 14.0, -8.0];
    return SizedBox(
      width: 260,
      height: 220,
      child: Stack(
        alignment: Alignment.center,
        children: [
          const _CahayaHero(),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < 3; i++)
                Padding(
                  padding: EdgeInsets.only(bottom: i == 2 ? 0 : 10),
                  child: Transform.translate(
                    offset: Offset(geser[i], 0),
                    child: Container(
                      width: 232,
                      height: 56,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        gradient: i == 0
                            ? _kartuGelap
                            : LinearGradient(
                                colors: [
                                  Colors.white.withValues(alpha: 0.10),
                                  Colors.white.withValues(alpha: 0.08),
                                ],
                              ),
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(11),
                              gradient: LinearGradient(
                                colors: [warna[i].$1, warna[i].$2],
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _garis(104 - i * 14.0, 9, 0.8),
                                const SizedBox(height: 7),
                                _garis(62, 7, 0.2),
                              ],
                            ),
                          ),
                          Icon(
                            KyoraIcons.bookmark,
                            size: 18,
                            color: i == 1
                                ? Colors.white.withValues(alpha: 0.3)
                                : K.accent,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
