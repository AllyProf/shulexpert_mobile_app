import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import '../../dashboard/presentation/widgets/home_chrome.dart';
import 'hostel_report_screen.dart';

/// Hostel as an assigned function — same chrome as other staff modules.
class HostelModuleScreen extends StatelessWidget {
  const HostelModuleScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    return AppScreenScaffold(
      title: l.t('Bweni', 'Hostel'),
      subtitle: l.t('Kazi iliyokabidhiwa', 'Assigned function'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          HomeServicesActionGrid(
            items: [
              (
                Icons.fact_check_rounded,
                const Color(0xFF2E7D32),
                l.t('Mahudhurio', 'Roll call'),
                () => context.push('/hostel/rollcall'),
              ),
              (
                Icons.medical_services_rounded,
                const Color(0xFFD32F2F),
                l.t('Wagonjwa', 'Sick bay'),
                () => context.push('/hostel/sick'),
              ),
              (
                Icons.assignment_rounded,
                AppColors.primary,
                l.t('Ripoti', 'Report'),
                () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const HostelReportScreen(),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
