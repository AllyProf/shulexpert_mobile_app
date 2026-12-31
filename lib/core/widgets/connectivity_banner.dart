import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/locale_provider.dart';
import '../services/offline_attendance_queue.dart';
import '../services/offline_gps_attendance_queue.dart';
import '../services/offline_learning_portal_queue.dart';
import '../services/offline_pending.dart';
import '../services/offline_ticket_queue.dart';
import '../theme/app_theme.dart';
import 'app_feedback.dart';
import '../../features/super_admin/data/super_admin_api.dart';
import '../../features/teacher/data/teacher_api.dart';

class ConnectivityBanner extends StatefulWidget {
  final Widget child;
  const ConnectivityBanner({super.key, required this.child});

  @override
  State<ConnectivityBanner> createState() => _ConnectivityBannerState();
}

class _ConnectivityBannerState extends State<ConnectivityBanner> {
  StreamSubscription<List<ConnectivityResult>>? _sub;
  Timer? _tick;
  bool _offline = false;
  int _pending = 0;

  @override
  void initState() {
    super.initState();
    _check();
    _refreshPending();
    _tick = Timer.periodic(const Duration(seconds: 8), (_) {
      _refreshPending();
      if (!_offline && _pending > 0) _flushQueue();
    });
    _sub = Connectivity().onConnectivityChanged.listen((results) {
      final offline = results.every((r) => r == ConnectivityResult.none);
      if (!mounted) return;
      final wasOffline = _offline;
      if (offline != _offline) setState(() => _offline = offline);
      _refreshPending();
      if (wasOffline && !offline) _flushQueue();
    });
  }

  Future<void> _check() async {
    final results = await Connectivity().checkConnectivity();
    final offline = results.every((r) => r == ConnectivityResult.none);
    if (mounted) setState(() => _offline = offline);
  }

  Future<void> _refreshPending() async {
    final n = await offlinePendingCount();
    if (mounted) setState(() => _pending = n);
  }

  Future<void> _flushQueue() async {
    var total = 0;
    var gpsRejected = 0;
    try {
      final api = context.read<TeacherApi>();
      final n = await OfflineAttendanceQueue.instance.flush(api);
      final gps = await OfflineGpsAttendanceQueue.instance.flush(api);
      final lp = await OfflineLearningPortalQueue.instance.flush(api);
      total += n + gps.accepted + lp;
      gpsRejected = gps.rejected;
    } catch (_) {}
    try {
      final api = context.read<SuperAdminApi>();
      total += await OfflineTicketQueue.instance.flush(api);
    } catch (_) {}
    if (!mounted) return;
    await _refreshPending();
    if (total <= 0 && gpsRejected <= 0) return;
    final l = context.read<LocaleProvider>();
    showAppToast(
      context,
      l.t(
        '$total zimetumwa baada ya intaneti'
        '${gpsRejected > 0 ? ' ($gpsRejected GPS imekataliwa)' : ''}',
        '$total sent after you came back online'
        '${gpsRejected > 0 ? ' ($gpsRejected GPS rejected)' : ''}',
      ),
      animate: false,
    );
  }

  @override
  void dispose() {
    _sub?.cancel();
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final show = _offline || _pending > 0;
    return Column(
      children: [
        if (show)
          Material(
            color: _offline ? AppColors.warning : AppColors.primary,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    Icon(
                      _offline
                          ? Icons.wifi_off_rounded
                          : Icons.cloud_upload_rounded,
                      size: 18,
                      color: _offline ? null : Colors.white,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _offline
                            ? l.t(
                                _pending > 0
                                    ? 'Inasubiri kutumwa: $_pending'
                                    : 'Hauna intaneti — vitendo vitawekwa kwenye foleni',
                                _pending > 0
                                    ? 'Waiting to send: $_pending'
                                    : "You're offline — actions will wait to send",
                              )
                            : l.t(
                                'Inasubiri kutumwa: $_pending',
                                'Waiting to send: $_pending',
                              ),
                        style: TextStyle(
                          fontFamily: 'Century Gothic',
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: _offline ? null : Colors.white,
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
