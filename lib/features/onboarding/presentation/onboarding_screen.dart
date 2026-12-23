import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _page = PageController();

  Future<void> _finish() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('onboarding_done_v2', true);
    await prefs.setBool('onboarding_done', true);
    if (!mounted) return;
    context.go('/login');
  }

  Future<void> _learnMore() async {
    final uri = Uri.parse('https://shulexpert.com');
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final pages = [
      (
        'assets/images/onboarding_school_campus.jpg',
        l.t(
          'Mshirika wako wa shule, kwa urahisi',
          'Your school partner for seamless learning',
        ),
        l.t(
          'Matokeo, ada, mahudhurio na ruhusa — yote kwenye simu yako.',
          'Results, fees, attendance and permissions — all on your phone.',
        ),
      ),
      (
        'assets/images/onboarding_classroom.jpg',
        l.t(
          'Walimu, wazazi na bodi kwa pamoja',
          'Teachers, parents and board together',
        ),
        l.t(
          'Kila jukumu lina skrini zake. Ingia na akaunti ya shule yako.',
          'Each role has its own screens. Sign in with your school account.',
        ),
      ),
      (
        'assets/images/onboarding_community.jpg',
        l.t('Kaa karibu na shule yako', 'Stay close to your school'),
        l.t(
          'Arifa, ratiba na vipindi — usikose kilicho muhimu.',
          'Alerts, timetables and sessions — never miss what matters.',
        ),
      ),
    ];

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: const Color(0xFF0E0E10),
        systemNavigationBarIconBrightness: Brightness.light,
      ),
      child: Scaffold(
        backgroundColor: const Color(0xFF0E0E10),
        body: PageView.builder(
          controller: _page,
          itemCount: pages.length,
          itemBuilder: (_, i) {
            final p = pages[i];
            return _OnboardingPage(
              imageAsset: p.$1,
              headline: p.$2,
              body: p.$3,
              index: i,
              total: pages.length,
              onSkip: _finish,
              onLearnMore: _learnMore,
              onPrimary: () {
                if (i >= pages.length - 1) {
                  _finish();
                } else {
                  _page.nextPage(
                    duration: const Duration(milliseconds: 380),
                    curve: Curves.easeOutCubic,
                  );
                }
              },
              primaryLabel: i >= pages.length - 1
                  ? l.t('Anza', 'Get started')
                  : l.t('Endelea', 'Continue'),
              skipLabel: l.t('Ruka', 'Skip'),
              learnMoreLabel: l.t('Jifunze zaidi', 'Learn more'),
            );
          },
        ),
      ),
    );
  }
}

class _OnboardingPage extends StatelessWidget {
  final String imageAsset;
  final String headline;
  final String body;
  final int index;
  final int total;
  final VoidCallback onSkip;
  final VoidCallback onLearnMore;
  final VoidCallback onPrimary;
  final String primaryLabel;
  final String skipLabel;
  final String learnMoreLabel;

  const _OnboardingPage({
    required this.imageAsset,
    required this.headline,
    required this.body,
    required this.index,
    required this.total,
    required this.onSkip,
    required this.onLearnMore,
    required this.onPrimary,
    required this.primaryLabel,
    required this.skipLabel,
    required this.learnMoreLabel,
  });

  @override
  Widget build(BuildContext context) {
    final topH = MediaQuery.sizeOf(context).height * 0.56;

    return Column(
      children: [
        SizedBox(
          height: topH,
          width: double.infinity,
          child: ClipRRect(
            borderRadius: const BorderRadius.vertical(
              bottom: Radius.circular(36),
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.asset(
                  imageAsset,
                  fit: BoxFit.cover,
                  alignment: Alignment.center,
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.black.withValues(alpha: 0.55),
                        Colors.black.withValues(alpha: 0.15),
                        AppColors.primary.withValues(alpha: 0.35),
                      ],
                      stops: const [0.0, 0.45, 1.0],
                    ),
                  ),
                ),
                SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(22, 8, 12, 28),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: onSkip,
                            child: Text(
                              skipLabel,
                              style: TextStyle(
                                fontFamily: 'Century Gothic',
                                fontWeight: FontWeight.w700,
                                color: Colors.white.withValues(alpha: 0.9),
                              ),
                            ),
                          ),
                        ),
                        const Spacer(),
                        Text(
                          headline,
                          style: const TextStyle(
                            fontFamily: 'Century Gothic',
                            fontSize: 28,
                            height: 1.15,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(28, 24, 28, 16),
            child: Column(
              children: [
                Text(
                  body,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 15,
                    height: 1.45,
                    fontWeight: FontWeight.w600,
                    color: Colors.white.withValues(alpha: 0.78),
                  ),
                ),
                const SizedBox(height: 14),
                TextButton(
                  onPressed: onLearnMore,
                  child: Text(
                    learnMoreLabel,
                    style: const TextStyle(
                      fontFamily: 'Century Gothic',
                      fontWeight: FontWeight.w800,
                      fontSize: 14,
                      color: AppColors.primaryLight,
                      decoration: TextDecoration.underline,
                      decorationColor: AppColors.primaryLight,
                    ),
                  ),
                ),
                const Spacer(),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < total; i++)
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        width: i == index ? 22 : 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: i == index
                              ? AppColors.primary
                              : Colors.white24,
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  height: 56,
                  child: FilledButton(
                    onPressed: onPrimary,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.fromLTRB(22, 0, 10, 0),
                      shape: const StadiumBorder(),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            primaryLabel,
                            style: const TextStyle(
                              fontFamily: 'Century Gothic',
                              fontWeight: FontWeight.w800,
                              fontSize: 16,
                            ),
                          ),
                        ),
                        Container(
                          width: 40,
                          height: 40,
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.arrow_forward_rounded,
                            color: AppColors.primary,
                            size: 22,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SizedBox(height: MediaQuery.paddingOf(context).bottom + 8),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
