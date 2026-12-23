import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/locale_provider.dart';
import '../services/offline_attendance_queue.dart';
import '../services/offline_gps_attendance_queue.dart';
import '../services/offline_learning_portal_queue.dart';
import '../theme/app_theme.dart';
import 'app_feedback.dart';
import '../../features/teacher/data/teacher_api.dart';

class ConnectivityBanner extends StatefulWidget {
  final Widget child;
  const ConnectivityBanner({super.key, required this.child});

  @override
  State<ConnectivityBanner> createState() => _ConnectivityBannerState();
}

class _ConnectivityBannerState extends State<ConnectivityBanner> {
  StreamSubscription<List<ConnectivityResult>>? _sub;
  bool _offline = false;

  @override
  void initState() {
    super.initState();
    _check();
    _sub = Connectivity().onConnectivityChanged.listen((results) {
      final offline = results.every((r) => r == ConnectivityResult.none);
      if (!mounted) return;
      final wasOffline = _offline;
      if (offline != _offline) setState(() => _offline = offline);
      if (wasOffline && !offline) _flushQueue();
    });
  }

  Future<void> _check() async {
    final results = await Connectivity().checkConnectivity();
    final offline = results.every((r) => r == ConnectivityResult.none);
    if (mounted) setState(() => _offline = offline);
  }

  Future<void> _flushQueue() async {
    try {
      final api = context.read<TeacherApi>();
      final n = await OfflineAttendanceQueue.instance.flush(api);
      final gps = await OfflineGpsAttendanceQueue.instance.flush(api);
      final lp = await OfflineLearningPortalQueue.instance.flush(api);
      if (!mounted) return;
      final l = context.read<LocaleProvider>();
      final total = n + gps.accepted + lp;
      if (total <= 0 && gps.rejected <= 0) return;
      showAppToast(
        context,
        l.t(
          '$total rekodi zimesawazishwa baada ya intaneti'
          '${gps.rejected > 0 ? ' (${gps.rejected} GPS imekataliwa)' : ''}'
          '${lp > 0 ? ' · Learning Portal: $lp' : ''}',
          '$total record(s) synced'
          '${gps.rejected > 0 ? ' (${gps.rejected} GPS rejected)' : ''}'
          '${lp > 0 ? ' · Learning Portal: $lp' : ''}',
        ),
      );
    } catch (_) {
      // TeacherApi may be absent for non-teacher sessions.
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    return Column(
      children: [
        if (_offline)
          Material(
            color: AppColors.warning,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    const Icon(Icons.wifi_off_rounded, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l.t(
                          'Hauna intaneti — baadhi ya vitendo vitawekwa kwenye foleni',
                          "You're offline — some actions will queue",
                        ),
                        style: const TextStyle(
                          fontFamily: 'Century Gothic',
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        Expanded(child: widget.child),
      ],
    );
  }
}
