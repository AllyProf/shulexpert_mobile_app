import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_list_card.dart';
import '../../../core/widgets/app_picker_sheet.dart';
import '../../../core/widgets/app_sheet_field.dart';
import '../data/board_api.dart';
import 'board_widgets.dart';

class BoardCommitteesScreen extends StatelessWidget {
  const BoardCommitteesScreen({super.key});

  Future<String?> _create(BuildContext context) {
    final api = context.read<BoardApi>();
    final locale = context.read<LocaleProvider>();
    final name = TextEditingController();
    final desc = TextEditingController();
    var status = 'Active';
    String? formed;

    return showFormSheet(
      context: context,
      title: locale.t('Kamati mpya', 'New committee'),
      submitLabel: locale.t('Hifadhi', 'Save'),
      fields: (ctx, set) => [
        BoardTextField(
          label: locale.t('Jina la kamati', 'Committee name'),
          controller: name,
        ),
        BoardTextField(
          label: locale.t('Maelezo', 'Description'),
          controller: desc,
          maxLines: 3,
        ),
        AppSheetField(
          label: locale.t('Hali', 'Status'),
          value: status,
          placeholder: locale.t('Chagua', 'Choose'),
          onTap: () async {
            final p = await pickFromSheet(
              context: ctx,
              title: locale.t('Hali', 'Status'),
              options: const [
                AppPickerOption(id: 'Active', label: 'Active'),
                AppPickerOption(id: 'Inactive', label: 'Inactive'),
              ],
            );
            if (p != null) set(() => status = p.id);
          },
        ),
        AppSheetField(
          label: locale.t('Tarehe ya kuundwa', 'Formed date'),
          value: formed,
          placeholder: locale.t('Chagua tarehe', 'Pick date'),
          icon: Icons.calendar_today_rounded,
          onTap: () async {
            final d = await pickDateString(ctx, initial: formed);
            if (d != null) set(() => formed = d);
          },
        ),
      ],
      onSubmit: () async {
        if (name.text.trim().isEmpty) {
          throw FormError(
            locale.t('Weka jina la kamati', 'Enter the committee name'),
          );
        }
        final res = await api.createCommittee({
          'committee_name': name.text.trim(),
          if (desc.text.trim().isNotEmpty) 'description': desc.text.trim(),
          'status': status,
          if (formed != null) 'formed_date': formed,
        });
        return s(res['message']).isEmpty
            ? locale.t('Kamati imeundwa', 'Committee created')
            : s(res['message']);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleProvider>();
    final api = context.read<BoardApi>();

    return BoardDataScreen(
      title: locale.t('Kamati', 'Committees'),
      subtitle: locale.t('Kamati za bodi', 'Board committees'),
      loader: api.committees,
      fabBuilder: (ctx, data, reload) {
        if (data['can_manage'] != true) return null;
        return boardFab(ctx, locale.t('Kamati mpya', 'New'), () async {
          final msg = await _create(ctx);
          if (msg != null && ctx.mounted) {
            showAppToast(ctx, msg);
            await reload();
          }
        });
      },
      builder: (ctx, data, reload) {
        final list = asMaps(data['committees']);
        return boardListView(
          context: ctx,
          count: list.length,
          reload: reload,
          emptyTitle: locale.t('Hakuna kamati', 'No committees yet'),
          itemBuilder: (_, i) {
            final c = list[i];
            return AppListCard(
              icon: Icons.account_tree_rounded,
              iconColor: const Color(0xFF7E57C2),
              title: s(c['committee_name']),
              category: s(c['committee_code']),
              meta:
                  '${c['members_count'] ?? 0} ${locale.t('wajumbe', 'members')}${s(c['formed_date']).isEmpty ? '' : ' · ${s(c['formed_date'])}'}',
              status: s(c['status']),
              statusColor: boardStatusColor(s(c['status'])) == AppColors.warning
                  ? AppColors.textHint
                  : boardStatusColor(s(c['status'])),
              onTap: s(c['description']).isEmpty
                  ? null
                  : () => showDialog<void>(
                      context: ctx,
                      builder: (_) => AlertDialog(
                        title: Text(s(c['committee_name'])),
                        content: Text(s(c['description'])),
                      ),
                    ),
            );
          },
        );
      },
    );
  }
}
