import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_list_card.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import 'teacher_kit.dart';

/// One tile of a hub: opens [path] as a read-only page with optional actions.
class HubItem {
  final String label;
  final IconData icon;
  final Color color;
  final String path;
  final String? profile;
  final String? hint;

  const HubItem(
    this.label,
    this.icon,
    this.color,
    this.path, {
    this.profile,
    this.hint,
  });
}

class _HubScreen extends StatelessWidget {
  final String title;
  final String? subtitle;
  final List<HubItem> items;
  final List<TeacherDownload> downloads;
  final String? note;

  const _HubScreen({
    required this.title,
    required this.items,
    this.subtitle,
    this.downloads = const [],
    this.note,
  });

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    return AppScreenScaffold(
      title: title,
      subtitle: subtitle,
      actions: [
        if (downloads.isNotEmpty)
          PopupMenuButton<TeacherDownload>(
            icon: const Icon(Icons.download_rounded, color: Colors.white),
            onSelected: (d) => downloadAndOpen(
              context,
              d.path,
              query: d.query,
              filename: d.filename,
            ),
            itemBuilder: (_) => [
              for (final d in downloads)
                PopupMenuItem(value: d, child: Text(d.label)),
            ],
          ),
      ],
      body: items.isEmpty
          ? AppEmptyState(
              title: l.t('Hakuna kilichoruhusiwa', 'Nothing available for you'),
              subtitle: l.t(
                'Huna ruhusa ya sehemu yoyote hapa.',
                'You do not have access to any section here.',
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 40),
              children: [
                if (note != null)
                  Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: context.palette.chip,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.info_outline_rounded,
                          size: 18,
                          color: AppColors.primary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            note!,
                            style: TextStyle(
                              fontFamily: 'Century Gothic',
                              fontSize: 12,
                              height: 1.4,
                              color: context.palette.muted,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                for (final it in items) ...[
                  AppListCard(
                    icon: it.icon,
                    iconColor: it.color,
                    title: it.label,
                    category: it.hint,
                    onTap: () => context.push(
                      '/teacher/view',
                      extra: {
                        'title': it.label,
                        'path': it.path,
                        'profile': ?it.profile,
                      },
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
              ],
            ),
    );
  }
}

// ===========================================================================
// Store inventory
// ===========================================================================

class TeacherInventoryScreen extends StatelessWidget {
  const TeacherInventoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    const teal = Color(0xFF00897B);
    return _HubScreen(
      title: l.t('Stoo (inventory)', 'Store inventory'),
      subtitle: l.t('Usimamizi wa stoo', 'Store management'),
      downloads: [
        TeacherDownload(
          l.t('Pakua PDF', 'Download PDF'),
          '/inventory/export-pdf',
          filename: 'inventory',
        ),
      ],
      items: [
        HubItem(
          l.t('Muhtasari', 'Overview'),
          Icons.inventory_2_rounded,
          teal,
          '/inventory',
          profile: 'inventory',
        ),
        HubItem(
          l.t('Dashibodi', 'Dashboard'),
          Icons.dashboard_rounded,
          teal,
          '/inventory/dashboard',
          profile: 'inventory',
        ),
        HubItem(
          l.t('Ripoti: vyote', 'Report: everything'),
          Icons.summarize_rounded,
          teal,
          '/inventory/reports/all',
          profile: 'inventory',
        ),
        HubItem(
          l.t('Ripoti: maombi', 'Report: requisitions'),
          Icons.assignment_rounded,
          teal,
          '/inventory/reports/requisitions',
          profile: 'inventory',
        ),
        HubItem(
          l.t('Ripoti: bidhaa maalum', 'Report: specific item'),
          Icons.search_rounded,
          teal,
          '/inventory/reports/specific-item',
          profile: 'inventory',
        ),
        HubItem(
          l.t('Wasimamizi wa stoo', 'Store actors'),
          Icons.manage_accounts_rounded,
          teal,
          '/inventory/actors',
          profile: 'inventory',
        ),
      ],
    );
  }
}

// ===========================================================================
// Black book management
// ===========================================================================

class TeacherBlackBookHub extends StatelessWidget {
  const TeacherBlackBookHub({super.key});

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    const c = Colors.black87;
    return _HubScreen(
      title: l.t('Black book', 'Black book'),
      subtitle: l.t('Usimamizi', 'Management'),
      downloads: [
        TeacherDownload(
          l.t('Pakua PDF', 'Download PDF'),
          '/black-book/export-pdf',
          filename: 'black_book',
        ),
      ],
      items: [
        HubItem(
          l.t('Muhtasari', 'Overview'),
          Icons.dashboard_rounded,
          c,
          '/black-book/manage',
        ),
        HubItem(
          l.t('Ripoti', 'Reports'),
          Icons.menu_book_rounded,
          c,
          '/black-book/reports',
          profile: 'bb-reports',
        ),
        HubItem(
          l.t('Aina za matatizo', 'Problem categories'),
          Icons.category_rounded,
          c,
          '/black-book/problem-categories',
          profile: 'bb-problem',
        ),
        HubItem(
          l.t('Aina za adhabu', 'Punishment categories'),
          Icons.gavel_rounded,
          c,
          '/black-book/punishment-categories',
          profile: 'bb-punishment',
        ),
        HubItem(
          l.t('Wahusika', 'Actors'),
          Icons.people_alt_rounded,
          c,
          '/black-book/actors',
          profile: 'bb-actors',
        ),
        HubItem(
          l.t('Muhtasari wa mwanafunzi', 'Student summary'),
          Icons.person_search_rounded,
          c,
          '/black-book/student-summary',
        ),
        HubItem(
          l.t('Takwimu', 'Dashboard stats'),
          Icons.pie_chart_rounded,
          c,
          '/black-book/dashboard-stats',
        ),
        HubItem(
          l.t('Uchambuzi', 'Analytics'),
          Icons.bar_chart_rounded,
          c,
          '/black-book/analytics',
        ),
      ],
    );
  }
}

// ===========================================================================
// Row actions for those pages
// ===========================================================================

/// Primary key of a row, so an item that also carries a category id is not
/// mistaken for a category.
const _invOrder = <(String, String)>[
  ('stockEntryID', 'stock'),
  ('requisitionID', 'requisition'),
  ('requestID', 'request'),
  ('incidentID', 'incident'),
  ('packageID', 'package'),
  ('itemID', 'item'),
  ('unitID', 'unit'),
  ('measurementTypeID', 'mtype'),
  ('categoryID', 'category'),
  ('actorID', 'actor'),
];

(String, String)? _invPrimary(Map<String, dynamic> m) {
  for (final e in _invOrder) {
    final v = m[e.$1];
    if (v != null && '$v'.isNotEmpty) return (e.$2, '$v');
  }
  return null;
}

TeacherItemAction _inv(
  String kind,
  String label,
  IconData icon,
  String Function(String id) path, {
  Color? color,
  String? confirm,
}) => postAction(
  label: label,
  icon: icon,
  color: color,
  confirm: confirm,
  pathOf: (m) {
    final p = _invPrimary(m);
    return p != null && p.$1 == kind ? path(p.$2) : null;
  },
);

List<TeacherItemAction> hubActionsFor(BuildContext context, String? profile) {
  final l = context.read<LocaleProvider>();
  final sure = l.t('Una uhakika?', 'Are you sure?');
  final del = l.t('Futa', 'Delete');

  TeacherItemAction bbDelete(String base, List<String> keys) => postAction(
    label: del,
    icon: Icons.delete_outline_rounded,
    color: AppColors.error,
    confirm: sure,
    pathOf: (m) {
      final id = pickId(m, keys);
      return id == null ? null : '$base/$id/delete';
    },
  );

  switch (profile) {
    case 'inventory':
      return [
        _inv(
          'stock',
          del,
          Icons.delete_outline_rounded,
          (id) => '/inventory/stock/$id/delete',
          color: AppColors.error,
          confirm: sure,
        ),
        _inv(
          'requisition',
          l.t('Rudisha', 'Return'),
          Icons.undo_rounded,
          (id) => '/inventory/requisitions/$id/return',
          confirm: sure,
        ),
        _inv(
          'request',
          l.t('Idhinisha', 'Approve'),
          Icons.check_circle_outline_rounded,
          (id) => '/inventory/item-requests/$id/approve',
          color: AppColors.success,
          confirm: sure,
        ),
        _inv(
          'request',
          l.t('Kataa', 'Reject'),
          Icons.cancel_outlined,
          (id) => '/inventory/item-requests/$id/reject',
          color: AppColors.error,
          confirm: sure,
        ),
        _inv(
          'incident',
          l.t('Tatua', 'Resolve'),
          Icons.task_alt_rounded,
          (id) => '/inventory/incidents/$id/resolve',
          confirm: sure,
        ),
        _inv(
          'incident',
          del,
          Icons.delete_outline_rounded,
          (id) => '/inventory/incidents/$id/delete',
          color: AppColors.error,
          confirm: sure,
        ),
        _inv(
          'package',
          del,
          Icons.delete_outline_rounded,
          (id) => '/inventory/packages/$id/delete',
          color: AppColors.error,
          confirm: sure,
        ),
        _inv(
          'item',
          del,
          Icons.delete_outline_rounded,
          (id) => '/inventory/items/$id/delete',
          color: AppColors.error,
          confirm: sure,
        ),
        _inv(
          'unit',
          del,
          Icons.delete_outline_rounded,
          (id) => '/inventory/units/$id/delete',
          color: AppColors.error,
          confirm: sure,
        ),
        openAction(
          label: l.t('Vipimo', 'Units'),
          icon: Icons.straighten_rounded,
          profile: 'inventory',
          pathOf: (m) {
            final p = _invPrimary(m);
            return p != null && p.$1 == 'mtype'
                ? '/inventory/measurement-types/${p.$2}/units'
                : null;
          },
        ),
        _inv(
          'mtype',
          del,
          Icons.delete_outline_rounded,
          (id) => '/inventory/measurement-types/$id/delete',
          color: AppColors.error,
          confirm: sure,
        ),
        _inv(
          'category',
          del,
          Icons.delete_outline_rounded,
          (id) => '/inventory/categories/$id/delete',
          color: AppColors.error,
          confirm: sure,
        ),
        _inv(
          'actor',
          del,
          Icons.delete_outline_rounded,
          (id) => '/inventory/actors/$id/delete',
          color: AppColors.error,
          confirm: sure,
        ),
      ];
    case 'bb-reports':
      String? id(Map<String, dynamic> m) =>
          pickId(m, ['reportID', 'report_id', 'id']);
      return [
        for (final a in const ['view', 'resolve', 'end-monitoring'])
          postAction(
            label: switch (a) {
              'view' => l.t('Weka kama imeonekana', 'Mark viewed'),
              'resolve' => l.t('Tatua', 'Resolve'),
              _ => l.t('Maliza ufuatiliaji', 'End monitoring'),
            },
            icon: switch (a) {
              'view' => Icons.visibility_rounded,
              'resolve' => Icons.task_alt_rounded,
              _ => Icons.stop_circle_outlined,
            },
            pathOf: (m) =>
                id(m) == null ? null : '/black-book/reports/${id(m)}/$a',
          ),
      ];
    case 'bb-problem':
      return [
        bbDelete('/black-book/problem-categories', [
          'categoryID',
          'problem_categoryID',
          'problemCategoryID',
          'id',
        ]),
      ];
    case 'bb-punishment':
      return [
        bbDelete('/black-book/punishment-categories', [
          'punishmentCategoryID',
          'punishment_categoryID',
          'categoryID',
          'id',
        ]),
      ];
    case 'bb-actors':
      return [
        bbDelete('/black-book/actors', ['actorID', 'actor_id', 'id']),
      ];
  }
  return const [];
}
