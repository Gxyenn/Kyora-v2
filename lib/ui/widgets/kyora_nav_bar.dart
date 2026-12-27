import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../kyora_icons.dart';
import '../theme.dart';

/// Navbar bawah melayang: dok membulat berisi ikon saja, tab aktif ditandai
/// ubin persegi membulat bergradien aksen. Nama tab tetap ada untuk pembaca
/// layar lewat [Semantics].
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
              color: const Color(0xFF211E31),
              borderRadius: BorderRadius.circular(26),
              clipBehavior: Clip.antiAlias,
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
          curve: Curves.easeOutCubic,
          width: sisi,
          height: sisi,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: selected ? K.primaryBrush : null,
            boxShadow: [
              BoxShadow(
                color: K.action.withValues(alpha: selected ? .45 : 0),
                blurRadius: 14,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Icon(
            icon,
            size: ukuranIkon,
            color: selected ? Colors.white : K.muted,
          ),
        ),
      ),
    ),
  );
}
