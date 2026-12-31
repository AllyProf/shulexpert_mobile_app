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
import '../../shell/presentation/role_bottom_nav.dart';
import '../data/board_api.dart';
import '../data/board_provider.dart';
import 'board_widgets.dart';

/// Compose an in-app board message. Returns the success message or null.
Future<String?> showComposeSheet(
  BuildContext context, {
  required List<Map<String, dynamic>> members,
  Set<String> preselected = const {},
}) {
  final api = context.read<BoardApi>();
  final locale = context.read<LocaleProvider>();
  final subject = TextEditingController();
  final body = TextEditingController();
  var sendTo = preselected.isEmpty ? 'all' : 'selected';
  var chosen = {...preselected};
  final options = memberOptions(members);

  return showFormSheet(
    context: context,
    title: locale.t('Ujumbe mpya', 'New message'),
    submitLabel: locale.t('Tuma', 'Send'),
    fields: (ctx, set) => [
      BoardTextField(label: locale.t('Kichwa', 'Subject'), controller: subject),
      AppSheetField(
        label: locale.t('Tuma kwa', 'Send to'),
        value: sendTo == 'all'
            ? locale.t('Wajumbe wote', 'All members')
            : locale.t('Wajumbe maalum', 'Selected members'),
        placeholder: locale.t('Chagua', 'Choose'),
        onTap: () async {
          final picked = await pickFromSheet(
            context: ctx,
            title: locale.t('Tuma kwa', 'Send to'),
            options: [
              AppPickerOption(
                id: 'all',
                label: locale.t('Wajumbe wote', 'All members'),
              ),
              AppPickerOption(
                id: 'selected',
                label: locale.t('Wajumbe maalum', 'Selected members'),
              ),
            ],
          );
          if (picked != null) set(() => sendTo = picked.id);
        },
      ),
      if (sendTo == 'selected')
        AppSheetField(
          label: locale.t('Wajumbe', 'Members'),
          value: chosen.isEmpty ? null : '${chosen.length} selected',
          placeholder: locale.t('Chagua wajumbe', 'Choose members'),
          icon: Icons.groups_rounded,
          onTap: () async {
            final res = await pickMulti(
              context: ctx,
              title: locale.t('Wajumbe', 'Members'),
              doneLabel: locale.t('Weka', 'Done'),
              options: options,
              selected: chosen,
            );
            if (res != null) set(() => chosen = res);
          },
        ),
      BoardTextField(
        label: locale.t('Ujumbe', 'Message'),
        controller: body,
        maxLines: 5,
      ),
    ],
    onSubmit: () async {
      if (subject.text.trim().isEmpty || body.text.trim().length < 2) {
        throw FormError(
          locale.t('Jaza kichwa na ujumbe', 'Enter a subject and message'),
        );
      }
      if (sendTo == 'selected' && chosen.isEmpty) {
        throw FormError(
          locale.t('Chagua angalau mjumbe mmoja', 'Pick at least one member'),
        );
      }
      final res = await api.compose({
        'subject': subject.text.trim(),
        'body': body.text.trim(),
        'send_to': sendTo,
        if (sendTo == 'selected')
          'member_ids': chosen.map((e) => int.parse(e)).toList(),
      });
      return s(res['message']).isEmpty
          ? locale.t('Ujumbe umetumwa', 'Message sent')
          : s(res['message']);
    },
  );
}

