import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../kyora_icons.dart';
import '../theme.dart';
import 'kyora_komponen.dart';

/// Navbar bawah melayang (skill §9): pil permukaan bar (blur 24,
/// fallback Basic). Tab aktif melebar jadi pil accent berisi ikon+label
/// onAccent; tab diam ikon textMuted saja. Hanya untuk 5 tab utama shell
/// (Home/Explore/Schedule/Library/Profile) — layar lain tanpa navbar.
/// Lebar aktif mengikuti `dimens.navBarBobotAktif`.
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
    ('Home', KyoraIcons.home),
    ('Explore', KyoraIcons.apps),
    ('Schedule', KyoraIcons.calendarMonth),
    ('Library', KyoraIcons.bookmark),
    ('Profile', KyoraIcons.person),
  ];

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final tepi = dimens.kompak ? 6.0 : 8.0;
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
          child: KyoraSurface(
            level: KyoraSurfaceLevel.bar,
            borderRadius: BorderRadius.circular(K.radiusPil),
            child: SizedBox(
              height: dimens.navBarTinggi,
              child: LayoutBuilder(
                builder: (context, batas) {
                  // Bobot aktif dari dimens; sisanya berbagi rata supaya
                  // pil aktif melebar halus tanpa menggeser tinggi dok.
                  final bobotTotal = dimens.navBarBobotAktif + 4;
                  final satuan = batas.maxWidth / bobotTotal;
                  return Row(
                    children: [
                      for (var i = 0; i < _tabs.length; i++)
                        _NavItem(
                          label: _tabs[i].$1,
                          icon: _tabs[i].$2,
                          selected: i == selectedIndex,
                          lebar:
                              satuan *
                              (i == selectedIndex
                                  ? dimens.navBarBobotAktif
                                  : 1),
                          tinggi: dimens.navBarTinggi,
                          tepi: tepi,
                          ukuranIkon: dimens.navBarIkon,
                          ukuranLabel: dimens.navBarLabelSp,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            onSelect(i);
                          },
                        ),
                    ],
                  );
                },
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
    required this.lebar,
    required this.tinggi,
    required this.tepi,
    required this.ukuranIkon,
    required this.ukuranLabel,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final double lebar;
  final double tinggi;
  final double tepi;
  final double ukuranIkon;
  final double ukuranLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final diam = MediaQuery.disableAnimationsOf(context);
    final durasi = diam ? Duration.zero : const Duration(milliseconds: 220);
    return Semantics(
      selected: selected,
      button: true,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: AnimatedContainer(
        duration: durasi,
        curve: Curves.easeOutCubic,
        width: lebar,
        height: tinggi,
        child: KyoraClickable(
          tight: true,
          onTap: onTap,
          borderRadius: BorderRadius.circular(50),
          child: Padding(
            padding: EdgeInsets.all(tepi),
            child: AnimatedContainer(
              duration: durasi,
              curve: Curves.easeOutCubic,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(50),
                color: selected ? K.accent : null,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    icon,
                    size: ukuranIkon,
                    color: selected ? K.onAccent : K.textMuted,
                  ),
                  // Label hanya pada pil aktif; pelebaran slot di atasnya
                  // yang menganimasi, label terpotong elipsis di tengah
                  // transisi.
                  if (selected)
                    Flexible(
                      child: Padding(
                        padding: const EdgeInsets.only(left: 7),
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: K.onAccent,
                            fontSize: ukuranLabel,
                            fontWeight: FontWeight.w700,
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
