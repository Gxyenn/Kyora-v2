import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme.dart';
import 'kyora_nav_icon.dart';

/// Navbar bawah melayang: dok membulat berisi ikon saja. Ubin aksen meluncur
/// dari tab lama ke tab baru, ikon tab aktif beranimasi, dan salju menumpuk di
/// tepi atas dok. Nama tab tetap ada untuk pembaca layar lewat [Semantics].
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

  @override
  State<KyoraNavBar> createState() => _KyoraNavBarState();
}

const _tab = [
  ('Home', NavIkon.rumah),
  ('Explore', NavIkon.jelajah),
  ('Schedule', NavIkon.jadwal),
  ('Library', NavIkon.pustaka),
  ('Profile', NavIkon.profil),
];

class _KyoraNavBarState extends State<KyoraNavBar>
    with TickerProviderStateMixin {
  /// Salju cukup menumpuk sekali per sesi; navbar yang muncul lagi langsung
  /// tebal.
  static bool _sudahMenumpuk = false;

  late final AnimationController _geser;
  late final AnimationController _salju;

  /// Tepi kiri dan kanan ubin saat mulai bergerak, dalam satuan indeks tab.
  late double _kiriAwal = widget.selectedIndex.toDouble();
  late double _kananAwal = _kiriAwal;

  @override
  void initState() {
    super.initState();
    _geser = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
      value: 1,
    );
    _salju = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 9),
      value: _sudahMenumpuk ? 1 : 0,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _geser.value = 1;
      _salju.value = 1;
    } else if (!_salju.isCompleted && !_salju.isAnimating) {
      _salju.forward().then((_) => _sudahMenumpuk = true);
    }
  }

  @override
  void didUpdateWidget(KyoraNavBar lama) {
    super.didUpdateWidget(lama);
    if (lama.selectedIndex == widget.selectedIndex) return;
    // Lanjut dari posisi sekarang, juga bila diketuk saat masih meluncur.
    final (kiri, kanan) = _tepi(lama.selectedIndex.toDouble());
    _kiriAwal = kiri;
    _kananAwal = kanan;
    if (MediaQuery.disableAnimationsOf(context)) {
      _geser.value = 1;
    } else {
      _geser.forward(from: 0);
    }
  }

  /// Tepi depan melaju duluan dan tepi belakang menyusul, sehingga ubin
  /// tampak melar lalu mengendap.
  (double, double) _tepi(double tujuan) {
    final t = _geser.value;
    final cepat = const Interval(0, .7, curve: Curves.easeOutCubic).transform(t);
    final susul = const Interval(
      .18,
      1,
      curve: Curves.easeInOutCubic,
    ).transform(t);
    final keKanan = tujuan >= (_kiriAwal + _kananAwal) / 2;
    return (
      _kiriAwal + (tujuan - _kiriAwal) * (keKanan ? susul : cepat),
      _kananAwal + (tujuan - _kananAwal) * (keKanan ? cepat : susul),
    );
  }

  @override
  void dispose() {
    _geser.dispose();
    _salju.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dimens = widget.dimens;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final tepi = dimens.kompak ? 6.0 : 8.0;
    final sisi = dimens.navBarTinggi - tepi * 2;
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
          child: CustomPaint(
            foregroundPainter: _SaljuNavbar(_salju),
            child: DecoratedBox(
              decoration: const BoxDecoration(
                boxShadow: [
                  BoxShadow(
                    color: Color(0x66000000),
                    blurRadius: 24,
                    offset: Offset(0, 8),
                  ),
                ],
              ),
              child: Material(
                color: K.sheetSurface,
                borderRadius: BorderRadius.circular(26),
                clipBehavior: Clip.antiAlias,
                child: SizedBox(
                  height: dimens.navBarTinggi,
                  child: LayoutBuilder(
                    builder: (context, batas) {
                      final slot = batas.maxWidth / _tab.length;
                      final lebar = sisi < slot ? sisi : slot;
                      return Stack(
                        children: [
                          AnimatedBuilder(
                            animation: _geser,
                            builder: (context, child) {
                              final (kiri, kanan) = _tepi(
                                widget.selectedIndex.toDouble(),
                              );
                              return Positioned(
                                left: kiri * slot + (slot - lebar) / 2,
                                width: (kanan - kiri) * slot + lebar,
                                top: tepi,
                                height: sisi,
                                child: child!,
                              );
                            },
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(16),
                                gradient: K.primaryBrush,
                                boxShadow: [
                                  BoxShadow(
                                    color: K.action.withValues(alpha: .45),
                                    blurRadius: 14,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          Positioned.fill(
                            child: Row(
                              children: [
                                for (var i = 0; i < _tab.length; i++)
                                  Expanded(
                                    child: _NavItem(
                                      label: _tab[i].$1,
                                      jenis: _tab[i].$2,
                                      selected: i == widget.selectedIndex,
                                      ukuranIkon: dimens.navBarIkon,
                                      onTap: () {
                                        HapticFeedback.selectionClick();
                                        widget.onSelect(i);
                                      },
                                    ),
                                  ),
                              ],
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
    required this.jenis,
    required this.selected,
    required this.ukuranIkon,
    required this.onTap,
  });

  final String label;
  final NavIkon jenis;
  final bool selected;
  final double ukuranIkon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    button: true,
    label: label,
    onTap: onTap,
    excludeSemantics: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Center(
        child: KyoraNavIcon(
          jenis: jenis,
          aktif: selected,
          size: ukuranIkon + 2,
        ),
      ),
    ),
  );
}

/// Salju yang menumpuk di tepi atas dok, mengikuti lengkung sudutnya.
class _SaljuNavbar extends CustomPainter {
  _SaljuNavbar(this.tebal) : super(repaint: tebal);
  final Animation<double> tebal;

  static const double _radius = 26;

  /// Tinggi permukaan dok di posisi [x] (turun di kedua sudut).
  double _dok(double x, double lebar) {
    final dariTepi = math.min(x, lebar - x);
    if (dariTepi >= _radius) return 0;
    final d = _radius - dariTepi;
    return _radius - math.sqrt(_radius * _radius - d * d);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final isi = Curves.easeOut.transform(tebal.value);
    final w = size.width;
    const mulai = 7.0;
    if (isi <= 0 || w <= mulai * 2) return;
    final xs = <double>[for (var x = mulai; x < w - mulai; x += 3) x, w - mulai];
    double tinggi(double x) {
      // Menipis ke ujung supaya menyatu dengan sudut.
      final ujung = (math.min(x - mulai, w - mulai - x) / 30).clamp(0.0, 1.0);
      final gundukan =
          4.6 + 1.7 * math.sin(x * .047 + .6) + 1.1 * math.sin(x * .131 + 2);
      return gundukan * math.sqrt(ujung) * isi;
    }

    final jalur = Path()..moveTo(xs.first, _dok(xs.first, w));
    for (final x in xs) {
      jalur.lineTo(x, _dok(x, w) - tinggi(x));
    }
    for (final x in xs.reversed) {
      // Bibir bawah bergelombang, sedikit menjuntai ke badan dok.
      final juntai = math.max(0.0, math.sin(x * .085)) * 2.6 + .8;
      final ujung = (math.min(x - mulai, w - mulai - x) / 14).clamp(0.0, 1.0);
      jalur.lineTo(x, _dok(x, w) + juntai * ujung * isi);
    }
    jalur.close();
    canvas.drawPath(
      jalur,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFFFFFF), Color(0xFFC9D2F5)],
        ).createShader(Rect.fromLTWH(0, -8, w, 14)),
    );
  }

  @override
  bool shouldRepaint(_SaljuNavbar old) => old.tebal != tebal;
}
