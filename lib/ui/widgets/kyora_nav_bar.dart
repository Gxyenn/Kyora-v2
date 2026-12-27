import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

import '../kyora_icons.dart';
import '../theme.dart';

/// Navbar bawah melayang — port `KyoraNavBar.kt`.
///
/// Tab aktif melebar jadi pil gradien ikon+label; lebar tiap tab dianimasikan
/// pegas (bobot aktif [KyoraDimens.navBarBobotAktif] vs 1, spring
/// DampingRatioNoBouncy + StiffnessMediumLow 400), pil aktif bercahaya
/// `cahayaLembut` (jangkauan 10, intensitas 0,22, geserY 3), tint ikon
/// beranimasi warna. Dok solid #141319 tanpa border/kilau kaca.
class KyoraNavBar extends StatefulWidget {
  const KyoraNavBar({
    super.key,
    required this.selectedIndex,
    required this.onSelect,
    required this.dimens,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelect;
  final KyoraDimens dimens;

  static const _tabs = [
    ('Home', KyoraIcons.home),
    ('Explore', KyoraIcons.apps),
    ('Schedule', KyoraIcons.calendarMonth),
    ('Library', KyoraIcons.bookmark),
    ('Profile', KyoraIcons.person),
  ];

  @override
  State<KyoraNavBar> createState() => _KyoraNavBarState();
}

class _KyoraNavBarState extends State<KyoraNavBar>
    with TickerProviderStateMixin {
  /// Bobot lebar tiap tab; dianimasikan pegas ke bobot aktif/1.
  late final List<AnimationController> _bobot = [
    for (var i = 0; i < KyoraNavBar._tabs.length; i++)
      AnimationController.unbounded(
        vsync: this,
        value: i == widget.selectedIndex ? widget.dimens.navBarBobotAktif : 1,
      ),
  ];

  @override
  void didUpdateWidget(KyoraNavBar old) {
    super.didUpdateWidget(old);
    if (old.selectedIndex != widget.selectedIndex ||
        old.dimens.navBarBobotAktif != widget.dimens.navBarBobotAktif) {
      _animasiBobot();
    }
  }

  void _animasiBobot() {
    final diam = MediaQuery.disableAnimationsOf(context);
    for (var i = 0; i < _bobot.length; i++) {
      final tujuan = i == widget.selectedIndex
          ? widget.dimens.navBarBobotAktif
          : 1.0;
      if (diam) {
        _bobot[i].value = tujuan;
      } else {
        // spring(dampingRatio = NoBouncy 1.0, stiffness = MediumLow 400):
        // damping = 2·√(stiffness·mass) = 40.
        _bobot[i].animateWith(
          SpringSimulation(
            const SpringDescription(mass: 1, stiffness: 400, damping: 40),
            _bobot[i].value,
            tujuan,
            0,
          ),
        );
      }
    }
  }

  @override
  void dispose() {
    for (final c in _bobot) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dimens = widget.dimens;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final radius = BorderRadius.circular(dimens.navBarTinggi / 2);
    final tepiDalam = dimens.kompak ? 6.0 : 8.0;
    return Padding(
      padding: EdgeInsets.only(
        left: dimens.navBarPaddingH,
        right: dimens.navBarPaddingH,
        bottom: dimens.navBarPaddingV + bottomInset,
        top: dimens.navBarPaddingV,
      ),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: dimens.navBarMaksLebar),
          child: Material(
            color: K.sheetSurface,
            borderRadius: radius,
            clipBehavior: Clip.antiAlias,
            child: SizedBox(
              height: dimens.navBarTinggi,
              child: Padding(
                padding: EdgeInsets.all(tepiDalam),
                child: AnimatedBuilder(
                  animation: Listenable.merge(_bobot),
                  builder: (context, _) => LayoutBuilder(
                    builder: (context, constraints) {
                      final totalBobot = _bobot.fold<double>(
                        0,
                        (a, c) => a + c.value,
                      );
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (var i = 0; i < KyoraNavBar._tabs.length; i++)
                            SizedBox(
                              width:
                                  constraints.maxWidth *
                                  _bobot[i].value /
                                  totalBobot,
                              child: _NavItem(
                                label: KyoraNavBar._tabs[i].$1,
                                icon: KyoraNavBar._tabs[i].$2,
                                selected: i == widget.selectedIndex,
                                dimens: dimens,
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  widget.onSelect(i);
                                },
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.label,
    required this.icon,
    required this.selected,
    required this.dimens,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final KyoraDimens dimens;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final pillRadius = BorderRadius.circular(50);
    final diam = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      selected: selected,
      button: true,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: CustomPaint(
        // cahayaLembut di belakang pil aktif; digambar di luar batas pil
        // (dok tidak memotongnya karena clip hanya di permukaan dok —
        // cahaya menyebar ke dalam dok seperti Kotlin drawBehind).
        painter: selected ? const _CahayaPil() : null,
        child: Material(
          color: Colors.transparent,
          borderRadius: pillRadius,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            borderRadius: pillRadius,
            // Kotlin: indication = null, tanpa ripple.
            splashColor: Colors.transparent,
            highlightColor: Colors.transparent,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: pillRadius,
                gradient: selected ? K.primaryBrush : null,
              ),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: selected ? (dimens.kompak ? 6 : 8) : 0,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // animateColorAsState: tint putih ↔ redup.
                    TweenAnimationBuilder<Color?>(
                      tween: ColorTween(end: selected ? Colors.white : K.muted),
                      duration: diam
                          ? Duration.zero
                          : const Duration(milliseconds: 300),
                      builder: (_, warna, _) =>
                          Icon(icon, size: dimens.navBarIkon, color: warna),
                    ),
                    if (selected) ...[
                      SizedBox(width: dimens.kompak ? 5 : 7),
                      Flexible(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          softWrap: false,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: dimens.navBarLabelSp,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Port `cahayaLembut(jangkauan = 10, intensitas = 0,22, geserY = 3)`:
/// elips gradien radial warna primer di belakang pil aktif.
class _CahayaPil extends CustomPainter {
  const _CahayaPil();

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    const jangkauan = 10.0;
    const intensitas = 0.22;
    final rx = size.width / 2 + jangkauan;
    final ry = size.height / 2 + jangkauan;
    final pusat = Offset(size.width / 2, size.height / 2 + 3);
    canvas.save();
    canvas.translate(pusat.dx, pusat.dy);
    canvas.scale(1, ry / rx);
    canvas.translate(-pusat.dx, -pusat.dy);
    canvas.drawCircle(
      pusat,
      rx,
      Paint()
        ..shader = RadialGradient(
          colors: [
            K.accent.withValues(alpha: intensitas),
            K.accent.withValues(alpha: intensitas * 0.45),
            K.accent.withValues(alpha: intensitas * 0.12),
            Colors.transparent,
          ],
          stops: const [0, 0.55, 0.80, 1],
        ).createShader(Rect.fromCircle(center: pusat, radius: rx)),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CahayaPil old) => false;
}
