import 'package:flutter/material.dart';

import '../../../core/widgets/skeleton.dart';

import '../../../core/api/api_exception.dart';

import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/l10n/locale_provider.dart';
import '../../../core/utils/relative_time.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import '../../parent/data/parent_nav.dart';
import '../../parent/data/parent_provider.dart';

class NoticesScreen extends StatefulWidget {
  final bool embedded;
  final VoidCallback? onBack;

  const NoticesScreen({super.key, this.embedded = false, this.onBack});

  @override
  State<NoticesScreen> createState() => _NoticesScreenState();
}

class _NoticesScreenState extends State<NoticesScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final parent = context.read<ParentProvider>();
      // Standalone /notices route (bell push) — clear badges on open.
      // Embedded Alerts tab is marked from MainShell when the tab is selected.
      if (!widget.embedded) {
        parent.markAllRead();
      } else {
        parent.loadNotifications();
      }
    });
  }

  String _routeFor(Map<String, dynamic> n) {
    final mapped = parentAppRoute(
      path: '${n['open_path'] ?? n['path'] ?? ''}',
      screen: '${n['screen'] ?? ''}',
      key: '${n['key'] ?? n['source'] ?? ''}',
    );
    if (mapped != '/parent-services') return mapped;
    final hay =
        '${n['event'] ?? ''} ${n['screen'] ?? ''} ${n['source'] ?? ''} ${n['type'] ?? ''} ${n['title'] ?? ''} ${n['message'] ?? ''}'
            .toLowerCase();
    if (hay.contains('result') ||
        hay.contains('exam') ||
        hay.contains('matokeo') ||
        hay.contains('result_published')) {
      return '/parent-results';
    }
    if (hay.contains('report') || hay.contains('report_published')) {
      return '/parent-report';
    }
    if (hay.contains('home_package') ||
        hay.contains('package') ||
        hay.contains('home_package_released')) {
      return '/parent-home-packages';
    }
    if (hay.contains('note') || hay.contains('note_uploaded')) {
      return '/parent-notes';
    }
    if (hay.contains('past_paper') ||
        hay.contains('past paper') ||
        hay.contains('past_paper_uploaded') ||
        hay.contains('paper')) {
      return '/parent-past-papers';
    }
    if (hay.contains('permission') || hay.contains('permission_decision')) {
      return '/parent-permissions';
    }
    if (hay.contains('fee_control') || hay.contains('fee_debt')) {
      return '/fees';
    }
    if (hay.contains('fee') || hay.contains('payment') || hay.contains('ada')) {
      return '/parent-payments';
    }
    if (hay.contains('attendance') || hay.contains('mahudhurio')) {
      return '/attendance';
    }
    return '/notices';
  }

  IconData _iconFor(String type) {
    final t = type.toLowerCase();
    if (t.contains('exam') || t.contains('result') || t.contains('published')) {
      return Icons.assignment_turned_in_rounded;
    }
    if (t.contains('report')) return Icons.description_rounded;
    if (t.contains('package')) return Icons.inventory_2_rounded;
    if (t.contains('note')) return Icons.sticky_note_2_rounded;
    if (t.contains('paper')) return Icons.history_edu_rounded;
    if (t.contains('fee') || t.contains('payment')) {
      return Icons.payments_rounded;
    }
    if (t.contains('permission')) return Icons.assignment_ind_rounded;
    return Icons.notifications_active_rounded;
  }

  Color _colorFor(String type, bool isUnread) {
    final t = type.toLowerCase();
    if (t.contains('exam') || t.contains('result') || t.contains('published')) {
      return const Color(0xFF1565C0);
    }
    if (t.contains('report')) return const Color(0xFF6A1B9A);
    if (t.contains('package')) return const Color(0xFFEF6C00);
    if (t.contains('note')) return const Color(0xFF00897B);
    if (t.contains('paper')) return const Color(0xFF455A64);
    if (t.contains('fee') || t.contains('payment')) {
      return const Color(0xFF2E7D32);
    }
    if (t.contains('permission')) return const Color(0xFF6A1B9A);
    return isUnread ? AppColors.primary : AppColors.success;
  }

  Future<void> _openItem(ParentProvider parent, Map<String, dynamic> n) async {
    final id = n['id'];
    final source = '${n['source'] ?? 'all'}';
    final wasUnread = n['is_viewed'] == false || n['is_read'] == false;
    if (id != null && wasUnread) {
      try {
        await parent.markOneRead(source: source, id: id);
      } catch (e) {
        if (!mounted) return;
        showAppToast(context, friendlyError(e), error: true);
      }
    }
    if (!mounted) return;
    final open = n['open'] is Map ? n['open'] : null;
    context.push(_routeFor(n), extra: open);
  }

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleProvider>();
    final parent = context.watch<ParentProvider>();
    final unread = parent.unread;

    return AppScreenScaffold(
      title: locale.t('Arifa', 'Notifications'),
      subtitle: unread > 0
          ? locale.t('$unread mpya', '$unread unread')
          : locale.t('Zote zimesomwa', 'All caught up'),
      showBack: !widget.embedded || widget.onBack != null,
      onBack: widget.onBack,
      actions: [
        if (unread > 0)
          TextButton(
            onPressed: () async {
              try {
                await parent.markAllRead();
                if (!context.mounted) return;
                showAppToast(
                  context,
                  locale.t('Zote zimesomwa', 'All marked as read'),
                );
              } catch (e) {
                if (!context.mounted) return;
                showAppToast(context, friendlyError(e), error: true);
              }
            },
            child: Text(
              locale.t('Soma zote', 'Mark all'),
              style: const TextStyle(
                fontFamily: 'Century Gothic',
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
      ],
      body: parent.loadingNotifications
          ? const SkeletonList()
          : RefreshIndicator(
              color: AppColors.primary,
              onRefresh: () => parent.loadNotifications(),
              child: parent.notifications.isEmpty
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        SizedBox(
                          height: MediaQuery.of(context).size.height * 0.55,
                          child: AppEmptyState(
                            title:
                                parent.error ??
                                locale.t('Hakuna arifa', 'No notifications'),
                            subtitle: locale.t(
                              'Utapata arifa hapa matokeo yanapotoka.',
                              'Alerts appear here when results are released.',
                            ),
                          ),
                        ),
                      ],
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                      itemCount: parent.notifications.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, i) {
                        final n = parent.notifications[i];
                        final isUnread =
                            n['is_viewed'] == false || n['is_read'] == false;
                        final type = '${n['type'] ?? n['source'] ?? ''}';
                        final accent = _colorFor(type, isUnread);
                        final message =
                            '${n['message'] ?? n['body'] ?? n['student_name'] ?? ''}'
                                .trim();
                        final time = relativeTime(
                          n['created_at_raw'] ??
                              n['created_at'] ??
                              n['date'] ??
                              n['time_ago'],
                          swahili: locale.isSwahili,
                        );
                        final palette = context.palette;
                        final ink = palette.isDark
                            ? palette.text
                            : Colors.black;
                        final sub = [
                          if (message.isNotEmpty) message,
                          if (time.isNotEmpty) time,
                        ].join(' · ');

                        return Material(
                          color: palette.card,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                            side: BorderSide(color: palette.border, width: 0.8),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: () => _openItem(parent, n),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 11,
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 36,
                                    height: 36,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: accent.withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Icon(
                                      _iconFor(type),
                                      color: accent,
                                      size: 18,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '${n['title'] ?? locale.t('Arifa', 'Notification')}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontFamily: 'Century Gothic',
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w700,
                                            color: ink,
                                            height: 1.2,
                                          ),
                                        ),
                                        if (sub.isNotEmpty) ...[
                                          const SizedBox(height: 2),
                                          Text(
                                            sub,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontFamily: 'Century Gothic',
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w600,
                                              color: palette.muted,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                  if (isUnread)
                                    Container(
                                      width: 7,
                                      height: 7,
                                      margin: const EdgeInsets.only(right: 6),
                                      decoration: BoxDecoration(
                                        color: accent,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                  Icon(
                                    Icons.chevron_right_rounded,
                                    color: palette.muted,
                                    size: 20,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
    );
  }
}
