import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/capabilities/cap_module.dart';
import '../../../core/capabilities/open_assigned_module.dart';
import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import '../../../core/widgets/pressable.dart';
import '../../../core/widgets/system_alerts_strip.dart';
import '../../auth/data/auth_provider.dart';
import '../../dashboard/presentation/widgets/home_chrome.dart';
import '../../profile/presentation/account_screen.dart';
import '../../teacher/presentation/teacher_feedback_screen.dart';
import '../../teacher/presentation/teacher_store_requisitions_screen.dart';
import '../../teacher/presentation/teacher_system_attendance_screen.dart';

/// Staff home is one tile per assigned function (`capabilities.modules`).
class StaffHomeScreen extends StatefulWidget {
  final int initialTab;
  const StaffHomeScreen({super.key, this.initialTab = 0});

  @override
  State<StaffHomeScreen> createState() => _StaffHomeScreenState();
}

class _StaffHomeScreenState extends State<StaffHomeScreen>
    with WidgetsBindingObserver {
  late int _index;

  @override
  void initState() {
    super.initState();
    _index = widget.initialTab.clamp(0, 4);
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<AuthProvider>().refreshCapabilities();
    });
  }

  @override
  void didUpdateWidget(covariant StaffHomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialTab != widget.initialTab) {
      _index = widget.initialTab.clamp(0, 4);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      context.read<AuthProvider>().refreshCapabilities();
    }
  }

  @override
  Widget build(BuildContext context) {
    void goHome() => setState(() => _index = 0);
    void openProfile() => setState(() => _index = 4);

    final stackIndex = switch (_index) {
      1 => 1,
      3 => 2,
      4 => 3,
      _ => 0,
    };

    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: IndexedStack(
        index: stackIndex,
        children: [
          _StaffHomeTab(onOpenProfile: openProfile),
          _StaffServicesTab(
            onBack: goHome,
            onOpenProfile: openProfile,
          ),
          const TeacherFeedbackScreen.suggestions(),
          AccountScreen(embedded: true, onBack: goHome),
        ],
      ),
    );
  }
}

class _StaffHomeTab extends StatelessWidget {
  final VoidCallback onOpenProfile;
  const _StaffHomeTab({required this.onOpenProfile});

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final auth = context.watch<AuthProvider>();
    final modules = auth.assignedModules;
    final subtitle = auth.positionName.isEmpty
        ? l.t('Mfanyakazi', 'Staff')
        : auth.positionName;

    return Scaffold(
      backgroundColor: context.palette.header,
      body: Column(
        children: [
          SafeArea(
            bottom: false,
            child: HomeProfileBar(
              unread: 0,
              subtitle: subtitle,
              photoUrl: auth.photo,
              onBellTap: onOpenProfile,
              onContextTap: onOpenProfile,
            ),
          ),
          Expanded(
            child: Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: context.palette.page,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(28),
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: RefreshIndicator(
                color: AppColors.primary,
                onRefresh: () => context.read<AuthProvider>().refreshCapabilities(),
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 18, 16, 110),
                  children: [
                    const SystemAlertsStrip(),
                    Text(
                      l.t('Kazi zilizokabidhiwa', 'Assigned functions'),
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: context.palette.text,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      l.t(
                        'Tile zinafuata nafasi uliyopewa. Zinabadilika baada ya admin kubadili kazi.',
                        'Tiles follow the roles assigned to you. They update when admin changes your functions.',
                      ),
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 12,
                        color: context.palette.muted,
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (modules.isEmpty)
                      AppEmptyState(
                        title: l.t(
                          'Hakuna kazi iliyokabidhiwa',
                          'No functions assigned',
                        ),
                        subtitle: l.t(
                          'Admin bado hajaongeza Transport, Hostel au moduli nyingine kwenye nafasi yako.',
                          'Admin has not added Transport, Hostel or another module to your profession yet.',
                        ),
                      )
                    else
                      _ModuleGrid(modules: modules),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StaffServicesTab extends StatelessWidget {
  final VoidCallback onBack;
  final VoidCallback onOpenProfile;
  const _StaffServicesTab({
    required this.onBack,
    required this.onOpenProfile,
  });

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final auth = context.watch<AuthProvider>();
    final modules = auth.assignedModules;

    void open(Widget page) => Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => page),
    );

    return AppScreenScaffold(
      title: l.t('Huduma', 'Services'),
      subtitle: l.t('Kazi na akaunti', 'Functions and account'),
      showBack: true,
      onBack: onBack,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 40),
        children: [
          if (modules.isNotEmpty) ...[
            _ModuleGrid(modules: modules),
            const SizedBox(height: 18),
          ],
          HomeServicesActionGrid(
            items: [
              (
                Icons.fingerprint_rounded,
                AppColors.primary,
                l.t('Ingia kazini', 'Sign in'),
                () => open(const TeacherSystemAttendanceScreen()),
              ),
              (
                Icons.calculate_rounded,
                AppColors.primary,
                l.t('Zana za Hisabati', 'Mathematics Toolkit'),
                () => context.push('/math-toolkit'),
              ),
              (
                Icons.edit_note_rounded,
                const Color(0xFF00897B),
                l.t('Daftari langu', 'My Notebook'),
                () => context.push('/notebook'),
              ),
              (
                Icons.view_in_ar_rounded,
                const Color(0xFF5E35B1),
                l.t('Kujifunza kwa 3D', 'Interactive Learning'),
                () => context.push('/learning'),
              ),
              (
                Icons.checklist_rounded,
                const Color(0xFF1565C0),
                l.t('Kazi (SGPM)', 'SGPM Tasks'),
                () => context.push('/staff/sgpm'),
              ),
              (
                Icons.insights_rounded,
                const Color(0xFF2E7D32),
                l.t('Utendaji', 'Scorecard'),
                () => context.push('/staff/scorecard'),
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
                Icons.report_outlined,
                const Color(0xFFD81B60),
                l.t('Matukio', 'Incidents'),
                () => open(const TeacherFeedbackScreen.incidents()),
              ),
              (
                Icons.campaign_rounded,
                const Color(0xFFEF6C00),
                l.t('Matangazo', 'Announcements'),
                () => context.push('/staff/announcements'),
              ),
              (
                Icons.person_rounded,
                AppColors.primary,
                l.t('Wasifu', 'Profile'),
                onOpenProfile,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ModuleGrid extends StatelessWidget {
  final List<CapModule> modules;
  const _ModuleGrid({required this.modules});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: modules.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 4,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: 0.7,
      ),
      itemBuilder: (context, i) {
        final m = modules[i];
        return Pressable(
          delay: Duration(milliseconds: 30 * i),
          onTap: () => openAssignedModule(context, m),
          child: Container(
            padding: const EdgeInsets.fromLTRB(4, 10, 4, 8),
            decoration: BoxDecoration(
              color: palette.chip,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(m.icon, color: m.color, size: 28),
                const SizedBox(height: 6),
                Text(
                  m.label,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                    color: palette.text,
                    height: 1.1,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
