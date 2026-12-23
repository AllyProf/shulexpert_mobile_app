import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'pressable.dart';

/// Clean list card: soft tinted icon tile, bold title, grey details, status row.
class AppListCard extends StatelessWidget {
  final IconData icon;
  final Color? iconColor;
  final Color? iconBg;
  final String title;
  final String? category;
  final String? meta;
  final String? status;
  final Color? statusColor;
  final IconData? statusIcon;
  final String? trailing;
  final Widget? footer;
  final VoidCallback? onTap;

  const AppListCard({
    super.key,
    required this.icon,
    required this.title,
    this.iconColor,
    this.iconBg,
    this.category,
    this.meta,
    this.status,
    this.statusColor,
    this.statusIcon,
    this.trailing,
    this.footer,
    this.onTap,
  });

  Color get _resolvedStatusColor {
    if (statusColor != null) return statusColor!;
    final s = (status ?? '').toLowerCase();
    if (s.contains('due') ||
        s.contains('deni') ||
        s.contains('unpaid') ||
        s.contains('warning') ||
        s.contains('haijalipwa')) {
      return AppColors.warning;
    }
    return AppColors.success;
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final accent = iconColor ?? AppColors.primary;
    final ok = _resolvedStatusColor;
    final details = [
      if (category != null && category!.trim().isNotEmpty) category!.trim(),
      if (meta != null && meta!.trim().isNotEmpty) meta!.trim(),
    ].join(' · ');
    final hasStatus = status != null && status!.isNotEmpty;

    return Pressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        decoration: BoxDecoration(
          color: palette.card,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: palette.border, width: 0.8),
          boxShadow: palette.isDark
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
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: iconBg ?? accent.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(icon, color: accent, size: 26),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Century Gothic',
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: palette.text,
                      height: 1.2,
                    ),
                  ),
                  if (details.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      details,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 13,
                        color: palette.muted,
                        height: 1.2,
                      ),
                    ),
                  ],
                  if (hasStatus) ...[
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(
                          statusIcon ?? Icons.check_circle_rounded,
                          size: 15,
                          color: ok,
                        ),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            status!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'Century Gothic',
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: ok,
                              height: 1.2,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (footer != null) ...[const SizedBox(height: 8), footer!],
                ],
              ),
            ),
            if (trailing != null && trailing!.isNotEmpty) ...[
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 96),
                child: Text(
                  trailing!,
                  textAlign: TextAlign.right,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: AppColors.primary,
                  ),
                ),
              ),
            ],
            if (onTap != null && (trailing == null || trailing!.isEmpty))
              Icon(
                Icons.chevron_right_rounded,
                color: palette.muted,
                size: 22,
              ),
          ],
        ),
      ),
    );
  }
}
