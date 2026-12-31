import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/l10n/locale_provider.dart';
import '../../../core/utils/relative_time.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/system_alerts_strip.dart';
import '../../auth/data/auth_provider.dart';
import '../../parent/data/parent_alerts.dart';
import '../../parent/data/parent_nav.dart';
import '../../parent/data/parent_provider.dart';
import 'widgets/home_chrome.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<ParentProvider>().loadHome();
      context.read<AuthProvider>().refreshParentProfile();
    });
  }

  String _stat(
    Map<String, dynamic>? stats,
    List<String> keys, [
    String fallback = '—',
  ]) {
    if (stats == null) return fallback;
    for (final key in keys) {
      final v = stats[key];
      if (v != null && '$v'.isNotEmpty) return '$v';
    }
    return fallback;
  }

  String _routeForAlert(Map<String, dynamic> n) {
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
    if (hay.contains('past_paper') ||
        hay.contains('past paper') ||
        hay.contains('past_paper_uploaded')) {
      return '/parent-past-papers';
    }
    if (hay.contains('note') || hay.contains('note_uploaded')) {
      return '/parent-notes';
    }
    if (hay.contains('permission') || hay.contains('permission_decision')) {
      return '/parent-permissions';
    }
    if (hay.contains('fee_control') ||
        hay.contains('fee_debt') ||
        hay.contains('fee alert')) {
      return '/fees';
    }
    if (hay.contains('fee') || hay.contains('payment') || hay.contains('ada')) {
      return '/parent-payments';
    }
    if (hay.contains('attendance') || hay.contains('mahudhurio')) {
      return '/attendance';
    }
    if (hay.contains('transport')) return '/notices';
    if (hay.contains('announcement')) return '/parent-announcements';
    return '/notices';
  }

  (IconData, Color) _styleForAlert(Map<String, dynamic> n, bool isUnread) {
    final t =
        '${n['event'] ?? ''} ${n['type'] ?? ''} ${n['source'] ?? ''} ${n['screen'] ?? ''} ${n['title'] ?? ''}'
            .toLowerCase();
    if (t.contains('exam') ||
        t.contains('result') ||
        t.contains('published') ||
        t.contains('matokeo')) {
      return (Icons.assignment_turned_in_rounded, const Color(0xFF1565C0));
    }
    if (t.contains('report')) {
      return (Icons.description_rounded, const Color(0xFF6A1B9A));
    }
    if (t.contains('package')) {
      return (Icons.inventory_2_rounded, const Color(0xFFEF6C00));
    }
    if (t.contains('note')) {
      return (Icons.sticky_note_2_rounded, const Color(0xFF00897B));
    }
    if (t.contains('paper')) {
      return (Icons.history_edu_rounded, const Color(0xFF455A64));
    }
    if (t.contains('fee') || t.contains('payment') || t.contains('ada')) {
      return (Icons.payments_rounded, const Color(0xFF2E7D32));
    }
    if (t.contains('permission')) {
      return (Icons.assignment_ind_rounded, const Color(0xFF6A1B9A));
    }
    if (t.contains('attendance') || t.contains('mahudhurio')) {
      return (Icons.fact_check_rounded, const Color(0xFF00897B));
    }
    return (
      Icons.notifications_active_rounded,
      isUnread ? AppColors.primary : AppColors.success,
    );
  }

  Future<void> _openAlert(BuildContext context, Map<String, dynamic> n) async {
    final parent = context.read<ParentProvider>();
    final id = n['id'];
    final source = '${n['source'] ?? 'all'}';
    if (id != null) {
      parent.markOneRead(source: source, id: id).catchError((_) {});
    }
    if (!context.mounted) return;
    final open = n['open'] is Map ? n['open'] : null;
    context.push(_routeForAlert(n), extra: open);
  }

  void _openUpdate(BuildContext context, Map<String, dynamic> update) {
    context.read<ParentProvider>().hideUpdates([update]);
    // Announcements keep their own read state on the announcements screen.
    if (update['source'] == 'announcement') {
      context.push('/parent-announcements');
      return;
    }
    _openAlert(context, update);
  }

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleProvider>();
    final auth = context.watch<AuthProvider>();
    final parent = context.watch<ParentProvider>();
    final dash = parent.dashboard;
    final statistics =
        (dash?['statistics'] as Map?)?.cast<String, dynamic>() ?? {};
    final students = dash?['students'] is List
        ? (dash!['students'] as List)
              .whereType<Map>()
              .map((e) => e.cast<String, dynamic>())
              .toList()
        : auth.children;
    final resultCards = parent.resultCards;
    final notifications = parent.homeAlerts;

    double? avgAttendance;
    if (students.isNotEmpty) {
      final rates = <double>[];
      for (final s in students) {
        final rate =
            s['attendance_percentage'] ??
            s['attendance_rate'] ??
            (s['stats'] is Map ? (s['stats'] as Map)['attendance_rate'] : null);
        final parsed = double.tryParse('$rate');
        if (parsed != null) rates.add(parsed);
      }
      if (rates.isNotEmpty) {
        avgAttendance = rates.reduce((a, b) => a + b) / rates.length;
      }
    }

    final updates = parent.newUpdates;
    final alertCount = parent.unread;

    final today = [
      (
        Icons.child_care_rounded,
        AppColors.primary,
        locale.t('Watoto', 'Children'),
        _stat(statistics, [
          'total_students',
          'active_students',
        ], '${auth.children.length}'),
        '/students',
      ),
      (
        Icons.fact_check_rounded,
        const Color(0xFF2E7D32),
        locale.t('Mahudhurio', 'Attendance'),
        avgAttendance == null ? '—' : '${avgAttendance.toStringAsFixed(0)}%',
        '/attendance',
      ),
      (
        Icons.notifications_rounded,
        AppColors.primaryLight,
        locale.t('Arifa', 'Alerts'),
        '$alertCount',
        '/notices',
      ),
      (
        Icons.assignment_turned_in_rounded,
        const Color(0xFF1565C0),
        locale.t('Matokeo', 'Results'),
        parent.unreadResults > 0
            ? '${parent.unreadResults}'
            : '${resultCards.length}',
        '/parent-results',
      ),
    ];

    final services = [
      (
        Icons.assignment_turned_in_rounded,
        const Color(0xFF1565C0),
        locale.t('Matokeo', 'Exam results'),
        '/parent-results',
      ),
      (
        Icons.description_rounded,
        const Color(0xFF6A1B9A),
        locale.t('Ripoti', 'Report'),
        '/parent-report',
      ),
      (
        Icons.fact_check_rounded,
        const Color(0xFF00897B),
        locale.t('Mahudhurio', 'Attendance'),
        '/attendance',
      ),
      (
        Icons.fingerprint_rounded,
        const Color(0xFF455A64),
        locale.t('Vidole', 'Fingerprints'),
        '/parent-fingerprint',
      ),
      (
        Icons.menu_book_rounded,
        const Color(0xFF7E57C2),
        locale.t('Masomo', 'Subjects'),
        '/parent-subjects',
      ),
      (
        Icons.edit_note_rounded,
        const Color(0xFF00897B),
        locale.t('Daftari langu', 'My Notebook'),
        '/notebook',
      ),
      (
        Icons.inventory_2_rounded,
        const Color(0xFFEF6C00),
        locale.t('Package', 'Package'),
        '/parent-home-packages',
      ),
      (
        Icons.sticky_note_2_rounded,
        const Color(0xFF00897B),
        locale.t('Notes', 'Notes'),
        '/parent-notes',
      ),
      (
        Icons.payment_rounded,
        AppColors.primary,
        locale.t('Lipa', 'Make payment'),
        '/parent-payments',
      ),
      (
        Icons.assignment_ind_rounded,
        const Color(0xFF6A1B9A),
        locale.t('Ruhusa', 'Permissions'),
        '/parent-permissions',
      ),
      (
        Icons.account_balance_wallet_rounded,
        const Color(0xFFC62828),
        locale.t('Ada', 'Fees'),
        '/fees',
      ),
      (
        Icons.history_edu_rounded,
        const Color(0xFF455A64),
        locale.t('Past papers', 'Past papers'),
        '/parent-past-papers',
      ),
    ];

    final quick = [
      (
        Icons.assignment_turned_in_outlined,
        locale.t('Matokeo', 'Results'),
        () => context.push('/parent-results'),
      ),
      (
        Icons.fact_check_outlined,
        locale.t('Mahudhurio', 'Attendance'),
        () => context.push('/attendance'),
      ),
      (
        Icons.payments_outlined,
        locale.t('Malipo', 'Payments'),
        () => context.push('/parent-payments'),
      ),
    ];

    final palette = context.palette;
    return Scaffold(
      backgroundColor: palette.header,
      body: Column(
        children: [
          SafeArea(bottom: false, child: HomeProfileBar(unread: parent.unread)),
          Expanded(
            child: Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: palette.page,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(28),
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: RefreshIndicator(
                color: AppColors.primary,
                onRefresh: () async {
                  final auth = context.read<AuthProvider>();
                  final parent = context.read<ParentProvider>();
                  await auth.refreshParentProfile();
                  await parent.loadHome();
                },
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 18, 16, 110),
                  children: [
                    if (parent.loadingDashboard)
                      const Padding(
                        padding: EdgeInsets.only(bottom: 12),
                        child: LinearProgressIndicator(
                          color: AppColors.primary,
                          minHeight: 2,
                        ),
                      ),
                    if (parent.error != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text(
                          parent.error!,
                          style: const TextStyle(color: AppColors.error),
                        ),
                      ),
                    const SystemAlertsStrip(),
                    HomeQuickCard(items: quick),
                    if (updates.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      _SchoolUpdatesCard(
                        updates: updates,
                        icon: _styleForAlert(updates.first, true).$1,
                        onOpen: () => _openUpdate(context, updates.first),
                        onDismiss: () => parent.hideUpdates(updates),
                      ),
                    ],
                    if (notifications.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Text(
                            locale.t('Arifa zote', 'All alerts'),
                            style: TextStyle(
                              fontFamily: 'Century Gothic',
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: palette.isDark
                                  ? palette.text
                                  : Colors.black,
                            ),
                          ),
                          const Spacer(),
                          TextButton(
                            onPressed: () => context.push('/notices'),
                            style: TextButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 4,
                              ),
                            ),
                            child: Text(
                              locale.t('Angalia zote', 'See all'),
                              style: const TextStyle(
                                fontFamily: 'Century Gothic',
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                color: AppColors.primary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      for (final n in notifications.take(3))
                        Builder(
                          builder: (context) {
                            final isUnread =
                                n['is_viewed'] == false ||
                                n['is_read'] == false;
                            final (icon, accent) = _styleForAlert(n, isUnread);
                            final ink = palette.isDark
                                ? palette.text
                                : Colors.black;
                            final detail = '${n['message'] ?? n['body'] ?? ''}'
                                .trim();
                            final stamp =
                                n['created_at_raw'] ??
                                n['created_at'] ??
                                n['date'] ??
                                n['time_ago'];
                            final time = isUpcomingExamAlert(n)
                                ? shortDate(stamp, swahili: locale.isSwahili)
                                : relativeTime(
                                    stamp,
                                    swahili: locale.isSwahili,
                                  );
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Material(
                                color: palette.card,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                  side: BorderSide(
                                    color: palette.border,
                                    width: 0.8,
                                  ),
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: InkWell(
                                  onTap: () => _openAlert(context, n),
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
                                            color: accent.withValues(
                                              alpha: 0.12,
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              10,
                                            ),
                                          ),
                                          child: Icon(
                                            icon,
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
                                                '${n['title'] ?? locale.t('Arifa', 'Alert')}',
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
                                              if (detail.isNotEmpty) ...[
                                                const SizedBox(height: 2),
                                                Text(
                                                  detail,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontFamily:
                                                        'Century Gothic',
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w600,
                                                    color: palette.muted,
                                                  ),
                                                ),
                                              ],
                                              if (time.isNotEmpty) ...[
                                                const SizedBox(height: 2),
                                                Text(
                                                  time,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontFamily:
                                                        'Century Gothic',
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
                                            margin: const EdgeInsets.only(
                                              right: 6,
                                            ),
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
                              ),
                            );
                          },
                        ),
                    ],
                    const SizedBox(height: 18),
                    Text(
                      locale.t('Muhtasari', 'Overview'),
                      style: const TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 12),
                    HomeServicesGrid(items: services),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Newest unread school update. Shown only while there is something new;
/// swiping hides the current ones and the next new update brings it back.
class _SchoolUpdatesCard extends StatelessWidget {
  final List<Map<String, dynamic>> updates;
  final IconData icon;
  final VoidCallback onOpen;
  final VoidCallback onDismiss;

  const _SchoolUpdatesCard({
    required this.updates,
    required this.icon,
    required this.onOpen,
    required this.onDismiss,
  });

  static const _green = Color(0xFF2E7D32);

  TextStyle _style(double size, FontWeight weight, [double alpha = 1]) =>
      TextStyle(
        fontFamily: 'Century Gothic',
        fontSize: size,
        fontWeight: weight,
        color: Colors.white.withValues(alpha: alpha),
        height: 1.3,
      );

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleProvider>();
    final update = updates.first;
    final heading = locale.t('Habari mpya za shule', 'New school updates');
    final title = '${update['title'] ?? ''}'.trim();
    final message = '${update['message'] ?? update['body'] ?? ''}'
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    final stamp = update['created_at_raw'] ?? update['created_at'];
    final time = isUpcomingExamAlert(update)
        ? shortDate(stamp, swahili: locale.isSwahili)
        : relativeTime(stamp, swahili: locale.isSwahili);

    return Dismissible(
      key: ValueKey('school-update-${updateKey(update)}'),
      direction: DismissDirection.endToStart,
      onDismissed: (_) => onDismiss(),
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 16),
        decoration: BoxDecoration(
          color: const Color(0xFF1B5E20),
          borderRadius: BorderRadius.circular(14),
        ),
        child: const Icon(Icons.close_rounded, color: Colors.white),
      ),
      child: Material(
        color: _green,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onOpen,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 11, 10, 11),
            child: Row(
              children: [
                Icon(icon, size: 20, color: Colors.white),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        updates.length > 1
                            ? '$heading (${updates.length})'
                            : heading,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _style(11, FontWeight.w600, 0.85),
                      ),
                      if (title.isNotEmpty)
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: _style(13.5, FontWeight.w800),
                        ),
                      if (message.isNotEmpty)
                        Text(
                          message,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: _style(11.5, FontWeight.w600, 0.9),
                        ),
                      if (time.isNotEmpty)
                        Text(
                          time,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: _style(11, FontWeight.w600, 0.8),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  height: 30,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    locale.t('Fungua', 'Open'),
                    style: const TextStyle(
                      fontFamily: 'Century Gothic',
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: _green,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
