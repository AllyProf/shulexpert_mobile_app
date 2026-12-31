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
  final String? statusMeta;
  final String? line2;
  final Widget? footer;
  final bool compact;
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
    this.statusMeta,
    this.line2,
    this.footer,
    this.compact = false,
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

    final pad = compact ? 12.0 : 14.0;
    final iconSize = compact ? 44.0 : 52.0;
    return Pressable(
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: pad, vertical: compact ? 10 : 14),
        decoration: BoxDecoration(
          color: palette.card,
          borderRadius: BorderRadius.circular(compact ? 16 : 18),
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
              width: iconSize,
              height: iconSize,
              decoration: BoxDecoration(
                color: iconBg ?? accent.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(compact ? 12 : 14),
              ),
              child: Icon(icon, color: accent, size: compact ? 22 : 26),
            ),
            const SizedBox(width: 12),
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
                      fontSize: compact ? 15 : 16,
                      fontWeight: FontWeight.w700,
                      color: palette.text,
                      height: 1.15,
                    ),
                  ),
                  if (details.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      details,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: compact ? 12 : 13,
                        color: palette.muted,
                        height: 1.15,
                      ),
                    ),
                  ],
                  if (line2 != null && line2!.trim().isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      line2!.trim(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: compact ? 12 : 13,
                        color: palette.muted,
                        height: 1.15,
                      ),
                    ),
                  ],
                  if (hasStatus) ...[
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(
                          statusIcon ?? Icons.check_circle_rounded,
                          size: 14,
                          color: ok,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            status!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'Century Gothic',
                              fontSize: compact ? 12 : 13,
                              fontWeight: FontWeight.w600,
                              color: ok,
                              height: 1.15,
                            ),
                          ),
                        ),
                        if (statusMeta != null &&
                            statusMeta!.trim().isNotEmpty) ...[
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              statusMeta!.trim(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.right,
                              style: TextStyle(
                                fontFamily: 'Century Gothic',
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: palette.muted,
                                height: 1.15,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                  if (footer != null) ...[const SizedBox(height: 6), footer!],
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
