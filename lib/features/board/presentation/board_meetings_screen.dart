import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_list_card.dart';
import '../../../core/widgets/app_picker_sheet.dart';
import '../../../core/widgets/app_sheet_field.dart';
import '../../../core/widgets/countdown.dart';
import '../../shell/presentation/role_bottom_nav.dart';
import '../data/board_api.dart';
import 'board_widgets.dart';

class BoardMeetingsScreen extends StatelessWidget {
  final bool embedded;
  final VoidCallback? onBack;
  const BoardMeetingsScreen({
    super.key,
    this.embedded = false,
    this.onBack,
  });

  Future<String?> _schedule(
    BuildContext context,
    Map<String, dynamic> options,
  ) {
    final api = context.read<BoardApi>();
    final locale = context.read<LocaleProvider>();
    final title = TextEditingController();
    final venue = TextEditingController();
    final agenda = TextEditingController();
    final notes = TextEditingController();
    final types = (options['meeting_types'] is List)
        ? (options['meeting_types'] as List).map((e) => '$e').toList()
        : ['Full Board', 'Committee'];
    final committees = asMaps(options['committees']);
    final members = asMaps(options['board_members']);
    var type = types.first;
    Map<String, dynamic>? committee;
    String? date;
    String? start;
    String? end;
    Map<String, dynamic>? chair;
    var attendees = <String>{};

    return showFormSheet(
      context: context,
      title: locale.t('Panga mkutano', 'Schedule meeting'),
      submitLabel: locale.t('Panga', 'Schedule'),
      fields: (ctx, set) => [
        BoardTextField(label: locale.t('Kichwa', 'Title'), controller: title),
        AppSheetField(
          label: locale.t('Aina ya mkutano', 'Meeting type'),
          value: type,
          placeholder: locale.t('Chagua', 'Choose'),
          onTap: () async {
            final p = await pickFromSheet(
              context: ctx,
              title: locale.t('Aina ya mkutano', 'Meeting type'),
              options: [
                for (final t in types) AppPickerOption(id: t, label: t),
              ],
            );
            if (p != null) set(() => type = p.id);
          },
        ),
        if (type == 'Committee')
          AppSheetField(
            label: locale.t('Kamati', 'Committee'),
            value: committee == null ? null : s(committee!['committee_name']),
            placeholder: locale.t('Chagua kamati', 'Choose committee'),
            onTap: () async {
              final p = await pickFromSheet(
                context: ctx,
                title: locale.t('Kamati', 'Committee'),
                options: [
                  for (final c in committees)
                    AppPickerOption(
                      id: '${c['committeeID']}',
                      label: s(c['committee_name']),
                    ),
                ],
              );
              if (p != null) {
                set(
                  () => committee = committees.firstWhere(
                    (c) => '${c['committeeID']}' == p.id,
                  ),
                );
              }
            },
          ),
        AppSheetField(
          label: locale.t('Tarehe', 'Date'),
          value: date,
          placeholder: locale.t('Chagua tarehe', 'Pick date'),
          icon: Icons.calendar_today_rounded,
          onTap: () async {
            final d = await pickDateString(ctx, initial: date);
            if (d != null) set(() => date = d);
          },
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: AppSheetField(
                label: locale.t('Kuanza', 'Start'),
                value: start,
                placeholder: '--:--',
                icon: Icons.access_time_rounded,
                onTap: () async {
                  final t = await pickTimeString(ctx);
                  if (t != null) set(() => start = t);
                },
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: AppSheetField(
                label: locale.t('Kuisha', 'End'),
                value: end,
                placeholder: '--:--',
                icon: Icons.access_time_rounded,
                onTap: () async {
                  final t = await pickTimeString(ctx);
                  if (t != null) set(() => end = t);
                },
              ),
            ),
          ],
        ),
        BoardTextField(label: locale.t('Ukumbi', 'Venue'), controller: venue),
        BoardTextField(
          label: locale.t('Ajenda', 'Agenda'),
          controller: agenda,
          maxLines: 3,
        ),
        AppSheetField(
          label: locale.t('Mwenyekiti wa kikao', 'Chair'),
          value: chair == null ? null : s(chair!['full_name']),
          placeholder: locale.t('Mimi (chaguo-msingi)', 'Me (default)'),
          onTap: () async {
            final p = await pickFromSheet(
              context: ctx,
              title: locale.t('Mwenyekiti', 'Chair'),
              options: memberOptions(members),
            );
            if (p != null) {
              set(
                () => chair = members.firstWhere(
                  (m) => '${m['memberID']}' == p.id,
                ),
              );
            }
          },
        ),
        AppSheetField(
          label: locale.t('Wahudhuriaji', 'Attendees'),
          value: attendees.isEmpty ? null : '${attendees.length} selected',
          placeholder: locale.t('Chagua wahudhuriaji', 'Choose attendees'),
          icon: Icons.groups_rounded,
          onTap: () async {
            final r = await pickMulti(
              context: ctx,
              title: locale.t('Wahudhuriaji', 'Attendees'),
              doneLabel: locale.t('Weka', 'Done'),
              options: memberOptions(members),
              selected: attendees,
            );
            if (r != null) set(() => attendees = r);
          },
        ),
        BoardTextField(
          label: locale.t('Maelezo', 'Notes'),
          controller: notes,
          maxLines: 2,
        ),
      ],
      onSubmit: () async {
        if (title.text.trim().isEmpty || date == null) {
          throw FormError(
            locale.t('Weka kichwa na tarehe', 'Enter a title and date'),
          );
        }
        if (type == 'Committee' && committee == null) {
          throw FormError(locale.t('Chagua kamati', 'Choose a committee'));
        }
        final res = await api.createMeeting({
          'title': title.text.trim(),
          'meeting_type': type,
          if (type == 'Committee') 'committeeID': committee!['committeeID'],
          'meeting_date': date,
          if (start != null) 'start_time': start,
          if (end != null) 'end_time': end,
          if (venue.text.trim().isNotEmpty) 'venue': venue.text.trim(),
          if (agenda.text.trim().isNotEmpty) 'agenda': agenda.text.trim(),
          if (notes.text.trim().isNotEmpty) 'notes': notes.text.trim(),
          if (chair != null) 'chair_memberID': chair!['memberID'],
          if (attendees.isNotEmpty)
            'attendee_ids': attendees.map((e) => int.parse(e)).toList(),
        });
        return s(res['message']).isEmpty
            ? locale.t('Mkutano umepangwa', 'Meeting scheduled')
            : s(res['message']);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleProvider>();
    final api = context.read<BoardApi>();

    return BoardDataScreen(
      title: locale.t('Mikutano', 'Meetings'),
      showBack: !embedded || onBack != null,
      onBack: onBack,
      subtitle: locale.t('Ratiba ya bodi', 'Board schedule'),
      loader: api.meetings,
      fabBuilder: (ctx, data, reload) {
        if (data['can_manage'] != true) return null;
        return boardFab(ctx, locale.t('Panga', 'Schedule'), () async {
          final msg = await _schedule(ctx, asMap(data['options']));
          if (msg != null && ctx.mounted) {
            showAppToast(ctx, msg);
            await reload();
          }
        });
      },
      builder: (ctx, data, reload) {
        final list = asMaps(data['meetings']);
        return boardListView(
          context: ctx,
          count: list.length,
          reload: reload,
          emptyTitle: locale.t('Hakuna mikutano', 'No meetings'),
          itemBuilder: (_, i) {
            final m = list[i];
            final time = [
              s(m['start_time']),
              s(m['end_time']),
            ].where((e) => e.isNotEmpty).join('–');
            return AppListCard(
              icon: Icons.event_rounded,
              iconColor: AppColors.primary,
              title: s(m['title']),
              category: s(m['meeting_type']),
              meta:
                  '${s(m['meeting_date'])}${time.isEmpty ? '' : ' · $time'}${s(m['venue']).isEmpty ? '' : ' · ${s(m['venue'])}'}',
              status: s(m['status']),
              statusColor: boardStatusColor(s(m['status'])),
              footer: meetingCountdown(m),
              trailing: '${m['comments_count'] ?? 0} 💬',
              onTap: () async {
                await ctx.push('/board/meetings/${m['meetingID']}');
                await reload();
              },
            );
          },
        );
      },
    );
  }
}

class BoardMeetingDetailScreen extends StatefulWidget {
  final int meetingId;
  const BoardMeetingDetailScreen({super.key, required this.meetingId});

