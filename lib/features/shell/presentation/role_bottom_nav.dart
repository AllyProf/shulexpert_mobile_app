import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_theme.dart';

class NavSpec {
  final IconData icon;
  final String label;
  final bool center;
  final int badge;

  /// Optional asset (e.g. GIF) shown instead of [icon] on the raised center button.
  final String? centerAsset;

  const NavSpec(
    this.icon,
    this.label, {
    this.center = false,
    this.badge = 0,
    this.centerAsset,
  });
}

/// Provided by shells around their body; [active] while the docked nav is
/// showing, whose raised centre button overhangs content by [overhang].
class RoleNavInset extends InheritedWidget {
  final bool active;
  const RoleNavInset({super.key, required this.active, required super.child});

  static const double overhang = 22;

  static bool activeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<RoleNavInset>()?.active ??
      false;

  /// Space to leave under a button that sits at the bottom of a screen body.
  static double clearOf(BuildContext context) =>
      activeOf(context) ? overhang : 0;

  @override
  bool updateShouldNotify(RoleNavInset oldWidget) =>
      oldWidget.active != active;
}

class RoleBottomNav extends StatelessWidget {
  final List<NavSpec> items;
  final int index;
  final ValueChanged<int> onTap;

  /// True while the software keyboard is covering the bottom of the screen.
  static bool keyboardOpen(BuildContext context) =>
      MediaQuery.viewInsetsOf(context).bottom > 0;

  const RoleBottomNav({
    super.key,
    required this.items,
    required this.index,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    const barColor = Color(0xFF111111);
    const active = AppColors.primaryLight;
    final centerIndex = items.indexWhere((e) => e.center);
    final side = [
      for (var i = 0; i < items.length; i++)
        if (!items[i].center) i,
    ];
    final split = side.length <= 1 ? 0 : (side.length / 2).floor();
    final left = side.sublist(0, split);
    final right = side.sublist(split);

    Widget slot(int i) => NavItem(
          icon: items[i].icon,
          label: items[i].label,
          badge: items[i].badge,
          selected: index == i,
          activeColor: active,
          onTap: () {
            HapticFeedback.selectionClick();
            onTap(i);
          },
        );

    return ColoredBox(
      color: barColor,
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 72,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.bottomCenter,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Row(
                      children: [for (final i in left) slot(i)],
                    ),
                  ),
                  if (centerIndex >= 0) const SizedBox(width: 72),
                  Expanded(
                    child: Row(
                      children: [for (final i in right) slot(i)],
                    ),
                  ),
                ],
              ),
              if (centerIndex >= 0)
                Positioned(
                  top: -18,
                  child: GestureDetector(
                    onTap: () {
                      HapticFeedback.mediumImpact();
                      onTap(centerIndex);
                    },
                    child: Badge(
                      isLabelVisible: items[centerIndex].badge > 0,
                      label: Text('${items[centerIndex].badge}'),
                      child: Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: AppColors.primary,
                          border: Border.all(color: Colors.white, width: 3),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.primary.withValues(alpha: 0.45),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: items[centerIndex].centerAsset != null
                            ? Padding(
                                padding: const EdgeInsets.all(2),
                                child: SizedBox.expand(
                                  child: Image.asset(
                                    items[centerIndex].centerAsset!,
                                    fit: BoxFit.cover,
                                    gaplessPlayback: true,
                                    filterQuality: FilterQuality.high,
                                  ),
                                ),
                              )
                            : Icon(
                                items[centerIndex].icon,
                                color: Colors.white,
                                size: 28,
                              ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class NavItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final Color activeColor;
  final VoidCallback onTap;
  final int badge;

  const NavItem({
    super.key,
    required this.icon,
    required this.label,
    this.badge = 0,
    required this.selected,
    required this.activeColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = selected ? activeColor : Colors.white70;
    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Badge(
              isLabelVisible: badge > 0,
              backgroundColor: const Color(0xFFFFEB3B),
              textColor: Colors.black,
              padding: const EdgeInsets.symmetric(horizontal: 5),
              largeSize: 16,
              label: Text(
                badge > 99 ? '99+' : '$badge',
                style: const TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.w900,
                  height: 1.1,
                ),
              ),
              child: AnimatedScale(
                scale: selected ? 1.18 : 1,
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutBack,
                child: Icon(icon, color: color, size: 24),
              ),
            ),
            const SizedBox(height: 3),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'Century Gothic',
                fontSize: 10,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
