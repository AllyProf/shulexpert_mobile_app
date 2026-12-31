import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/l10n/locale_provider.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_feedback.dart';
import '../../../../core/widgets/language_picker_sheet.dart';
import '../../../../core/widgets/pressable.dart';
import '../../../../core/widgets/school_logo_avatar.dart';
import '../../../auth/data/auth_provider.dart';
import '../../../parent/data/parent_provider.dart';

class HomeReminderBar extends StatelessWidget {
  final String title;
  final String countdown;
  final String actionLabel;
  final VoidCallback? onAction;

  const HomeReminderBar({
    super.key,
    required this.title,
    required this.countdown,
    required this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xFF2A1208),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
          child: Row(
            children: [
              const Icon(
                Icons.workspace_premium_rounded,
                color: AppColors.primaryLight,
                size: 18,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  countdown,
                  style: const TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
              TextButton(
                onPressed: onAction,
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.primaryLight,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  actionLabel,
                  style: const TextStyle(
                    fontFamily: 'Century Gothic',
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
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

/// Header elements from POS image:
/// Row 1 — profile avatar + support / language / notifications
/// Row 2 — ShuleXpert title + name / campus under it
class HomeProfileBar extends StatelessWidget {
  final VoidCallback? onContextTap;
  final int unread;
  final String? subtitle;
  final String? photoUrl;
  final VoidCallback? onBellTap;

  const HomeProfileBar({
    super.key,
    this.onContextTap,
    this.unread = 0,
    this.subtitle,
    this.photoUrl,
    this.onBellTap,
  });

  static const _supportPhone = '+255749719998';

  Future<void> _callSupport(BuildContext context) async {
    final locale = context.read<LocaleProvider>();
    final ok = await launchUrl(Uri(scheme: 'tel', path: _supportPhone));
    if (!ok && context.mounted) {
      showAppToast(
        context,
        locale.t('Piga +255 749 719 998', 'Call +255 749 719 998'),
        error: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final locale = context.watch<LocaleProvider>();

    return ColoredBox(
      color: AppColors.primary,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 6, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                GestureDetector(
                  onTap: onContextTap ?? () => context.push('/account'),
                  child: Builder(
                    builder: (_) {
                      final url = (photoUrl ?? auth.photo)?.trim();
                      return SchoolLogoAvatar(
                        logoUrl: (url == null || url.isEmpty) ? null : url,
                        size: 42,
                        background: Colors.white,
                        fallback: Icon(
                          Icons.person,
                          color: Colors.grey.shade400,
                          size: 22,
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        auth.userName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'Century Gothic',
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle ?? locale.t('Mzazi', 'Parent'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Century Gothic',
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Colors.white.withValues(alpha: 0.9),
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 36,
                    minHeight: 36,
                  ),
                  tooltip: locale.t('Msaada', 'Support'),
                  onPressed: () => _callSupport(context),
                  icon: const Icon(
                    Icons.headset_mic_outlined,
                    color: Colors.white,
                    size: 22,
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 36,
                    minHeight: 36,
                  ),
                  onPressed: () => showLanguagePickerSheet(context),
                  icon: Text(
                    locale.isSwahili ? '🇹🇿' : '🇬🇧',
                    style: const TextStyle(fontSize: 17),
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 36,
                    minHeight: 36,
                  ),
                  onPressed:
                      onBellTap ??
                      () {
                        context.read<ParentProvider>().markAllRead();
                        context.push('/notices');
                      },
                  icon: Badge(
                    isLabelVisible: unread > 0,
                    backgroundColor: const Color(0xFFFFEB3B),
                    textColor: Colors.black,
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    largeSize: 18,
                    label: Text(
                      unread > 99 ? '99+' : '$unread',
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                        height: 1.1,
                      ),
                    ),
                    child: const Icon(
                      Icons.notifications_none,
                      color: Colors.white,
                      size: 22,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text(
                    _greetingLine(locale, auth.userName),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: 'Century Gothic',
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                      height: 1.1,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: Material(
                    color: Colors.white.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(20),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () => context.push('/dictionary'),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.menu_book_rounded,
                              color: Colors.white,
                              size: 16,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              locale.t('Kamusi', 'Dictionary'),
                              style: const TextStyle(
                                fontFamily: 'Century Gothic',
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _greetingLine(LocaleProvider locale, String name) {
    final hour = DateTime.now().hour;
    final first = name.trim().split(RegExp(r'\s+')).first;
    if (hour < 12) {
      return locale.t(
        'Habari za asubuhi, $first ☀️',
        'Good morning, $first ☀️',
      );
    }
    if (hour < 17) {
      return locale.t(
        'Habari za mchana, $first 👋',
        'Good afternoon, $first 👋',
      );
    }
    return locale.t('Habari za jioni, $first 🌙', 'Good evening, $first 🌙');
  }
}

class HomeQuickCard extends StatelessWidget {
  final List<(IconData, String, VoidCallback)> items;

  const HomeQuickCard({super.key, required this.items});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: p.border, width: 0.8),
        boxShadow: p.isDark
            ? const []
            : const [
                BoxShadow(
                  color: Color(0x0A101828),
                  blurRadius: 12,
                  offset: Offset(0, 4),
                ),
              ],
      ),
      child: Row(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) Container(width: 0.8, height: 40, color: p.divider),
            Expanded(
              child: InkWell(
                onTap: () {
                  HapticFeedback.selectionClick();
                  items[i].$3();
                },
                borderRadius: BorderRadius.circular(18),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Column(
                    children: [
                      Icon(items[i].$1, size: 24, color: p.text),
                      const SizedBox(height: 4),
                      Text(
                        items[i].$2,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: 'Century Gothic',
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: p.text,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class HomeAdviceCard extends StatelessWidget {
  final String title;
  final String message;
  final String more;
  final VoidCallback? onTap;
  final String? detail;
  final Widget? extra;
  final IconData icon;
  final Color accent;

  const HomeAdviceCard({
    super.key,
    required this.title,
    required this.message,
    required this.more,
    this.onTap,
    this.detail,
    this.extra,
    this.icon = Icons.warning_amber_rounded,
    this.accent = const Color(0xFFD97706),
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Material(
      color: palette.card,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: accent.withValues(alpha: 0.55)),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: accent, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: accent,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      message,
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: palette.text,
                        height: 1.3,
                      ),
                    ),
                    if (detail != null && detail!.trim().isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        detail!,
                        style: TextStyle(
                          fontFamily: 'Century Gothic',
                          fontSize: 12,
                          color: palette.muted,
                        ),
                      ),
                    ],
                    if (extra != null) ...[const SizedBox(height: 6), extra!],
                    const SizedBox(height: 4),
                    Text(
                      more,
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 12,
                        color: palette.muted,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: palette.muted),
            ],
          ),
        ),
      ),
    );
  }
}

/// Compact filled hero (lesson-plans style) for upcoming / live session.
class HomeSessionHero extends StatelessWidget {
  final String title;
  final String subtitle;
  final String detail;
  final String actionLabel;
  final Widget? trailing;
  final VoidCallback? onAction;
  final IconData icon;
  final Color color;

  const HomeSessionHero({
    super.key,
    required this.title,
    required this.subtitle,
    required this.detail,
    required this.actionLabel,
    this.trailing,
    this.onAction,
    this.icon = Icons.warning_amber_rounded,
    this.color = AppColors.primary,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onAction,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Icon(
                      icon,
                      size: 17,
                      color: Colors.white.withValues(alpha: 0.95),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontFamily: 'Century Gothic',
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                            if (detail.isNotEmpty) ...[
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  detail,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.end,
                                  style: TextStyle(
                                    fontFamily: 'Century Gothic',
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white.withValues(alpha: 0.88),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        if (subtitle.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(
                            subtitle,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'Century Gothic',
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              height: 1.25,
                              color: Colors.white.withValues(alpha: 0.92),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  if (trailing != null) ...[
                    trailing!,
                    const SizedBox(width: 8),
                  ],
                  const Spacer(),
                  Container(
                    height: 30,
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      actionLabel,
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: color,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class HomeTodayMetrics extends StatelessWidget {
  /// icon, color, label, value, optional route
  final List<(IconData, Color, String, String, String?)> items;

  const HomeTodayMetrics({super.key, required this.items});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: items[i].$5 == null
                  ? null
                  : () => context.push(items[i].$5!),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  children: [
                    Container(
                      width: 54,
                      height: 54,
                      decoration: BoxDecoration(
                        color: items[i].$2,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(items[i].$1, color: Colors.white, size: 24),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      items[i].$3,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      items[i].$4,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// Service card with the same look as the ones on the teacher home.
class _ServiceTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final int badge;
  final Duration delay;
  final VoidCallback onTap;

  /// Draws a visible card. The plain tile has the page colour in light mode,
  /// so its empty inside looks like a gap between the services.
  final bool card;

  const _ServiceTile({
    required this.icon,
    required this.color,
    required this.label,
    required this.delay,
    required this.onTap,
    this.badge = 0,
    this.card = false,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Pressable(
      delay: delay,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(4, 6, 4, 4),
        decoration: BoxDecoration(
          color: card ? palette.card : palette.chip,
          borderRadius: BorderRadius.circular(14),
          border: card ? Border.all(color: palette.border) : null,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Badge(
              isLabelVisible: badge > 0,
              label: Text(badge > 99 ? '99+' : '$badge'),
              child: Icon(icon, color: color, size: 24),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'Century Gothic',
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: palette.text,
                height: 1.1,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// Same measurements as the teacher home services.
const _serviceCols = 4;
const _serviceGap = 6.0;
const _serviceAspect = 0.92;
const _serviceGrid = SliverGridDelegateWithFixedCrossAxisCount(
  crossAxisCount: _serviceCols,
  mainAxisSpacing: _serviceGap,
  crossAxisSpacing: _serviceGap,
  childAspectRatio: _serviceAspect,
);

/// Services pager like the teacher home: 4 columns × 3 rows with page dots.
class HomeServicesGrid extends StatefulWidget {
  final List<(IconData, Color, String, String)> items;

  /// Badge counts aligned with [items]. 0 or missing = no badge.
  final List<int> badges;

  /// Visible cards that are only as tall as their icon and two-line name.
  final bool cards;

  const HomeServicesGrid({
    super.key,
    required this.items,
    this.badges = const [],
    this.cards = false,
  });

  @override
  State<HomeServicesGrid> createState() => _HomeServicesGridState();
}

class _HomeServicesGridState extends State<HomeServicesGrid> {
  static const _maxRows = 3;
  static const _perPage = _serviceCols * _maxRows;
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final count = widget.items.length;
    final pages = (count / _perPage).ceil().clamp(1, 99);
    // Fewer services take fewer rows, so no empty space is left below.
    final rows = (count / _serviceCols).ceil().clamp(1, _maxRows);
    return LayoutBuilder(
      builder: (context, constraints) {
        final cellW =
            (constraints.maxWidth - _serviceGap * (_serviceCols - 1)) /
            _serviceCols;
        // Icon, padding and border, then two lines of text at the user's size.
        final cellH = widget.cards
            ? 42 + MediaQuery.textScalerOf(context).scale(10) * 1.1 * 2
            : cellW / _serviceAspect;
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: cellH * rows + _serviceGap * (rows - 1),
              child: PageView.builder(
                itemCount: pages,
                onPageChanged: (i) => setState(() => _page = i),
                itemBuilder: (_, page) {
                  final start = page * _perPage;
                  final slice = widget.items
                      .skip(start)
                      .take(_perPage)
                      .toList();
                  return GridView.builder(
                    physics: const NeverScrollableScrollPhysics(),
                    padding: EdgeInsets.zero,
                    itemCount: slice.length,
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: _serviceCols,
                      mainAxisSpacing: _serviceGap,
                      crossAxisSpacing: _serviceGap,
                      mainAxisExtent: cellH,
                    ),
                    itemBuilder: (context, i) {
                      final item = slice[i];
                      final n = start + i;
                      return _ServiceTile(
                        icon: item.$1,
                        color: item.$2,
                        label: item.$3,
                        badge: n < widget.badges.length ? widget.badges[n] : 0,
                        card: widget.cards,
                        delay: Duration(milliseconds: 30 * i),
                        onTap: () => context.push(item.$4),
                      );
                    },
                  );
                },
              ),
            ),
            if (pages > 1) ...[
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < pages; i++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      width: i == _page ? 16 : 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: i == _page
                            ? AppColors.primary
                            : AppColors.divider,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                ],
              ),
            ],
          ],
        );
      },
    );
  }
}

/// Same 4-column services card grid as [HomeServicesGrid], powered by tap
/// callbacks instead of GoRouter route strings.
class HomeServicesActionGrid extends StatelessWidget {
  final List<(IconData, Color, String, VoidCallback)> items;

  const HomeServicesActionGrid({super.key, required this.items});

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      itemCount: items.length,
      gridDelegate: _serviceGrid,
      itemBuilder: (context, i) {
        final item = items[i];
        return _ServiceTile(
          icon: item.$1,
          color: item.$2,
          label: item.$3,
          delay: Duration(milliseconds: 30 * i),
          onTap: item.$4,
        );
      },
    );
  }
}
