import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import '../../../core/widgets/language_picker_sheet.dart';
import '../../../core/widgets/pressable.dart';
import '../../teacher/presentation/teacher_feedback_screen.dart';
import '../../teacher/presentation/teacher_goals_screens.dart';
import '../../announcements/presentation/announcements_screen.dart';
import '../../teacher/presentation/teacher_store_requisitions_screen.dart';
import '../../teacher/presentation/teacher_system_attendance_screen.dart';

/// Simple services grid — balances bottom nav like teacher Huduma.
class WatchmanServicesScreen extends StatelessWidget {
  final bool embedded;
  final VoidCallback? onBack;
  final VoidCallback onRegister;
  final VoidCallback onOpenVisitors;
  final VoidCallback onOpenProfile;

  const WatchmanServicesScreen({
    super.key,
    required this.onRegister,
    required this.onOpenVisitors,
    required this.onOpenProfile,
    this.embedded = false,
    this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    void open(Widget page) =>
        Navigator.of(context)
            .push(MaterialPageRoute<void>(builder: (_) => page));

    final items = [
      (
        Icons.fingerprint_rounded,
        AppColors.primary,
        l.t('Ingia kazini', 'Sign in'),
        () => open(const TeacherSystemAttendanceScreen()),
      ),
      (
        Icons.person_add_alt_1_rounded,
        AppColors.primary,
        l.t('Sajili mgeni', 'Register visitor'),
        onRegister,
      ),
      (
        Icons.badge_outlined,
        const Color(0xFF1565C0),
        l.t('Wageni leo', 'Visitors today'),
        onOpenVisitors,
      ),
      (
        Icons.edit_note_rounded,
        const Color(0xFF00897B),
        l.t('Daftari langu', 'My Notebook'),
        () => context.push('/notebook'),
      ),
      (
        Icons.checklist_rounded,
        const Color(0xFF1565C0),
        l.t('Kazi (SGPM)', 'SGPM Tasks'),
        () => open(const TeacherSgpmScreen()),
      ),
      (
        Icons.inventory_2_rounded,
        const Color(0xFF00897B),
        l.t('Ombi la Stoo', 'Requisitions'),
        () => open(const TeacherStoreRequisitionsScreen()),
      ),
      (
        Icons.lightbulb_rounded,
        const Color(0xFFEF6C00),
        l.t('Mapendekezo', 'Suggestions'),
        () => open(const TeacherFeedbackScreen.suggestions()),
      ),
      (
        Icons.report_problem_rounded,
        const Color(0xFFC62828),
        l.t('Matukio', 'Incidents'),
        () => open(const TeacherFeedbackScreen.incidents()),
      ),
      (
        Icons.campaign_rounded,
        const Color(0xFFEF6C00),
        l.t('Matangazo', 'Announcements'),
        () => open(const TeacherAnnouncementsScreen()),
      ),
      (
        Icons.person_outline_rounded,
        const Color(0xFF2E7D32),
        l.t('Wasifu', 'Profile'),
        onOpenProfile,
      ),
      (
        Icons.language_rounded,
        const Color(0xFFEF6C00),
        l.t('Lugha', 'Language'),
        () => showLanguagePickerSheet(context),
      ),
    ];

    return AppScreenScaffold(
      title: l.t('Huduma', 'Services'),
      subtitle: l.t('Menyu ya watchman', 'Watchman menu'),
      showBack: !embedded || onBack != null,
      onBack: onBack,
      body: GridView.builder(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
        itemCount: items.length,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 1.25,
        ),
        itemBuilder: (context, i) {
          final it = items[i];
          final palette = context.palette;
          return Pressable(
            delay: Duration(milliseconds: 35 * i),
            onTap: it.$4,
            child: Container(
              decoration: BoxDecoration(
                color: palette.card,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: palette.border, width: 0.8),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x0A101828),
                    blurRadius: 12,
                    offset: Offset(0, 4),
                  ),
                ],
              ),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: it.$2.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(it.$1, color: it.$2, size: 26),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      it.$3,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: palette.text,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
