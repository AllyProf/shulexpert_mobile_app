import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import '../../auth/data/auth_provider.dart';
import '../../auth/data/user_role.dart';
import '../../parent/data/parent_provider.dart';
import '../../shell/presentation/role_bottom_nav.dart';

class AboutScreen extends StatefulWidget {
  const AboutScreen({super.key});

  @override
  State<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends State<AboutScreen> {
  String _version = '';

  @override
  void initState() {
    super.initState();
    PackageInfo.fromPlatform().then((info) {
      if (!mounted) return;
      setState(() => _version = '${info.version}+${info.buildNumber}');
    }).catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final auth = context.watch<AuthProvider>();
    final palette = context.palette;
    final isParent = auth.role == UserRole.parent;
    final unread = isParent ? context.watch<ParentProvider>().unread : 0;

    final body = AppScreenScaffold(
      title: l.t('Kuhusu', 'About'),
      subtitle: 'ShuleXpert',
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
        children: [
          Center(
            child: Container(
              width: 96,
              height: 96,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: palette.card,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: palette.border),
              ),
              child: Image.asset('assets/images/image.png', fit: BoxFit.contain),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'ShuleXpert',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Century Gothic',
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: palette.text,
            ),
          ),
          if (_version.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              l.t('Toleo $_version', 'Version $_version'),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Century Gothic',
                fontSize: 13,
                color: palette.muted,
              ),
            ),
          ],
          if (auth.schoolName.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              auth.schoolName,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: 'Century Gothic',
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: AppColors.primary,
              ),
            ),
          ],
          const SizedBox(height: 22),
          _card(
            context: context,
            children: [
              _row(
                Icons.headset_mic_outlined,
                l.t('Msaada', 'Support'),
                '+255 749 719 998',
                () => launchUrl(Uri(scheme: 'tel', path: '+255749719998')),
              ),
              const Divider(height: 1),
              _row(
                Icons.email_outlined,
                l.t('Barua pepe', 'Email'),
                'emca@emcatech.co.tz',
                () => launchUrl(Uri.parse('mailto:emca@emcatech.co.tz')),
              ),
              const Divider(height: 1),
              _row(
                Icons.language_rounded,
                'EmCa Tech',
                'emca.tech',
                () => launchUrl(
                  Uri.parse('https://emca.tech/'),
                  mode: LaunchMode.externalApplication,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            l.t(
              'Mfumo wa usimamizi wa shule kwa wazazi, walimu, bodi na walinzi.',
              'School management for parents, teachers, board and watchmen.',
            ),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Century Gothic',
              fontSize: 13,
              height: 1.4,
              color: palette.muted,
            ),
          ),
        ],
      ),
    );

    if (!isParent) return body;

    final nav = [
      NavSpec(Icons.home_rounded, l.t('Nyumbani', 'Home')),
      NavSpec(Icons.apps_rounded, l.t('Huduma', 'Services')),
      NavSpec(Icons.payments_rounded, l.t('Lipa', 'Pay'), center: true),
      NavSpec(
        Icons.notifications_outlined,
        l.t('Arifa', 'Alerts'),
        badge: unread,
      ),
      NavSpec(Icons.person_outline_rounded, l.t('Akaunti', 'Account')),
    ];

    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: body,
      bottomNavigationBar: RoleBottomNav.keyboardOpen(context)
          ? null
          : RoleBottomNav(
        items: nav,
        index: 4,
        onTap: (i) {
          if (i == 4) {
            // Already under Account → About; go to Account tab.
            context.go('/home?tab=4');
            return;
          }
          context.go('/home?tab=$i');
        },
      ),
    );
  }

  Widget _card({required BuildContext context, required List<Widget> children}) {
    final palette = context.palette;
    return Container(
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.border),
      ),
      child: Column(children: children),
    );
  }

  Widget _row(
    IconData icon,
    String title,
    String subtitle,
    VoidCallback onTap,
  ) {
    return Builder(
      builder: (context) {
        final palette = context.palette;
        return ListTile(
          onTap: onTap,
          leading: Icon(icon, color: AppColors.primary),
          title: Text(
            title,
            style: TextStyle(
              fontFamily: 'Century Gothic',
              fontWeight: FontWeight.w700,
              color: palette.text,
            ),
          ),
          subtitle: Text(
            subtitle,
            style: TextStyle(
              fontFamily: 'Century Gothic',
              color: palette.muted,
            ),
          ),
          trailing: Icon(Icons.chevron_right_rounded, color: palette.muted),
        );
      },
    );
  }
}
