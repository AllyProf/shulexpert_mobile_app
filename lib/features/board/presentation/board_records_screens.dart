import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_list_card.dart';
import '../../../core/widgets/app_picker_sheet.dart';
import '../../../core/widgets/app_sheet_field.dart';
import '../data/board_api.dart';
import 'board_widgets.dart';

List<String> _strings(dynamic v, List<String> fallback) =>
    v is List && v.isNotEmpty ? v.map((e) => '$e').toList() : fallback;

Future<String?> _pickString(
  BuildContext context,
  String title,
  List<String> values,
) async {
  final p = await pickFromSheet(
    context: context,
    title: title,
    options: [for (final v in values) AppPickerOption(id: v, label: v)],
  );
  return p?.id;
}

Future<Map<String, dynamic>?> _pickMember(
  BuildContext context,
  String title,
  List<Map<String, dynamic>> members,
) async {
  final p = await pickFromSheet(
    context: context,
    title: title,
    options: memberOptions(members),
  );
  if (p == null) return null;
  return members.firstWhere((m) => '${m['memberID']}' == p.id);
}

Future<Map<String, dynamic>?> _pickMeeting(
  BuildContext context,
  String title,
  List<Map<String, dynamic>> meetings,
) async {
  final p = await pickFromSheet(
    context: context,
    title: title,
    options: [
      for (final m in meetings)
        AppPickerOption(
          id: '${m['meetingID']}',
          label: s(m['title']),
          subtitle: '${s(m['meeting_date'])} · ${s(m['status'])}',
        ),
    ],
  );
  if (p == null) return null;
  return meetings.firstWhere((m) => '${m['meetingID']}' == p.id);
}

void _detailDialog(
  BuildContext context,
  String title,
  List<(String, String)> rows,
) {
  final palette = context.palette;
  showDialog<void>(
    context: context,
    builder: (_) => AlertDialog(
      title: Text(title),
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final r in rows)
              if (r.$2.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        r.$1,
                        style: TextStyle(
                          fontSize: 11,
                          color: palette.muted,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(r.$2, style: TextStyle(color: palette.text)),
                    ],
                  ),
                ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('OK'),
        ),
      ],
    ),
  );
}

// ───────────────────────── Minutes ─────────────────────────

class BoardMinutesScreen extends StatelessWidget {
  const BoardMinutesScreen({super.key});

