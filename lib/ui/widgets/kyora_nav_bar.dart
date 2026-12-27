import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../kyora_icons.dart';
import '../theme.dart';

/// Navbar bawah melayang overhaul: dok pill penuh permukaan solid,
/// ikon saja untuk tab idle, tab aktif melebar jadi pill ungu elektrik
/// berisi ikon + label Indonesia. Lebar aktif dihitung dari ruang yang
/// ada supaya aman di 360dp dan teks besar (label menyusut ellipsis,
/// ikon tidak pernah terdesak keluar).
class KyoraNavBar extends StatelessWidget {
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
    ('Beranda', KyoraIcons.home),
    ('Jelajah', KyoraIcons.apps),
    ('Jadwal', KyoraIcons.calendarMonth),
    ('Koleksi', KyoraIcons.bookmark),
    ('Profil', KyoraIcons.person),
  ];

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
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
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(K.radiusPil),
              boxShadow: [
                const BoxShadow(
                  color: Color(0x730B0620),
                  blurRadius: 28,
                  offset: Offset(0, 12),
                ),
                BoxShadow(
                  color: K.action.withValues(alpha: 0.18),
                  blurRadius: 24,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Material(
              color: K.glassNavSurface,
              borderRadius: BorderRadius.circular(K.radiusPil),
              clipBehavior: Clip.antiAlias,
              child: SizedBox(
                height: dimens.navBarTinggi,
                child: LayoutBuilder(
                  builder: (context, batas) {
                    // Ruang dalam setelah padding pill 6 di kedua sisi.
                    final ruang = math.max(batas.maxWidth - 12, 0.0);
                    // Aktif ~34% ruang (104-132), sisanya dibagi rata;
                    // tab idle tidak boleh lebih sempit dari 44.
                    var lebarAktif = (ruang * 0.34).clamp(104.0, 132.0);
                    final sisaMin = 44.0 * (_tabs.length - 1);
                    if (ruang - lebarAktif < sisaMin) {
                      lebarAktif = math.max(ruang - sisaMin, 56.0);
                    }
                    final lebarIdle = (ruang - lebarAktif) / (_tabs.length - 1);
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Row(
                        children: [
                          for (var i = 0; i < _tabs.length; i++)
                            _NavItem(
                              label: _tabs[i].$1,
                              icon: _tabs[i].$2,
                              selected: i == selectedIndex,
                              lebar: i == selectedIndex
                                  ? lebarAktif
                                  : lebarIdle,
                              tinggi: dimens.navBarTinggi - 12,
                              ukuranIkon: dimens.navBarIkon,
                              ukuranLabel: dimens.navBarLabelSp,
                              onTap: () {
                                HapticFeedback.selectionClick();
                                onSelect(i);
                              },
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatefulWidget {
  const _NavItem({
    required this.label,
    required this.icon,
    required this.selected,
    required this.lebar,
    required this.tinggi,
    required this.ukuranIkon,
    required this.ukuranLabel,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final double lebar;
  final double tinggi;
  final double ukuranIkon;
  final double ukuranLabel;
  final VoidCallback onTap;

  @override
  State<_NavItem> createState() => _NavItemState();
}

class _NavItemState extends State<_NavItem> {
  bool _tekan = false;

  @override
  Widget build(BuildContext context) {
    final diam = MediaQuery.disableAnimationsOf(context);
    final durasi = diam ? Duration.zero : K.motion;
    final gayaLabel = TextStyle(
      fontSize: widget.ukuranLabel,
      fontWeight: FontWeight.w800,
      color: Colors.white,
    );
    final maksLabel = math.max(
      widget.lebar - widget.ukuranIkon - 14 * 2 - 8,
      0.0,
    );
    final pengukur = TextPainter(
      text: TextSpan(text: widget.label, style: gayaLabel),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout(maxWidth: maksLabel);
    final lebarLabel = pengukur.width;
    return Semantics(
      selected: widget.selected,
      button: true,
      label: widget.label,
      onTap: widget.onTap,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onTapDown: (_) => setState(() => _tekan = true),
        onTapUp: (_) => setState(() => _tekan = false),
        onTapCancel: () => setState(() => _tekan = false),
        child: AnimatedContainer(
          duration: durasi,
          curve: K.kurva,
          width: widget.lebar,
          height: widget.tinggi,
          alignment: Alignment.center,
          child: AnimatedScale(
            duration: diam ? Duration.zero : const Duration(milliseconds: 140),
            curve: K.kurva,
            scale: _tekan ? 0.94 : 1,
            child: AnimatedContainer(
              duration: durasi,
              curve: K.kurva,
              height: widget.tinggi,
              padding: EdgeInsets.symmetric(
                horizontal: widget.selected ? 14 : 0,
              ),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(K.radiusPil),
                gradient: widget.selected ? K.primaryBrush : null,
                boxShadow: widget.selected ? K.bayanganAksen : null,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    widget.icon,
                    size: widget.ukuranIkon,
                    color: widget.selected ? Colors.white : K.muted,
                  ),
                  // Label hanya pada tab aktif; lebarnya diukur dulu
                  // lalu dianimasikan sebagai lebar tetap. AnimatedSize
                  // tidak dipakai: anaknya berubah ukuran karena
                  // constraint pill yang sedang beranimasi, dan itu
                  // memicu mutasi RenderAnimatedSize saat layout.
                  AnimatedContainer(
                    duration: durasi,
                    curve: K.kurva,
                    width: widget.selected ? lebarLabel + 8 : 0,
                    // Teks hanya ada di tab aktif; saat beralih, label
                    // baru terungkap mengikuti lebar pill, label lama
                    // langsung hilang sementara pill-nya menyusut.
                    child: !widget.selected
                        ? const SizedBox.shrink()
                        : ClipRect(
                            child: Align(
                              alignment: Alignment.centerLeft,
                              widthFactor: 1,
                              child: Padding(
                                padding: const EdgeInsets.only(left: 8),
                                child: SizedBox(
                                  width: lebarLabel,
                                  child: Text(
                                    widget.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: gayaLabel,
                                  ),
                                ),
                              ),
                            ),
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
