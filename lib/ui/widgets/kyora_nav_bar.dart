import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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
    ('Home', Icons.home_outlined, Icons.home_rounded),
    ('Explore', Icons.explore_outlined, Icons.explore_rounded),
    ('Schedule', Icons.calendar_month_outlined, Icons.calendar_month_rounded),
    ('Library', Icons.bookmarks_outlined, Icons.bookmarks_rounded),
    ('Profile', Icons.person_outline_rounded, Icons.person_rounded),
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
            color: K.sheetSurface.withValues(alpha: .95),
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
                              icon: i == selectedIndex
                                  ? _tabs[i].$3
                                  : _tabs[i].$2,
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
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: label,
    onTap: onTap,
    excludeSemantics: true,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Ink(
        decoration: BoxDecoration(
          gradient: selected ? K.primaryBrush : null,
          borderRadius: BorderRadius.circular(50),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(50),
          onTap: onTap,
          child: Center(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: selected ? 6 : 0),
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
                    const SizedBox(width: 4),
                    Flexible(
                      child: TweenAnimationBuilder<double>(
                        tween: Tween<double>(begin: 0, end: 1),
                        duration: duration,
                        curve: Curves.easeOut,
                        builder: (context, value, child) =>
                            Opacity(opacity: value, child: child),
                        child: Text(
                          label,
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: dimens.navBarLabelSp,
                            fontWeight: FontWeight.w800,
                          ),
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
