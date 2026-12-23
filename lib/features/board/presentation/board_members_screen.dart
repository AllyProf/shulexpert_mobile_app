import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_picker_sheet.dart';
import '../../../core/widgets/app_sheet_field.dart';
import '../data/board_api.dart';
import 'board_messages_screen.dart';
import 'board_widgets.dart';

Future<String?> _showSmsSheet(
  BuildContext context, {
  required List<Map<String, dynamic>> members,
  Set<String> preselected = const {},
}) {
  final api = context.read<BoardApi>();
  final locale = context.read<LocaleProvider>();
  final text = TextEditingController();
  var sendTo = preselected.isEmpty ? 'all' : 'selected';
  var chosen = {...preselected};
  final withPhone = members.where((m) => s(m['phone']).isNotEmpty).toList();
  final options = memberOptions(withPhone);

  return showFormSheet(
    context: context,
    title: locale.t('Tuma SMS', 'Send SMS'),
    submitLabel: locale.t('Tuma SMS', 'Send SMS'),
    fields: (ctx, set) => [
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
        label: locale.t('Ujumbe (herufi 3-480)', 'Message (3-480 characters)'),
        controller: text,
        maxLines: 4,
      ),
    ],
    onSubmit: () async {
      final msg = text.text.trim();
      if (msg.length < 3 || msg.length > 480) {
        throw FormError(
          locale.t(
            'Ujumbe uwe herufi 3 hadi 480',
            'Message must be 3-480 characters',
          ),
        );
      }
      if (sendTo == 'selected' && chosen.isEmpty) {
        throw FormError(
          locale.t('Chagua angalau mjumbe mmoja', 'Pick at least one member'),
        );
      }
      final res = await api.sendSms({
        'message': msg,
        'send_to': sendTo,
        if (sendTo == 'selected')
          'member_ids': chosen.map((e) => int.parse(e)).toList(),
      });
      return s(res['message']).isEmpty
          ? locale.t('SMS imetumwa', 'SMS sent')
          : s(res['message']);
    },
  );
}

class BoardMembersScreen extends StatelessWidget {
  const BoardMembersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleProvider>();
    final api = context.read<BoardApi>();

    return BoardDataScreen(
      title: locale.t('Wajumbe', 'Members'),
      subtitle: locale.t('Orodha ya bodi', 'Board directory'),
      loader: api.members,
      actionsBuilder: (ctx, data, reload) {
        final members = asMaps(data['members']);
        final canSms =
            data['can_message_members'] == true && data['sms_enabled'] == true;
        return [
          if (canSms)
            IconButton(
              tooltip: 'SMS',
              onPressed: () async {
                final msg = await _showSmsSheet(ctx, members: members);
                if (msg != null && ctx.mounted) showAppToast(ctx, msg);
              },
              icon: const Icon(Icons.sms_rounded, color: Colors.white),
            ),
        ];
      },
      builder: (ctx, data, reload) {
        final members = asMaps(data['members']);
        final canMsg = data['can_compose_messages'] == true;
        final canSms =
            data['can_message_members'] == true && data['sms_enabled'] == true;
        return boardListView(
          context: ctx,
          count: members.length,
          reload: reload,
          emptyTitle: locale.t('Hakuna wajumbe', 'No members'),
          bottomPadding: 24,
          itemBuilder: (_, i) {
            final m = members[i];
            final isMe = m['is_me'] == true;
            final name = s(m['full_name']).trim();
            final position = s(m['position_name']).trim();
            final phone = s(m['phone']).trim();
            final email = s(m['email']).trim();
            final hasPhone = phone.isNotEmpty;
            final hasEmail = email.isNotEmpty;
            final showMsg = !isMe && canMsg;
            final showSms = !isMe && canSms && hasPhone;
            final palette = ctx.palette;
            final ink = palette.isDark ? palette.text : Colors.black;
            final blushBg = palette.isDark
                ? AppColors.primary.withValues(alpha: 0.14)
                : const Color(0xFFFFF5F5);
            final blushBorder = palette.isDark
                ? AppColors.primary.withValues(alpha: 0.3)
                : const Color(0xFFF2D0D0);

            return Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: palette.card,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: palette.border, width: 0.9),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: blushBg,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: blushBorder, width: 0.9),
                        ),
                        child: Text(
                          name.isEmpty ? '?' : name[0].toUpperCase(),
                          style: TextStyle(
                            fontFamily: 'Century Gothic',
                            color: AppColors.primary,
                            fontWeight: FontWeight.w800,
                            fontSize: 19,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    name.isEmpty ? '—' : name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontFamily: 'Century Gothic',
                                      fontSize: 15,
                                      fontWeight: FontWeight.w800,
                                      color: ink,
                                    ),
                                  ),
                                ),
                                if (isMe) ...[
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.primary.withValues(
                                        alpha: 0.12,
                                      ),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      locale.t('Mimi', 'You'),
                                      style: const TextStyle(
                                        fontFamily: 'Century Gothic',
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.primary,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            if (position.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: blushBg,
                                  borderRadius: BorderRadius.circular(5),
                                  border: Border.all(
                                    color: blushBorder,
                                    width: 0.8,
                                  ),
                                ),
                                child: Text(
                                  position,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontFamily: 'Century Gothic',
                                    fontSize: 11.5,
                                    color: AppColors.primary,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (hasPhone || hasEmail) ...[
                    const SizedBox(height: 10),
                    Divider(height: 1, color: palette.border),
                    const SizedBox(height: 10),
                    if (hasPhone)
                      Row(
                        children: [
                          Icon(
                            Icons.phone_outlined,
                            size: 15,
                            color: palette.muted,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              phone,
                              style: TextStyle(
                                fontFamily: 'Century Gothic',
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: ink,
                              ),
                            ),
                          ),
                        ],
                      ),
                    if (hasPhone && hasEmail) const SizedBox(height: 6),
                    if (hasEmail)
                      Row(
                        children: [
                          Icon(
                            Icons.email_outlined,
                            size: 15,
                            color: palette.muted,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              email,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: 'Century Gothic',
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: palette.muted,
                              ),
                            ),
                          ),
                        ],
                      ),
                  ],
                  if (showMsg || showSms) ...[
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        if (showMsg)
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () async {
                                final msg = await showComposeSheet(
                                  ctx,
                                  members: members,
                                  preselected: {'${m['memberID']}'},
                                );
                                if (msg != null && ctx.mounted) {
                                  showAppToast(ctx, msg);
                                }
                              },
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.primary,
                                side: BorderSide(
                                  color: AppColors.primary.withValues(
                                    alpha: 0.45,
                                  ),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 8,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              ),
                              icon: const Icon(Icons.mail_outline_rounded, size: 16),
                              label: Text(
                                locale.t('Ujumbe', 'Message'),
                                style: const TextStyle(
                                  fontFamily: 'Century Gothic',
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                        if (showMsg && showSms) const SizedBox(width: 8),
                        if (showSms)
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: () async {
                                final msg = await _showSmsSheet(
                                  ctx,
                                  members: members,
                                  preselected: {'${m['memberID']}'},
                                );
                                if (msg != null && ctx.mounted) {
                                  showAppToast(ctx, msg);
                                }
                              },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF2E7D32),
                                foregroundColor: Colors.white,
                                elevation: 0,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 8,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              ),
                              icon: const Icon(Icons.sms_outlined, size: 16),
                              label: const Text(
                                'SMS',
                                style: TextStyle(
                                  fontFamily: 'Century Gothic',
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            );
          },
        );
      },
    );
  }
}
