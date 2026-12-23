import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_list_card.dart';
import '../../../core/widgets/app_screen_scaffold.dart';

class TimetableScreen extends StatelessWidget {
  const TimetableScreen({super.key});

  static const _slots = [
    ('Mathematics', 'Form 3A', 'TT-0800', 'Room 12', '08:00'),
    ('English', 'Form 3A', 'TT-0840', 'Room 12', '08:40'),
    ('Physics', 'Form 4B', 'TT-0940', 'Lab 1', '09:40'),
    ('Biology', 'Form 2C', 'TT-1020', 'Lab 2', '10:20'),
    ('Kiswahili', 'Form 1A', 'TT-1120', 'Room 4', '11:20'),
    ('History', 'Form 3B', 'TT-1200', 'Room 8', '12:00'),
  ];

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleProvider>();
    return AppScreenScaffold(
      title: locale.t('Ratiba', 'Timetable'),
      subtitle: locale.t('Leo', 'Today'),
      body: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        itemCount: _slots.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, i) {
          final s = _slots[i];
          return AppListCard(
            icon: Icons.schedule_rounded,
            iconColor: AppColors.primary,
            title: s.$1,
            category: s.$2,
            meta: s.$3,
            status: s.$4,
            trailing: s.$5,
            onTap: () {},
          );
        },
      ),
    );
  }
}
