import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../kyora_icons.dart';
import '../theme.dart';

/// Navbar bawah melayang: dok kaca gelap tanpa border berisi ikon garis
/// KyoraIcons yang seragam. Tab aktif ditandai ubin membulat bergradien aksen
/// dengan pendar lembut. Nama tab tetap tersedia untuk pembaca layar.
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
    final tepi = dimens.kompak ? 6.0 : 8.0;
    final sisi = dimens.navBarTinggi - tepi * 2;
    final bentuk = BorderRadius.circular(28);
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
              borderRadius: bentuk,
              boxShadow: const [
                BoxShadow(
                  color: Color(0x66080518),
                  blurRadius: 28,
                  offset: Offset(0, 12),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: bentuk,
              child: BackdropFilter(
                filter: ui.ImageFilter.blur(sigmaX: 22, sigmaY: 22),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: K.glassSheetGradient,
                    borderRadius: bentuk,
                  ),
                  child: SizedBox(
                    height: dimens.navBarTinggi,
                    child: Row(
                      children: [
                        for (var i = 0; i < _tabs.length; i++)
                          Expanded(
                            child: _NavItem(
                              label: _tabs[i].$1,
                              icon: _tabs[i].$2,
                              selected: i == selectedIndex,
                              sisi: sisi,
                              ukuranIkon: dimens.navBarIkon,
                              onTap: () {
                                HapticFeedback.selectionClick();
                                onSelect(i);
                              },
                            ),
                          ),
                      ],
                    ),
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
    required this.sisi,
    required this.ukuranIkon,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final double sisi;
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
        child: AnimatedContainer(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : K.motion,
          curve: K.kurva,
          width: sisi,
          height: sisi,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            gradient: selected ? K.primaryBrush : null,
            boxShadow: selected ? K.bayanganAksen : null,
          ),
          child: AnimatedScale(
            scale: selected ? 1.04 : 1,
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : K.motionCepat,
            curve: K.kurva,
            child: Icon(
              icon,
              size: ukuranIkon,
              color: selected ? Colors.white : K.muted,
            ),
          ),
        ),
      ),
    ),
  );
}
