import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import '../../../core/widgets/skeleton.dart';
import '../../board/presentation/board_widgets.dart';
import '../../parent/data/parent_api.dart';
import '../../parent/data/parent_provider.dart';
import '../../teacher/data/teacher_api.dart';
import '../../teacher/data/teacher_provider.dart';
import '../../teacher/presentation/teacher_kit.dart' show titleOf;

class AnnouncementsScreen extends StatefulWidget {
  final Future<Map<String, dynamic>> Function() list;
  final Future<Map<String, dynamic>> Function(int id) openOne;
  final Future<Map<String, dynamic>> Function({List<int>? ids}) markRead;
  final VoidCallback? onUnreadChanged;
  final bool embedded;
  final VoidCallback? onBack;

  const AnnouncementsScreen({
    super.key,
    required this.list,
    required this.openOne,
    required this.markRead,
    this.onUnreadChanged,
    this.embedded = false,
    this.onBack,
  });

  @override
  State<AnnouncementsScreen> createState() => _AnnouncementsScreenState();
}

class TeacherAnnouncementsScreen extends StatelessWidget {
  final bool embedded;
  final VoidCallback? onBack;
  const TeacherAnnouncementsScreen({
    super.key,
    this.embedded = false,
    this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    final api = context.read<TeacherApi>();
    return AnnouncementsScreen(
      embedded: embedded,
      onBack: onBack,
      list: api.announcements,
      openOne: api.announcement,
      markRead: api.markAnnouncementsRead,
      onUnreadChanged: () => context.read<TeacherProvider>().load(),
    );
  }
}

class ParentAnnouncementsScreen extends StatelessWidget {
  const ParentAnnouncementsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final api = context.read<ParentApi>();
    return AnnouncementsScreen(
      list: api.announcements,
      openOne: api.announcement,
      markRead: api.markAnnouncementsRead,
      onUnreadChanged: context.read<ParentProvider>().refreshAnnouncements,
    );
  }
}

