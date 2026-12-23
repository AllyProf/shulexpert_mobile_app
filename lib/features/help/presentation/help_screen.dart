import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_list_card.dart';
import '../../../core/widgets/app_screen_scaffold.dart';

class HelpScreen extends StatelessWidget {
  final bool embedded;

  const HelpScreen({super.key, this.embedded = false});

  static const _supportPhone = '+255749719998';
  static const _supportPhoneDisplay = '+255 749 719 998';

  Future<void> _call(BuildContext context) async {
    final locale = context.read<LocaleProvider>();
    final ok = await launchUrl(Uri(scheme: 'tel', path: _supportPhone));
    if (!ok && context.mounted) {
      showAppToast(
        context,
        locale.t(
          'Piga $_supportPhoneDisplay',
          'Call $_supportPhoneDisplay',
        ),
        error: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleProvider>();
    final faqs = [
      (
        locale.t('Jinsi ya kuongeza mwanafunzi?', 'How do I add a student?'),
        locale.t('Wanafunzi', 'Students'),
        'FAQ-01',
        locale.t(
          'Fungua Wanafunzi kisha bonyeza ongeza.',
          'Open Students then tap add.',
        ),
      ),
      (
        locale.t('Jinsi ya kurekodi mahudhurio?', 'How do I mark attendance?'),
        locale.t('Mahudhurio', 'Attendance'),
        'FAQ-02',
        locale.t(
          'Tumia kitufe cha Mahudhurio kwenye menyu.',
          'Use Attendance on the bottom menu.',
        ),
      ),
      (
        locale.t('Je, ninaweza kubadilisha lugha?', 'Can I change language?'),
        locale.t('Mipangilio', 'Settings'),
        'FAQ-03',
        locale.t(
          'Chagua lugha kwenye skrini ya kuingia.',
          'Pick a language on the login screen.',
        ),
      ),
    ];

    return AppScreenScaffold(
      title: locale.t('Msaada', 'Help'),
      subtitle: locale.t('Maswali na mawasiliano', 'FAQ & contact'),
      showBack: !embedded,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
        children: [
          AppListCard(
            icon: Icons.headset_mic_rounded,
            iconColor: AppColors.primary,
            title: locale.t('Piga msaada', 'Call support'),
            category: locale.t('Mawasiliano', 'Contact'),
            meta: _supportPhoneDisplay,
            status: locale.t('Inapatikana', 'Available'),
            trailing: locale.t('Piga', 'Call'),
            onTap: () => _call(context),
          ),
          const SizedBox(height: 16),
          Text(
            locale.t('Maswali ya kawaida', 'FAQs'),
            style: const TextStyle(
              fontFamily: 'Century Gothic',
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          ...faqs.map(
            (f) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: AppListCard(
                icon: Icons.help_outline_rounded,
                iconColor: const Color(0xFF78909C),
                title: f.$1,
                category: f.$2,
                meta: f.$3,
                status: f.$4,
                statusIcon: Icons.info_outline_rounded,
                trailing: 'FAQ',
                onTap: () {},
              ),
            ),
          ),
        ],
      ),
    );
  }
}
