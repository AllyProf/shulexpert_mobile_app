import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/locale_provider.dart';
import '../theme/app_theme.dart';

/// Builds a local [DateTime] from API values `Y-m-d` and `H:i` (or `H:i:s`).
DateTime? parseEventTime(dynamic date, dynamic time, {int fallbackHour = 9}) {
  final rawDate = '${date ?? ''}'.trim();
  if (rawDate.isEmpty) return null;
  // Prefer date-only local parse so UTC midnight does not shift the day.
  final dateOnly = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(rawDate);
  late final int y, mo, day;
  if (dateOnly != null) {
    y = int.parse(dateOnly.group(1)!);
    mo = int.parse(dateOnly.group(2)!);
    day = int.parse(dateOnly.group(3)!);
  } else {
    final d = DateTime.tryParse(rawDate);
    if (d == null) return null;
    // Use calendar date in local wall-clock, not UTC components.
    final local = d.isUtc ? d.toLocal() : d;
    y = local.year;
    mo = local.month;
    day = local.day;
  }
  final parts = '${time ?? ''}'.trim().split(':');
  final h = int.tryParse(parts.isEmpty ? '' : parts.first) ?? fallbackHour;
  final m = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
  return DateTime(y, mo, day, h, m);
}

enum EventPhase { upcoming, live, ended }

/// Ticks every second and rebuilds with the remaining time.
class _Ticker extends StatefulWidget {
  final Widget Function(BuildContext context, Duration remaining, EventPhase p)
  builder;
  final DateTime start;
  final DateTime? end;

  const _Ticker({required this.builder, required this.start, this.end});

  @override
  State<_Ticker> createState() => _TickerState();
}

class _TickerState extends State<_Ticker> {
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final remaining = widget.start.difference(now);
    final end = widget.end ?? widget.start.add(const Duration(hours: 2));
    final phase = remaining > Duration.zero
        ? EventPhase.upcoming
        : (now.isBefore(end) ? EventPhase.live : EventPhase.ended);
    return widget.builder(context, remaining, phase);
  }
}

String _short(LocaleProvider l, Duration r) {
  final d = r.inDays;
  final h = r.inHours % 24;
  final m = r.inMinutes % 60;
  final s = r.inSeconds % 60;
  if (d > 0) {
    return l.t('Siku ${d}d ${h}h ${m}m', 'In ${d}d ${h}h ${m}m');
  }
  if (r.inHours > 0) {
    return l.t('Baada ya ${h}h ${m}m', 'In ${h}h ${m}m');
  }
  return l.t(
    'Baada ya ${m}m ${s.toString().padLeft(2, '0')}s',
    'In ${m}m ${s.toString().padLeft(2, '0')}s',
  );
}

/// Compact pill: "In 2d 3h 10m" / "Happening now" / "Ended".
class CountdownChip extends StatelessWidget {
  final DateTime start;
  final DateTime? end;

  /// Light chip for use on filled hero backgrounds.
  final bool onDark;

  const CountdownChip({
    super.key,
    required this.start,
    this.end,
    this.onDark = false,
  });

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    return _Ticker(
      start: start,
      end: end,
      builder: (context, remaining, phase) {
        late final Color color;
        late final String text;
        late final IconData icon;
        switch (phase) {
          case EventPhase.upcoming:
            color = remaining.inHours < 24
                ? const Color(0xFFEF6C00)
                : AppColors.primary;
            text = remaining.inMinutes < 1
                ? l.t('Inaanza sasa', 'Starting now')
                : _short(l, remaining);
            icon = remaining.inHours < 24
                ? Icons.warning_amber_rounded
                : Icons.timer_outlined;
          case EventPhase.live:
            color = AppColors.success;
            text = l.t('Inaendelea', 'Ongoing');
            icon = Icons.podcasts_rounded;
          case EventPhase.ended:
            color = AppColors.textSecondary;
            text = l.t('Imeisha', 'Ended');
            icon = Icons.check_rounded;
        }
        final fg = onDark ? Colors.white : color;
        final bg = onDark
            ? Colors.white.withValues(alpha: 0.18)
            : color.withValues(alpha: 0.10);
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 13, color: fg),
              const SizedBox(width: 4),
              Text(
                text,
                style: TextStyle(
                  fontFamily: 'Century Gothic',
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: fg,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Large days / hours / minutes / seconds countdown for the meeting page.
class CountdownBanner extends StatelessWidget {
  final DateTime start;
  final DateTime? end;

  const CountdownBanner({super.key, required this.start, this.end});

  Widget _unit(String value, String label) {
    return Expanded(
      child: Column(
        children: [
          Container(
            height: 54,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              value,
              style: const TextStyle(
                fontFamily: 'Century Gothic',
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: TextStyle(
              fontFamily: 'Century Gothic',
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: Colors.white.withValues(alpha: 0.85),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    return _Ticker(
      start: start,
      end: end,
      builder: (context, remaining, phase) {
        Widget content;
        if (phase == EventPhase.upcoming) {
          String two(int v) => v.toString().padLeft(2, '0');
          content = Row(
            children: [
              _unit(two(remaining.inDays), l.t('Siku', 'Days')),
              const SizedBox(width: 8),
              _unit(two(remaining.inHours % 24), l.t('Saa', 'Hours')),
              const SizedBox(width: 8),
              _unit(two(remaining.inMinutes % 60), l.t('Dakika', 'Min')),
              const SizedBox(width: 8),
              _unit(two(remaining.inSeconds % 60), l.t('Sekunde', 'Sec')),
            ],
          );
        } else {
          content = Row(
            children: [
              Icon(
                phase == EventPhase.live
                    ? Icons.podcasts_rounded
                    : Icons.check_circle_rounded,
                color: Colors.white,
                size: 28,
              ),
              const SizedBox(width: 12),
              Text(
                phase == EventPhase.live
                    ? l.t('Mkutano unaendelea sasa', 'Meeting is happening now')
                    : l.t('Mkutano umeisha', 'This meeting has ended'),
                style: const TextStyle(
                  fontFamily: 'Century Gothic',
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
            ],
          );
        }
        final color = phase == EventPhase.ended
            ? const Color(0xFF546E7A)
            : (phase == EventPhase.live
                  ? AppColors.success
                  : AppColors.primary);
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (phase == EventPhase.upcoming) ...[
                Text(
                  l.t('Mkutano unaanza baada ya', 'Meeting starts in'),
                  style: const TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 12),
              ],
              content,
            ],
          ),
        );
      },
    );
  }
}
