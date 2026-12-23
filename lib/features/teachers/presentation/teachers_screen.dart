import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/l10n/locale_provider.dart';
import '../../../core/widgets/app_list_card.dart';
import '../../../core/widgets/app_screen_scaffold.dart';

class TeachersScreen extends StatelessWidget {
  final bool embedded;

  const TeachersScreen({super.key, this.embedded = false});

  static const _teachers = [
    ('Mr. James Wilson', 'Mathematics', 'TR-1001', 'Form 3–4'),
    ('Ms. Amina Hassan', 'English', 'TR-1002', 'Form 1–2'),
    ('Mr. Peter Kimaro', 'Physics', 'TR-1003', 'Form 3–4'),
    ('Ms. Grace Mushi', 'Biology', 'TR-1004', 'Form 2–4'),
    ('Mr. Ali Juma', 'History', 'TR-1005', 'Form 1–3'),
    ('Ms. Rose Mwakyusa', 'Kiswahili', 'TR-1006', 'Form 1–4'),
  ];

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleProvider>();
    return AppScreenScaffold(
      title: locale.t('Walimu', 'Teachers'),
      subtitle: locale.t(
        '${_teachers.length} walimu',
        '${_teachers.length} teachers',
      ),
      showBack: !embedded,
      body: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        itemCount: _teachers.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, i) {
          final t = _teachers[i];
          return AppListCard(
            icon: Icons.person_rounded,
            iconColor: const Color(0xFFF9A825),
            title: t.$1,
            category: t.$2,
            meta: t.$3,
            status: t.$4,
            trailing: locale.t('Hai', 'Active'),
            onTap: () {},
          );
        },
      ),
    );
  }
}
