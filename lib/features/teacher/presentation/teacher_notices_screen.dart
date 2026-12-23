import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import '../../../core/widgets/skeleton.dart';
import '../../board/presentation/board_widgets.dart';
import '../data/teacher_api.dart';
import 'teacher_kit.dart' show titleOf;

/// Full-screen teacher notifications (same pattern as parent Notices).
class TeacherNoticesScreen extends StatefulWidget {
  final bool embedded;
  final VoidCallback? onBack;

  const TeacherNoticesScreen({
    super.key,
    this.embedded = false,
    this.onBack,
  });

  @override
  State<TeacherNoticesScreen> createState() => _TeacherNoticesScreenState();
}

class _TeacherNoticesScreenState extends State<TeacherNoticesScreen> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _items = const [];
  final Set<String> _readKeys = {};

  String _key(Map<String, dynamic> n) =>
      '${n['source'] ?? n['type'] ?? ''}:${n['notificationID'] ?? n['id'] ?? n['title']}';

  bool _isUnread(Map<String, dynamic> n) {
    if (_readKeys.contains(_key(n))) return false;
    if (n['is_read'] == true || n['is_viewed'] == true) return false;
    return true;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _load();
      if (!mounted) return;
      await _markAllRead(silent: true);
    });
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await context.read<TeacherApi>().dashboard();
      final data = asMap(res['data'] ?? res);
      final list = [
        ...asMaps(data['rejection_notifications']),
        ...asMaps(data['notifications']),
      ];
      if (!mounted) return;
      setState(() {
        _items = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = friendlyError(e);
      });
    }
  }

  Future<void> _markAllRead({bool silent = false}) async {
    final locale = context.read<LocaleProvider>();
    final unread = _items.where(_isUnread).toList();
    if (unread.isEmpty) return;
    setState(() {
      for (final n in unread) {
        _readKeys.add(_key(n));
      }
    });
    try {
      await context.read<TeacherApi>().markAllNotificationsRead();
      if (!mounted || silent) return;
      showAppToast(
        context,
        locale.t('Zote zimesomwa', 'All marked as read'),
      );
    } catch (e) {
      if (!mounted || silent) return;
      showAppToast(context, friendlyError(e), error: true);
    }
  }

  Future<void> _openItem(Map<String, dynamic> n) async {
    final id = n['notificationID'] ?? n['id'];
    if (id != null && _isUnread(n)) {
      setState(() => _readKeys.add(_key(n)));
      try {
        await context.read<TeacherApi>().markNotificationRead(
          id: id,
          source: s(n['source'] ?? n['type']),
        );
      } catch (_) {}
    }
    if (!mounted) return;
    final route = _routeFor(n);
    if (route != null) context.push(route);
  }

  String? _routeFor(Map<String, dynamic> n) {
    final hay =
        '${n['event'] ?? ''} ${n['source'] ?? ''} ${n['type'] ?? ''} ${n['title'] ?? ''} ${n['message'] ?? ''} ${n['screen'] ?? ''}'
            .toLowerCase();
    if (hay.contains('result_entry') ||
        hay.contains('add_results') ||
        hay.contains('add-results')) {
      return '/teacher/assignments';
    }
    if (hay.contains('result') || hay.contains('approval')) {
      return '/teacher/exams/result-approvals';
    }
    if (hay.contains('paper')) return '/teacher/exams/approvals';
    if (hay.contains('permission')) return '/teacher/permissions';
    if (hay.contains('duty')) return '/teacher/m/duty-book';
    if (hay.contains('session')) return '/teacher/sessions';
    if (hay.contains('goal')) return '/teacher/m/goals';
    return null;
  }

  IconData _iconFor(String type) {
    final t = type.toLowerCase();
    if (t.contains('result') || t.contains('exam')) {
      return Icons.assignment_turned_in_rounded;
    }
    if (t.contains('paper')) return Icons.description_rounded;
    if (t.contains('permission')) return Icons.assignment_ind_rounded;
    if (t.contains('duty')) return Icons.shield_rounded;
    return Icons.notifications_active_rounded;
  }

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleProvider>();
    final unread = _items.where(_isUnread).length;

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
            onPressed: () => _markAllRead(),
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
      body: _loading
          ? const SkeletonList()
          : RefreshIndicator(
              color: AppColors.primary,
              onRefresh: _load,
              child: _items.isEmpty
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        SizedBox(
                          height: MediaQuery.of(context).size.height * 0.55,
                          child: AppEmptyState(
                            title: _error ??
                                locale.t('Hakuna arifa', 'No notifications'),
                            subtitle: locale.t(
                              'Arifa za mwalimu zitaonekana hapa.',
                              'Teacher alerts will appear here.',
                            ),
                          ),
                        ),
                      ],
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                      itemCount: _items.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, i) {
                        final n = _items[i];
                        final isUnread = _isUnread(n);
                        final type = s(n['type'] ?? n['source']);
                        final title = titleOf(n).isNotEmpty
                            ? titleOf(n)
                            : locale.t('Arifa', 'Notification');
                        final body = s(n['message']).isNotEmpty
                            ? s(n['message'])
                            : s(n['rejection_reason']);
                        final time = s(n['time_ago'] ?? n['created_at']);
                        final palette = context.palette;
                        final accent = isUnread
                            ? AppColors.primary
                            : AppColors.success;

                        return Material(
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
                            onTap: () => _openItem(n),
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
                                          title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontFamily: 'Century Gothic',
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w700,
                                            color: palette.text,
                                          ),
                                        ),
                                        if (body.isNotEmpty ||
                                            time.isNotEmpty) ...[
                                          const SizedBox(height: 2),
                                          Text(
                                            [
                                              if (body.isNotEmpty) body,
                                              if (time.isNotEmpty) time,
                                            ].join(' · '),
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