class BoardMessagesScreen extends StatelessWidget {
  final bool embedded;
  final VoidCallback? onBack;
  const BoardMessagesScreen({
    super.key,
    this.embedded = false,
    this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleProvider>();
    final api = context.read<BoardApi>();
    final board = context.read<BoardProvider>();

    return BoardDataScreen(
      title: locale.t('Ujumbe', 'Messages'),
      showBack: !embedded || onBack != null,
      onBack: onBack,
      subtitle: locale.t('Kikasha na kilichotumwa', 'Inbox and sent'),
      loader: api.messages,
      onLoaded: (d) => board.setUnread(asInt(d['unread']) ?? 0),
      fabBuilder: (ctx, data, reload) {
        if (data['can_compose'] != true) return null;
        final members = asMaps(asMap(data['options'])['board_members']);
        return boardFab(ctx, locale.t('Andika', 'Compose'), () async {
          final msg = await showComposeSheet(ctx, members: members);
          if (msg != null && ctx.mounted) {
            showAppToast(ctx, msg);
            await reload();
          }
        });
      },
      builder: (ctx, data, reload) {
        final inbox = asMaps(data['inbox']);
        final sent = asMaps(data['sent']);
        return DefaultTabController(
          length: 2,
          child: Column(
            children: [
              TabBar(
                labelColor: AppColors.primary,
                unselectedLabelColor: ctx.palette.muted,
                indicatorColor: AppColors.primary,
                tabs: [
                  Tab(
                    text: (asInt(data['unread']) ?? 0) > 0
                        ? '${locale.t('Kikasha', 'Inbox')} (${data['unread']})'
                        : locale.t('Kikasha', 'Inbox'),
                  ),
                  Tab(text: locale.t('Zilizotumwa', 'Sent')),
                ],
              ),
              Expanded(
                child: TabBarView(
                  children: [
                    boardListView(
                      context: ctx,
                      count: inbox.length,
                      reload: reload,
                      emptyTitle: locale.t('Hakuna ujumbe', 'No messages'),
                      itemBuilder: (_, i) {
                        final m = inbox[i];
                        final unread = m['is_read'] == false;
                        final sender = asMap(m['sender']);
                        return AppListCard(
                          icon: unread
                              ? Icons.mark_email_unread_rounded
                              : Icons.drafts_rounded,
                          iconColor: unread
                              ? AppColors.primary
                              : AppColors.textHint,
                          title: s(m['subject']),
                          category: s(sender['full_name']),
                          meta: s(m['created_at']),
                          status: unread
                              ? locale.t('Mpya', 'New')
                              : locale.t('Imesomwa', 'Read'),
                          statusColor: unread
                              ? AppColors.primary
                              : AppColors.success,
                          statusIcon: unread
                              ? Icons.fiber_manual_record
                              : Icons.check_circle_rounded,
                          onTap: () async {
                            await ctx.push('/board/messages/${m['messageID']}');
                            await reload();
                          },
                        );
                      },
                    ),
                    boardListView(
                      context: ctx,
                      count: sent.length,
                      reload: reload,
                      emptyTitle: locale.t(
                        'Hakuna kilichotumwa',
                        'Nothing sent',
                      ),
                      itemBuilder: (_, i) {
                        final m = sent[i];
                        return AppListCard(
                          icon: Icons.send_rounded,
                          iconColor: const Color(0xFF1565C0),
                          title: s(m['subject']),
                          category:
                              '${m['recipients_count'] ?? m['recipient_count'] ?? 0} ${locale.t('wapokeaji', 'recipients')}',
                          meta: s(m['created_at']),
                          onTap: () async {
                            await ctx.push('/board/messages/${m['messageID']}');
                            await reload();
                          },
                        );
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class BoardMessageDetailScreen extends StatefulWidget {
  final int messageId;
  const BoardMessageDetailScreen({super.key, required this.messageId});

  @override
  State<BoardMessageDetailScreen> createState() =>
      _BoardMessageDetailScreenState();
}

class _BoardMessageDetailScreenState extends State<BoardMessageDetailScreen> {
  final _reply = TextEditingController();
  bool _sending = false;
  int _reloadKey = 0;
  bool _markedRead = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _markRead());
  }

  Future<void> _markRead() async {
    if (_markedRead) return;
    _markedRead = true;
    try {
      final api = context.read<BoardApi>();
      final board = context.read<BoardProvider>();
      final res = await api.markMessageRead(widget.messageId);
      if (!mounted) return;
      final data = asMap(res['data']);
      final unread = asInt(res['unread']) ?? asInt(data['unread']);
      if (unread != null) {
        board.setUnread(unread);
      } else {
        await board.refreshUnread();
      }
    } catch (_) {
      // Non-blocking — detail still loads.
    }
  }

  @override
  void dispose() {
    _reply.dispose();
    super.dispose();
  }

  Widget _bubble(Map<String, dynamic> m) {
    final palette = context.palette;
    final sender = asMap(m['sender']);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  s(sender['full_name']),
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                    color: palette.text,
                  ),
                ),
              ),
              Text(
                s(m['created_at']),
                style: TextStyle(
                  fontSize: 11,
                  color: palette.muted,
                ),
              ),
            ],
          ),
          if (s(sender['position_name']).isNotEmpty)
            Text(
              s(sender['position_name']),
              style: TextStyle(
                fontSize: 12,
                color: palette.muted,
              ),
            ),
          const SizedBox(height: 10),
          Text(
            s(m['body']),
            style: TextStyle(fontSize: 14, height: 1.4, color: palette.text),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleProvider>();
    final api = context.read<BoardApi>();
    final board = context.read<BoardProvider>();

    return BoardDataScreen(
      key: ValueKey(_reloadKey),
      title: locale.t('Ujumbe', 'Message'),
      loader: () => api.message(widget.messageId),
      onLoaded: (d) => board.setUnread(asInt(d['unread']) ?? 0),
      builder: (ctx, data, reload) {
        final message = asMap(data['message']);
        final thread = asMaps(data['thread']);
        final canReply = data['can_reply'] == true;
        final recipients = asMaps(message['recipients']);
        return Column(
          children: [
            Expanded(
              child: RefreshIndicator(
                color: AppColors.primary,
                onRefresh: reload,
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Text(
                      s(message['subject']),
                      style: const TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 12),
                    _bubble(message),
                    if (recipients.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Text(
                        locale.t('Wapokeaji', 'Recipients'),
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontFamily: 'Century Gothic',
                        ),
                      ),
                      const SizedBox(height: 6),
                      for (final r in recipients)
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(
                            r['is_read'] == true
                                ? Icons.done_all_rounded
                                : Icons.done_rounded,
                            color: r['is_read'] == true
                                ? AppColors.success
                                : AppColors.textHint,
                          ),
                          title: Text(
                            s(asMap(r['member'])['full_name']).isEmpty
                                ? s(r['full_name'])
                                : s(asMap(r['member'])['full_name']),
                          ),
                        ),
                    ],
                    if (thread.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      Text(
                        locale.t('Mazungumzo', 'Conversation'),
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontFamily: 'Century Gothic',
                        ),
                      ),
                      const SizedBox(height: 8),
                      for (final t in thread)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: _bubble(t),
                        ),
                    ],
                  ],
                ),
              ),
            ),
            if (canReply)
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
                        controller: _reply,
                        minLines: 1,
                        maxLines: 4,
                        style: TextStyle(color: ctx.palette.text),
                        decoration: InputDecoration(
                          hintText: locale.t('Andika jibu…', 'Write a reply…'),
                          filled: true,
                          fillColor: ctx.palette.chip,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(22),
                            borderSide: BorderSide.none,
                          ),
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
                              if (_reply.text.trim().length < 2) return;
                              setState(() => _sending = true);
                              try {
                                final res = await api.reply(
                                  widget.messageId,
                                  _reply.text.trim(),
                                );
                                _reply.clear();
                                if (!ctx.mounted) return;
                                showAppToast(
                                  ctx,
                                  s(res['message']).isEmpty
                                      ? locale.t('Jibu limetumwa', 'Reply sent')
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