  @override
  State<BoardMeetingDetailScreen> createState() =>
      _BoardMeetingDetailScreenState();
}

class _BoardMeetingDetailScreenState extends State<BoardMeetingDetailScreen> {
  final _comment = TextEditingController();
  bool _sending = false;
  int _reloadKey = 0;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Widget _card({required Widget child}) {
    final palette = context.palette;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.border),
      ),
      child: child,
    );
  }

  Widget _kv(String k, String v) => v.isEmpty
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 92,
                child: Text(
                  k,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  v,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        );

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleProvider>();
    final api = context.read<BoardApi>();

    return BoardDataScreen(
      key: ValueKey(_reloadKey),
      title: locale.t('Mkutano', 'Meeting'),
      loader: () => api.meeting(widget.meetingId),
      builder: (ctx, data, reload) {
        final m = asMap(data['meeting']);
        final attendees = asMaps(data['attendees']);
        final comments = asMaps(data['comments']);
        final canComment = data['can_comment'] == true;
        final chair = asMap(m['chair']);
        final committee = asMap(m['committee']);
        final time = [
          s(m['start_time']),
          s(m['end_time']),
        ].where((e) => e.isNotEmpty).join(' – ');
        return Column(
          children: [
            Expanded(
              child: RefreshIndicator(
                color: AppColors.primary,
                onRefresh: reload,
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (!s(m['status']).toLowerCase().contains('cancel') &&
                        parseEventTime(m['meeting_date'], m['start_time']) !=
                            null) ...[
                      CountdownBanner(
                        start: parseEventTime(
                          m['meeting_date'],
                          m['start_time'],
                        )!,
                        end: m['end_time'] == null
                            ? null
                            : parseEventTime(m['meeting_date'], m['end_time']),
                      ),
                      const SizedBox(height: 14),
                    ],
                    _card(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  s(m['title']),
                                  style: const TextStyle(
                                    fontFamily: 'Century Gothic',
                                    fontSize: 17,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: boardStatusColor(s(m['status']))
                                      .withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  s(m['status']),
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: boardStatusColor(s(m['status'])),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          _kv(locale.t('Aina', 'Type'), s(m['meeting_type'])),
                          _kv(
                            locale.t('Kamati', 'Committee'),
                            s(committee['committee_name']),
                          ),
                          _kv(locale.t('Tarehe', 'Date'), s(m['meeting_date'])),
                          _kv(locale.t('Muda', 'Time'), time),
                          _kv(locale.t('Ukumbi', 'Venue'), s(m['venue'])),
                          _kv(
                            locale.t('Mwenyekiti', 'Chair'),
                            s(chair['full_name']),
                          ),
                          _kv(locale.t('Ajenda', 'Agenda'), s(m['agenda'])),
                          _kv(locale.t('Maelezo', 'Notes'), s(m['notes'])),
                        ],
                      ),
                    ),
                    if (attendees.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      Text(
                        '${locale.t('Wahudhuriaji', 'Attendees')} (${attendees.length})',
                        style: const TextStyle(
                          fontFamily: 'Century Gothic',
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final a in attendees)
                            Chip(
                              label: Text(s(a['full_name'])),
                              backgroundColor: ctx.palette.chip,
                              side: BorderSide(color: ctx.palette.border),
                            ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 16),
                    Text(
                      '${locale.t('Maoni', 'Comments')} (${comments.length})',
                      style: const TextStyle(
                        fontFamily: 'Century Gothic',
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (comments.isEmpty)
                      Text(
                        locale.t('Hakuna maoni bado', 'No comments yet'),
                        style: TextStyle(color: ctx.palette.muted),
                      ),
                    for (final c in comments)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _card(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      s(asMap(c['member'])['full_name']),
                                      style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        color: ctx.palette.text,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    s(c['created_at']),
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: ctx.palette.muted,
                                    ),
                                  ),
                                ],
                              ),
                              if (c['was_absent'] == true)
                                Text(
                                  locale.t('Hakuwepo', 'Was absent'),
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: AppColors.warning,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              const SizedBox(height: 6),
                              Text(
                                s(c['body']),
                                style: TextStyle(color: ctx.palette.text),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (canComment)
              Container(
                padding: EdgeInsets.fromLTRB(
                  12,
                  8,
                  8,
                  8 +
                      MediaQuery.of(ctx).padding.bottom +
                      RoleNavInset.clearOf(ctx),
                ),
                decoration: BoxDecoration(
                  color: ctx.palette.sheet,
                  border: Border(top: BorderSide(color: ctx.palette.border)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _comment,
                        minLines: 1,
                        maxLines: 4,
                        style: TextStyle(color: ctx.palette.text),
                        decoration: InputDecoration(
                          hintText: locale.t(
                            'Andika maoni…',
                            'Write a comment…',
                          ),
                          filled: true,
                          fillColor: ctx.palette.chip,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 10,
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: _sending
                          ? null
                          : () async {
                              if (_comment.text.trim().length < 2) return;
                              setState(() => _sending = true);
                              try {
                                final res = await api.commentMeeting(
                                  widget.meetingId,
                                  _comment.text.trim(),
                                );
                                _comment.clear();
                                if (!ctx.mounted) return;
                                showAppToast(
                                  ctx,
                                  s(res['message']).isEmpty
                                      ? locale.t(
                                          'Maoni yametumwa',
                                          'Comment posted',
                                        )
                                      : s(res['message']),
                                );
                                setState(() => _reloadKey++);
                              } catch (e) {
                                if (!ctx.mounted) return;
                                showAppToast(
                                  ctx,
                                  friendlyError(e),
                                  error: true,
                                );
                              } finally {
                                if (mounted) setState(() => _sending = false);
                              }
                            },
                      icon: const Icon(
                        Icons.send_rounded,
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}