class _AnnouncementsScreenState extends State<AnnouncementsScreen> {
  bool _loading = true;
  String? _error;
  String? _title;
  int _unread = 0;
  List<Map<String, dynamic>> _items = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await widget.list();
      final data = asMap(res['data'] ?? res);
      if (!mounted) return;
      setState(() {
        _title = s(data['title']);
        _unread = int.tryParse('${data['unread_count'] ?? 0}') ?? 0;
        _items = asMaps(data['announcements']);
        _loading = false;
      });
      widget.onUnreadChanged?.call();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = friendlyError(e);
      });
    }
  }

  bool _isNew(Map<String, dynamic> a) => a['is_new'] == true;

  Future<void> _markAll() async {
    final locale = context.read<LocaleProvider>();
    try {
      await widget.markRead(ids: const []);
      if (!mounted) return;
      setState(() {
        _unread = 0;
        _items = [
          for (final a in _items) {...a, 'is_new': false},
        ];
      });
      widget.onUnreadChanged?.call();
      showAppToast(context, locale.t('Zote zimesomwa', 'All marked as read'));
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, friendlyError(e), error: true);
    }
  }

  Future<void> _open(Map<String, dynamic> a) async {
    final id = int.tryParse('${a['announcementID'] ?? a['id'] ?? ''}');
    if (id == null) return;
    Map<String, dynamic> detail = a;
    try {
      final res = await widget.openOne(id);
      final data = asMap(res['data'] ?? res);
      detail = asMap(data['announcement']);
      if (detail.isEmpty) detail = data.isEmpty ? a : data;
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, friendlyError(e), error: true);
      return;
    }
    if (!mounted) return;
    setState(() {
      _items = [
        for (final x in _items)
          int.tryParse('${x['announcementID'] ?? x['id']}') == id
              ? {...x, 'is_new': false}
              : x,
      ];
      _unread = _items.where(_isNew).length;
    });
    widget.onUnreadChanged?.call();
    await showAnnouncementSheet(context, detail);
  }

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleProvider>();
    final unread = _items.where(_isNew).length;
    final shownUnread = unread > 0 ? unread : _unread;
    final title = (_title != null && _title!.isNotEmpty)
        ? _title!
        : locale.t('Matangazo', 'Announcements');

    return AppScreenScaffold(
      title: title,
      subtitle: shownUnread > 0
          ? locale.t('$shownUnread mapya', '$shownUnread unread')
          : locale.t('Zote zimesomwa', 'All caught up'),
      showBack: !widget.embedded || widget.onBack != null,
      onBack: widget.onBack,
      actions: [
        if (shownUnread > 0)
          TextButton(
            onPressed: _markAll,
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
                          height: MediaQuery.of(context).size.height * 0.5,
                          child: AppEmptyState(
                            title: _error ??
                                locale.t(
                                  'Hakuna matangazo',
                                  'No announcements',
                                ),
                            subtitle: locale.t(
                              'Matangazo ya shule yataonekana hapa.',
                              'School announcements will appear here.',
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
                        final a = _items[i];
                        final isNew = _isNew(a);
                        final priority = s(a['priority']).toLowerCase();
                        final accent = _priorityColor(priority, isNew);
                        final titleText = titleOf(a).isNotEmpty
                            ? titleOf(a)
                            : locale.t('Tangazo', 'Announcement');
                        final when = _when(a['posted_at']);
                        final palette = context.palette;

                        return Material(
                          color: palette.card,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                            side: BorderSide(
                              color: isNew
                                  ? accent.withValues(alpha: 0.45)
                                  : palette.border,
                              width: isNew ? 1.1 : 0.8,
                            ),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: () => _open(a),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 12,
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
                                      _priorityIcon(priority),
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
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                titleText,
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontFamily: 'Century Gothic',
                                                  fontSize: 14,
                                                  fontWeight: isNew
                                                      ? FontWeight.w800
                                                      : FontWeight.w700,
                                                  color: palette.text,
                                                  height: 1.2,
                                                ),
                                              ),
                                            ),
                                            if (isNew)
                                              Container(
                                                width: 8,
                                                height: 8,
                                                margin: const EdgeInsets.only(
                                                  left: 8,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: accent,
                                                  shape: BoxShape.circle,
                                                ),
                                              ),
                                          ],
                                        ),
                                        if (when.isNotEmpty) ...[
                                          const SizedBox(height: 4),
                                          Text(
                                            when,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontFamily: 'Century Gothic',
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                              color: palette.muted,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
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

Future<void> showAnnouncementSheet(
  BuildContext context,
  Map<String, dynamic> item,
) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _AnnouncementSheet(item: item),
  );
}

class _AnnouncementSheet extends StatelessWidget {
  final Map<String, dynamic> item;
  const _AnnouncementSheet({required this.item});

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleProvider>();
    final palette = context.palette;
    final media = MediaQuery.of(context);
    final priority = s(item['priority']).toLowerCase();
    final accent = _priorityColor(priority, true);
    final title = titleOf(item).isNotEmpty
        ? titleOf(item)
        : locale.t('Tangazo', 'Announcement');
    final message = s(item['message']);
    final by = s(item['created_by_name']);
    final posted = _when(item['posted_at']);
    final expires = _when(item['expires_at']);
    final audiences = item['audiences'] is List
        ? (item['audiences'] as List)
            .map((e) => '$e')
            .where((e) => e.isNotEmpty)
            .join(', ')
        : s(item['audiences']);
    final metaRows = <(String, String)>[
      (locale.t('Kipaumbele', 'Priority'), _priorityLabel(locale, priority)),
      if (posted.isNotEmpty) (locale.t('Tarehe', 'Posted'), posted),
      if (by.isNotEmpty) (locale.t('Imewekwa na', 'Posted by'), by),
      if (expires.isNotEmpty) (locale.t('Inaisha', 'Expires'), expires),
      if (audiences.isNotEmpty)
        (locale.t('Walengwa', 'Audience'), audiences),
    ];

    return Container(
      height: media.size.height * 0.72,
      decoration: BoxDecoration(
        color: palette.sheet,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        children: [
          const SizedBox(height: 10),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: palette.border,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 12, 8),
            child: Row(
              children: [
                const SizedBox(width: 40),
                Expanded(
                  child: Text(
                    locale.t('Tangazo', 'Announcement'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: 'Century Gothic',
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: palette.text,
                    ),
                  ),
                ),
                Material(
                  color: AppColors.primary.withValues(alpha: 0.08),
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => Navigator.pop(context),
                    child: const Padding(
                      padding: EdgeInsets.all(8),
                      child: Icon(
                        Icons.close_rounded,
                        size: 20,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: palette.text,
                    height: 1.25,
                  ),
                ),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Table(
                    columnWidths: const {
                      0: FlexColumnWidth(1.05),
                      1: FlexColumnWidth(1.7),
                    },
                    border: TableBorder(
                      horizontalInside: BorderSide(
                        color: palette.border.withValues(alpha: 0.9),
                      ),
                      top: BorderSide(color: palette.border),
                      bottom: BorderSide(color: palette.border),
                      left: BorderSide(color: palette.border),
                      right: BorderSide(color: palette.border),
                    ),
                    children: [
                      for (var i = 0; i < metaRows.length; i++)
                        TableRow(
                          decoration: BoxDecoration(
                            color: i.isEven ? palette.chip : palette.card,
                          ),
                          children: [
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 9,
                              ),
                              child: Text(
                                metaRows[i].$1,
                                style: TextStyle(
                                  fontFamily: 'Century Gothic',
                                  fontSize: 11,
                                  color: palette.muted,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 9,
                              ),
                              child: Text(
                                metaRows[i].$2,
                                style: TextStyle(
                                  fontFamily: 'Century Gothic',
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: i == 0 ? accent : palette.text,
                                ),
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
                if (message.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Text(
                    locale.t('Ujumbe', 'Message'),
                    style: TextStyle(
                      fontFamily: 'Century Gothic',
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: palette.muted,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
                    decoration: BoxDecoration(
                      color: palette.card,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: palette.border, width: 0.8),
                    ),
                    child: Text(
                      message,
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 14.5,
                        height: 1.45,
                        color: palette.text,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

}

Color _priorityColor(String priority, bool isNew) {
  switch (priority) {
    case 'urgent':
      return const Color(0xFFC62828);
    case 'important':
      return const Color(0xFFEF6C00);
    default:
      return isNew ? AppColors.primary : AppColors.success;
  }
}

IconData _priorityIcon(String priority) {
  switch (priority) {
    case 'urgent':
      return Icons.priority_high_rounded;
    case 'important':
      return Icons.campaign_rounded;
    default:
      return Icons.campaign_outlined;
  }
}

String _priorityLabel(LocaleProvider locale, String priority) {
  switch (priority) {
    case 'urgent':
      return locale.t('Dharura', 'Urgent');
    case 'important':
      return locale.t('Muhimu', 'Important');
    default:
      return locale.t('Tangazo', 'Normal');
  }
}

String _when(dynamic v) {
  final raw = s(v);
  if (raw.isEmpty) return '';
  final d = DateTime.tryParse(raw);
  if (d == null) return raw;
  final local = d.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(local.day)}/${two(local.month)}/${local.year} ${two(local.hour)}:${two(local.minute)}';
}
