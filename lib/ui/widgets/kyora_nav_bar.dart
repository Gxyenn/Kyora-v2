import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../kyora_icons.dart';
import '../theme.dart';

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
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : K.motion;
    final radius = BorderRadius.circular(dimens.navBarTinggi / 2);
    return Padding(
      padding: EdgeInsets.only(
        left: dimens.navBarPaddingH,
        right: dimens.navBarPaddingH,
        bottom: dimens.navBarPaddingV + bottomInset,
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
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final base = constraints.maxWidth / _tabs.length;
                    final extra = (base - 48).clamp(0.0, 12.0).toDouble();
                    return Row(
                      key: ValueKey(constraints.maxWidth),
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = 0; i < _tabs.length; i++)
                          AnimatedContainer(
                            duration: duration,
                            curve: Curves.easeOutCubic,
                            width:
                                base +
                                (i == selectedIndex ? extra * 4 : -extra),
                            child: _NavItem(
                              label: _tabs[i].$1,
                              icon: _tabs[i].$2,
                              selected: i == selectedIndex,
                              duration: duration,
                              dimens: dimens,
                              onTap: () {
                                HapticFeedback.selectionClick();
                                onSelect(i);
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
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.label,
    required this.icon,
    required this.selected,
    required this.duration,
    required this.dimens,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final Duration duration;
  final KyoraDimens dimens;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final pillRadius = BorderRadius.circular(dimens.navBarTinggi / 2);
    return Semantics(
      selected: selected,
      button: true,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
        child: Material(
          color: Colors.transparent,
          borderRadius: pillRadius,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            borderRadius: pillRadius,
            child: AnimatedContainer(
              duration: duration,
              curve: Curves.easeOutCubic,
              decoration: BoxDecoration(
                borderRadius: pillRadius,
                gradient: selected ? K.primaryBrush : null,
              ),
              padding: EdgeInsets.symmetric(horizontal: selected ? 10 : 0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    icon,
                    size: dimens.navBarIkon,
                    color: selected ? Colors.white : K.muted,
                  ),
                  if (selected) ...[
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.fade,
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
    );
  }
}
