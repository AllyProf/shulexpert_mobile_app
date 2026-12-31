import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/l10n/locale_provider.dart';
import '../../../core/services/system_alerts.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_network_image.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import '../../../core/widgets/skeleton.dart';
import '../../../core/widgets/system_alerts_strip.dart';

/// Every live school alert for the signed-in role (push target
/// `screen: system_alerts`).
class SystemAlertsScreen extends StatefulWidget {
  final String? highlightId;
  const SystemAlertsScreen({super.key, this.highlightId});

  @override
  State<SystemAlertsScreen> createState() => _SystemAlertsScreenState();
}

class _SystemAlertsScreenState extends State<SystemAlertsScreen> {
  final _store = SystemAlerts.instance;

  @override
  void initState() {
    super.initState();
    _store.refresh();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    return AppScreenScaffold(
      title: l.t('Matangazo ya mfumo', 'System alerts'),
      subtitle: l.t('Taarifa kutoka shuleni', 'Updates from your school'),
      body: ListenableBuilder(
        listenable: _store,
        builder: (context, _) {
          final rows = _store.alerts;
          if (_store.loading && rows.isEmpty) return const SkeletonList();
          return RefreshIndicator(
            onRefresh: _store.refresh,
            child: rows.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      SizedBox(height: MediaQuery.sizeOf(context).height * 0.15),
                      AppEmptyState(
                        title: l.t('Hakuna matangazo', 'No alerts right now'),
                      ),
                    ],
                  )
                : ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
                    itemCount: rows.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (context, i) => _AlertCard(
                      row: rows[i],
                      highlighted: widget.highlightId != null &&
                          widget.highlightId == SystemAlerts.idOf(rows[i]),
                    ),
                  ),
          );
        },
      ),
    );
  }
}

class _AlertCard extends StatelessWidget {
  final Map<String, dynamic> row;
  final bool highlighted;
  const _AlertCard({required this.row, required this.highlighted});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final type = '${row['alert_type'] ?? ''}';
    final color = systemAlertColor(type);
    final banner = SystemAlerts.bannerUrl(row);
    final message = '${row['message'] ?? ''}'.trim();
    final when = '${row['created_human'] ?? row['created_at'] ?? ''}'.trim();
    return Container(
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: highlighted ? color : palette.border,
          width: highlighted ? 1.6 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (banner.isNotEmpty)
            AspectRatio(
              aspectRatio: 3,
              child: AppNetworkImage(banner),
            ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: color.withValues(alpha: 0.12),
                  child: Icon(systemAlertIcon(type), color: color, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        message,
                        style: TextStyle(
                          fontFamily: 'Century Gothic',
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: palette.text,
                        ),
                      ),
                      if (when.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          when,
                          style: TextStyle(
                            fontFamily: 'Century Gothic',
                            fontSize: 12,
                            color: palette.muted,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