  Future<String?> _record(BuildContext context, Map<String, dynamic> options) {
    final api = context.read<BoardApi>();
    final locale = context.read<LocaleProvider>();
    final meetings = asMaps(options['eligible_meetings']);
    final statuses = _strings(options['statuses'], [
      'Draft',
      'Submitted',
      'Approved',
    ]);
    final title = TextEditingController();
    final content = TextEditingController();
    final decisions = TextEditingController();
    final notes = TextEditingController();
    Map<String, dynamic>? meeting;
    var status = 'Draft';

    return showFormSheet(
      context: context,
      title: locale.t('Rekodi muhtasari', 'Record minutes'),
      submitLabel: locale.t('Hifadhi', 'Save'),
      fields: (ctx, set) => [
        AppSheetField(
          label: locale.t('Mkutano', 'Meeting'),
          value: meeting == null ? null : s(meeting!['title']),
          placeholder: locale.t('Chagua mkutano', 'Choose meeting'),
          onTap: () async {
            final m = await _pickMeeting(
              ctx,
              locale.t('Mkutano', 'Meeting'),
              meetings,
            );
            if (m != null) set(() => meeting = m);
          },
        ),
        BoardTextField(label: locale.t('Kichwa', 'Title'), controller: title),
        BoardTextField(
          label: locale.t('Maudhui', 'Content'),
          controller: content,
          maxLines: 5,
        ),
        BoardTextField(
          label: locale.t('Muhtasari wa maamuzi', 'Decisions summary'),
          controller: decisions,
          maxLines: 3,
        ),
        AppSheetField(
          label: locale.t('Hali', 'Status'),
          value: status,
          placeholder: locale.t('Chagua', 'Choose'),
          onTap: () async {
            final v = await _pickString(
              ctx,
              locale.t('Hali', 'Status'),
              statuses,
            );
            if (v != null) set(() => status = v);
          },
        ),
        BoardTextField(
          label: locale.t('Maelezo', 'Notes'),
          controller: notes,
          maxLines: 2,
        ),
      ],
      onSubmit: () async {
        if (meeting == null || title.text.trim().isEmpty) {
          throw FormError(
            locale.t(
              'Chagua mkutano na weka kichwa',
              'Choose a meeting and enter a title',
            ),
          );
        }
        final res = await api.createMinutes({
          'meetingID': meeting!['meetingID'],
          'title': title.text.trim(),
          if (content.text.trim().isNotEmpty) 'content': content.text.trim(),
          if (decisions.text.trim().isNotEmpty)
            'decisions_summary': decisions.text.trim(),
          'status': status,
          if (notes.text.trim().isNotEmpty) 'notes': notes.text.trim(),
        });
        return s(res['message']).isEmpty
            ? locale.t('Muhtasari umehifadhiwa', 'Minutes recorded')
            : s(res['message']);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleProvider>();
    final api = context.read<BoardApi>();

    return BoardDataScreen(
      title: locale.t('Muhtasari', 'Minutes'),
      subtitle: locale.t('Muhtasari wa mikutano', 'Meeting minutes'),
      loader: api.minutes,
      fabBuilder: (ctx, data, reload) {
        if (data['can_manage'] != true) return null;
        return boardFab(ctx, locale.t('Rekodi', 'Record'), () async {
          final msg = await _record(ctx, asMap(data['options']));
          if (msg != null && ctx.mounted) {
            showAppToast(ctx, msg);
            await reload();
          }
        });
      },
      builder: (ctx, data, reload) {
        final list = asMaps(data['minutes']);
        return boardListView(
          context: ctx,
          count: list.length,
          reload: reload,
          emptyTitle: locale.t('Hakuna muhtasari', 'No minutes yet'),
          itemBuilder: (_, i) {
            final m = list[i];
            final meeting = asMap(m['meeting']);
            return AppListCard(
              icon: Icons.description_rounded,
              iconColor: const Color(0xFFEF6C00),
              title: s(m['title']),
              category: s(meeting['title']),
              meta: s(meeting['meeting_date']),
              status: s(m['status']),
              statusColor: boardStatusColor(s(m['status'])),
              onTap: () => _detailDialog(ctx, s(m['title']), [
                (locale.t('Mkutano', 'Meeting'), s(meeting['title'])),
                (locale.t('Maudhui', 'Content'), s(m['content'])),
                (locale.t('Maamuzi', 'Decisions'), s(m['decisions_summary'])),
                (
                  locale.t('Aliyeandaa', 'Prepared by'),
                  s(asMap(m['prepared_by'])['full_name']),
                ),
                (
                  locale.t('Aliyeidhinisha', 'Approved by'),
                  s(asMap(m['approved_by'])['full_name']),
                ),
                (locale.t('Maelezo', 'Notes'), s(m['notes'])),
              ]),
            );
          },
        );
      },
    );
  }
}

// ───────────────────────── Resolutions ─────────────────────────

class BoardResolutionsScreen extends StatelessWidget {
  const BoardResolutionsScreen({super.key});

  Future<String?> _record(BuildContext context, Map<String, dynamic> options) {
    final api = context.read<BoardApi>();
    final locale = context.read<LocaleProvider>();
    final meetings = asMaps(options['source_meetings']);
    final members = asMaps(options['board_members']);
    final statuses = _strings(options['statuses'], [
      'Proposed',
      'Adopted',
      'Rejected',
      'Deferred',
      'Implemented',
    ]);
    final title = TextEditingController();
    final desc = TextEditingController();
    final notes = TextEditingController();
    Map<String, dynamic>? meeting;
    Map<String, dynamic>? proposed;
    Map<String, dynamic>? seconded;
    Map<String, dynamic>? assigned;
    String? resDate;
    String? deadline;
    var status = statuses.first;

    return showFormSheet(
      context: context,
      title: locale.t('Rekodi azimio', 'Record resolution'),
      submitLabel: locale.t('Hifadhi', 'Save'),
      fields: (ctx, set) => [
        AppSheetField(
          label: locale.t('Mkutano', 'Meeting'),
          value: meeting == null ? null : s(meeting!['title']),
          placeholder: locale.t('Chagua mkutano', 'Choose meeting'),
          onTap: () async {
            final m = await _pickMeeting(
              ctx,
              locale.t('Mkutano', 'Meeting'),
              meetings,
            );
            if (m != null) set(() => meeting = m);
          },
        ),
        BoardTextField(label: locale.t('Kichwa', 'Title'), controller: title),
        BoardTextField(
          label: locale.t('Maelezo', 'Description'),
          controller: desc,
          maxLines: 4,
        ),
        AppSheetField(
          label: locale.t('Aliyependekeza', 'Proposed by'),
          value: proposed == null ? null : s(proposed!['full_name']),
          placeholder: locale.t('Mimi (chaguo-msingi)', 'Me (default)'),
          onTap: () async {
            final m = await _pickMember(
              ctx,
              locale.t('Aliyependekeza', 'Proposed by'),
              members,
            );
            if (m != null) set(() => proposed = m);
          },
        ),
        AppSheetField(
          label: locale.t('Aliyeunga mkono', 'Seconded by'),
          value: seconded == null ? null : s(seconded!['full_name']),
          placeholder: locale.t('Chagua', 'Choose'),
          onTap: () async {
            final m = await _pickMember(
              ctx,
              locale.t('Aliyeunga mkono', 'Seconded by'),
              members,
            );
            if (m != null) set(() => seconded = m);
          },
        ),
        AppSheetField(
          label: locale.t('Mtekelezaji', 'Assigned to'),
          value: assigned == null ? null : s(assigned!['full_name']),
          placeholder: locale.t('Chagua', 'Choose'),
          onTap: () async {
            final m = await _pickMember(
              ctx,
              locale.t('Mtekelezaji', 'Assigned to'),
              members,
            );
            if (m != null) set(() => assigned = m);
          },
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: AppSheetField(
                label: locale.t('Tarehe', 'Date'),
                value: resDate,
                placeholder: locale.t('Chagua', 'Pick'),
                icon: Icons.calendar_today_rounded,
                onTap: () async {
                  final d = await pickDateString(ctx, initial: resDate);
                  if (d != null) set(() => resDate = d);
                },
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: AppSheetField(
                label: locale.t('Mwisho wa utekelezaji', 'Deadline'),
                value: deadline,
                placeholder: locale.t('Chagua', 'Pick'),
                icon: Icons.calendar_today_rounded,
                onTap: () async {
                  final d = await pickDateString(ctx, initial: deadline);
                  if (d != null) set(() => deadline = d);
                },
              ),
            ),
          ],
        ),
        AppSheetField(
          label: locale.t('Hali', 'Status'),
          value: status,
          placeholder: locale.t('Chagua', 'Choose'),
          onTap: () async {
            final v = await _pickString(
              ctx,
              locale.t('Hali', 'Status'),
              statuses,
            );
            if (v != null) set(() => status = v);
          },
        ),
        BoardTextField(
          label: locale.t('Maelezo ya ziada', 'Notes'),
          controller: notes,
          maxLines: 2,
        ),
      ],
      onSubmit: () async {
        if (meeting == null || title.text.trim().isEmpty) {
          throw FormError(
            locale.t(
              'Chagua mkutano na weka kichwa',
              'Choose a meeting and enter a title',
            ),
          );
        }
        final res = await api.createResolution({
          'meetingID': meeting!['meetingID'],
          'title': title.text.trim(),
          if (desc.text.trim().isNotEmpty) 'description': desc.text.trim(),
          if (proposed != null) 'proposed_by': proposed!['memberID'],
          if (seconded != null) 'seconded_by': seconded!['memberID'],
          if (assigned != null) 'assigned_to': assigned!['memberID'],
          if (resDate != null) 'resolution_date': resDate,
          if (deadline != null) 'implementation_deadline': deadline,
          'status': status,
          if (notes.text.trim().isNotEmpty) 'notes': notes.text.trim(),
        });
        return s(res['message']).isEmpty
            ? locale.t('Azimio limehifadhiwa', 'Resolution recorded')
            : s(res['message']);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleProvider>();
    final api = context.read<BoardApi>();

    return BoardDataScreen(
      title: locale.t('Maazimio', 'Resolutions'),
      subtitle: locale.t('Maamuzi ya bodi', 'Board decisions'),
      loader: api.resolutions,
      fabBuilder: (ctx, data, reload) {
        if (data['can_manage'] != true) return null;
        return boardFab(ctx, locale.t('Rekodi', 'Record'), () async {
          final msg = await _record(ctx, asMap(data['options']));
          if (msg != null && ctx.mounted) {
            showAppToast(ctx, msg);
            await reload();
          }
        });
      },
      builder: (ctx, data, reload) {
        final list = asMaps(data['resolutions']);
        return boardListView(
          context: ctx,
          count: list.length,
          reload: reload,
          emptyTitle: locale.t('Hakuna maazimio', 'No resolutions yet'),
          itemBuilder: (_, i) {
            final r = list[i];
            return AppListCard(
              icon: Icons.gavel_rounded,
              iconColor: const Color(0xFF00897B),
              title: s(r['title']),
              category: s(r['resolution_number']),
              meta: s(r['resolution_date']),
              status: s(r['status']),
              statusColor: boardStatusColor(s(r['status'])),
              onTap: () => _detailDialog(ctx, s(r['title']), [
                (locale.t('Namba', 'Number'), s(r['resolution_number'])),
                (locale.t('Maelezo', 'Description'), s(r['description'])),
                (
                  locale.t('Mkutano', 'Meeting'),
                  s(asMap(r['meeting'])['title']),
                ),
                (
                  locale.t('Aliyependekeza', 'Proposed by'),
                  s(asMap(r['proposed_by'])['full_name']),
                ),
                (
                  locale.t('Aliyeunga mkono', 'Seconded by'),
                  s(asMap(r['seconded_by'])['full_name']),
                ),
                (
                  locale.t('Mtekelezaji', 'Assigned to'),
                  s(asMap(r['assigned_to'])['full_name']),
                ),
                (
                  locale.t('Mwisho', 'Deadline'),
                  s(r['implementation_deadline']),
                ),
                (locale.t('Maelezo ya ziada', 'Notes'), s(r['notes'])),
              ]),
            );
          },
        );
      },
    );
  }
}

// ───────────────────────── Action items ─────────────────────────

class BoardActionItemsScreen extends StatelessWidget {
  const BoardActionItemsScreen({super.key});

  Future<String?> _create(BuildContext context, Map<String, dynamic> options) {
    final api = context.read<BoardApi>();
    final locale = context.read<LocaleProvider>();
    final meetings = asMaps(options['source_meetings']);
    final members = asMaps(options['board_members']);
    final priorities = _strings(options['priorities'], [
      'Low',
      'Medium',
      'High',
    ]);
    final title = TextEditingController();
    final desc = TextEditingController();
    final notes = TextEditingController();
    Map<String, dynamic>? meeting;
    Map<String, dynamic>? assigned;
    String? due;
    var priority = 'Medium';

    return showFormSheet(
      context: context,
      title: locale.t('Jukumu jipya', 'New action item'),
      submitLabel: locale.t('Hifadhi', 'Save'),
      fields: (ctx, set) => [
        AppSheetField(
          label: locale.t('Mkutano', 'Meeting'),
          value: meeting == null ? null : s(meeting!['title']),
          placeholder: locale.t('Chagua mkutano', 'Choose meeting'),
          onTap: () async {
            final m = await _pickMeeting(
              ctx,
              locale.t('Mkutano', 'Meeting'),
              meetings,
            );
            if (m != null) set(() => meeting = m);
          },
        ),
        BoardTextField(label: locale.t('Kichwa', 'Title'), controller: title),
        BoardTextField(
          label: locale.t('Maelezo', 'Description'),
          controller: desc,
          maxLines: 3,
        ),
        AppSheetField(
          label: locale.t('Mtekelezaji', 'Assigned to'),
          value: assigned == null ? null : s(assigned!['full_name']),
          placeholder: locale.t('Chagua', 'Choose'),
          onTap: () async {
            final m = await _pickMember(
              ctx,
              locale.t('Mtekelezaji', 'Assigned to'),
              members,
            );
            if (m != null) set(() => assigned = m);
          },
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: AppSheetField(
                label: locale.t('Tarehe ya mwisho', 'Due date'),
                value: due,
                placeholder: locale.t('Chagua', 'Pick'),
                icon: Icons.calendar_today_rounded,
                onTap: () async {
                  final d = await pickDateString(ctx, initial: due);
                  if (d != null) set(() => due = d);
                },
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: AppSheetField(
                label: locale.t('Kipaumbele', 'Priority'),
                value: priority,
                placeholder: locale.t('Chagua', 'Choose'),
                onTap: () async {
                  final v = await _pickString(
                    ctx,
                    locale.t('Kipaumbele', 'Priority'),
                    priorities,
                  );
                  if (v != null) set(() => priority = v);
                },
              ),
            ),
          ],
        ),
        BoardTextField(
          label: locale.t('Maelezo ya ziada', 'Notes'),
          controller: notes,
          maxLines: 2,
        ),
      ],
      onSubmit: () async {
        if (meeting == null || title.text.trim().isEmpty) {
          throw FormError(
            locale.t(
              'Chagua mkutano na weka kichwa',
              'Choose a meeting and enter a title',
            ),
          );
        }
        final res = await api.createActionItem({
          'meetingID': meeting!['meetingID'],
          'title': title.text.trim(),
          if (desc.text.trim().isNotEmpty) 'description': desc.text.trim(),
          if (assigned != null) 'assigned_to': assigned!['memberID'],
          if (due != null) 'due_date': due,
          'priority': priority,
          if (notes.text.trim().isNotEmpty) 'notes': notes.text.trim(),
        });
        return s(res['message']).isEmpty
            ? locale.t('Jukumu limeundwa', 'Action item created')
            : s(res['message']);
      },
    );
  }

  Future<void> _changeStatus(
    BuildContext context,
    Map<String, dynamic> item,
    List<String> statuses,
    Future<void> Function() reload,
  ) async {
    final locale = context.read<LocaleProvider>();
    final api = context.read<BoardApi>();
    final v = await _pickString(
      context,
      locale.t('Badilisha hali', 'Change status'),
      statuses,
    );
    if (v == null || v == s(item['status'])) return;
    try {
      final res = await api.updateActionStatus(asInt(item['actionItemID'])!, v);
      if (!context.mounted) return;
      showAppToast(
        context,
        s(res['message']).isEmpty
            ? locale.t('Hali imesasishwa', 'Status updated')
            : s(res['message']),
      );
      await reload();
    } catch (e) {
      if (!context.mounted) return;
      showAppToast(context, friendlyError(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleProvider>();
    final api = context.read<BoardApi>();

    return BoardDataScreen(
      title: locale.t('Majukumu', 'Action items'),
      subtitle: locale.t('Kazi za kufuatilia', 'Follow-up tasks'),
      loader: api.actionItems,
      fabBuilder: (ctx, data, reload) {
        if (data['can_manage'] != true) return null;
        return boardFab(ctx, locale.t('Jipya', 'New'), () async {
          final msg = await _create(ctx, asMap(data['options']));
          if (msg != null && ctx.mounted) {
            showAppToast(ctx, msg);
            await reload();
          }
        });
      },
      builder: (ctx, data, reload) {
        final list = asMaps(data['action_items']);
        final statuses = _strings(data['status_options'], [
          'Open',
          'In Progress',
          'Completed',
          'Cancelled',
        ]);
        return boardListView(
          context: ctx,
          count: list.length,
          reload: reload,
          emptyTitle: locale.t('Hakuna majukumu', 'No action items'),
          itemBuilder: (_, i) {
            final a = list[i];
            final canUpdate = a['can_update'] == true;
            final overdue = a['is_overdue'] == true;
            final status = overdue
                ? '${s(a['status'])} · overdue'
                : s(a['status']);
            return AppListCard(
              icon: Icons.task_alt_rounded,
              iconColor: const Color(0xFFC62828),
              title: s(a['title']),
              category:
                  '${s(a['priority'])}${s(asMap(a['assigned_to'])['full_name']).isEmpty ? '' : ' · ${s(asMap(a['assigned_to'])['full_name'])}'}',
              meta: s(a['due_date']),
              status: status,
              statusColor: overdue
                  ? AppColors.error
                  : boardStatusColor(s(a['status'])),
              statusIcon: overdue
                  ? Icons.error_rounded
                  : Icons.check_circle_rounded,
              trailing: canUpdate ? locale.t('Badili', 'Update') : null,
              onTap: canUpdate
                  ? () => _changeStatus(ctx, a, statuses, reload)
                  : () => _detailDialog(ctx, s(a['title']), [
                      (locale.t('Maelezo', 'Description'), s(a['description'])),
                      (
                        locale.t('Mkutano', 'Meeting'),
                        s(asMap(a['meeting'])['title']),
                      ),
                      (locale.t('Maelezo ya ziada', 'Notes'), s(a['notes'])),
                    ]),
            );
          },
        );
      },
    );
  }
}
