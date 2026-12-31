import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../services/system_alerts.dart';
import '../theme/app_theme.dart';
import 'app_network_image.dart';

Color systemAlertColor(String type) {
  final t = type.toLowerCase();
  if (t.contains('danger') || t.contains('error') || t.contains('critical')) {
    return AppColors.error;
  }
  if (t.contains('warn')) return const Color(0xFFF59E0B);
  if (t.contains('success')) return AppColors.success;
  return AppColors.primary;
}

IconData systemAlertIcon(String type) {
  final t = type.toLowerCase();
  if (t.contains('danger') || t.contains('error') || t.contains('critical')) {
    return Icons.report_rounded;
  }
  if (t.contains('warn')) return Icons.warning_amber_rounded;
  if (t.contains('success')) return Icons.check_circle_rounded;
  return Icons.campaign_rounded;
}

void openSystemAlert(BuildContext context, Map<String, dynamic>? row) {
  final id = row == null ? '' : SystemAlerts.idOf(row);
  context.push(
    Uri(
      path: '/system-alerts',
      queryParameters: id.isEmpty ? null : {'alert_id': id},
    ).toString(),
  );
}

/// Home-screen block: mobile banner carousel + live text alerts.
class SystemAlertsStrip extends StatefulWidget {
  final EdgeInsetsGeometry padding;
  const SystemAlertsStrip({
    super.key,
    this.padding = const EdgeInsets.only(bottom: 16),
  });

  @override
  State<SystemAlertsStrip> createState() => _SystemAlertsStripState();
}

class _SystemAlertsStripState extends State<SystemAlertsStrip> {
  final _store = SystemAlerts.instance;

  @override
  void initState() {
    super.initState();
    _store.refresh();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _store,
      builder: (context, _) {
        // Home shows image banners only; text alerts live on /system-alerts.
        final banners = _store.banners;
        if (banners.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: widget.padding,
          child: _BannerCarousel(banners: banners),
        );
      },
    );
  }
}

class _BannerCarousel extends StatefulWidget {
  final List<Map<String, dynamic>> banners;
  const _BannerCarousel({required this.banners});

  @override
  State<_BannerCarousel> createState() => _BannerCarouselState();
}

class _BannerCarouselState extends State<_BannerCarousel> {
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final banners = widget.banners;
    return LayoutBuilder(
      builder: (context, c) {
        final height = c.maxWidth / 3;
        return Column(
          children: [
            SizedBox(
              height: height,
              child: PageView.builder(
                itemCount: banners.length,
                onPageChanged: (i) => setState(() => _page = i),
                itemBuilder: (context, i) => Padding(
                  padding: EdgeInsets.only(
                    right: banners.length == 1 ? 0 : 8,
                  ),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: () => openSystemAlert(context, banners[i]),
                      borderRadius: BorderRadius.circular(16),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: AppNetworkImage(
                          SystemAlerts.bannerUrl(banners[i]),
                          width: double.infinity,
                          height: height,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (banners.length > 1) ...[
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < banners.length; i++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      width: i == _page ? 16 : 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: i == _page
                            ? AppColors.primary
                            : context.palette.border,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                ],
              ),
            ],
          ],
        );
      },
    );
  }
}
