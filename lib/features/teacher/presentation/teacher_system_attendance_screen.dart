import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_ringtone_player/flutter_ringtone_player.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/locale_provider.dart';
import '../../../core/notifications/alarm_tones.dart';
import '../../../core/services/gps_device_key_store.dart';
import '../../../core/services/offline_gps_attendance_queue.dart';
import '../../../core/theme/app_theme.dart';
import '../../auth/data/auth_provider.dart';
import '../../board/presentation/board_widgets.dart';
import '../data/teacher_api.dart';
import 'teacher_system_attendance_history_screen.dart';

/// GPS campus check-in / check-out — Bolt-style live map + bottom sheet.
class TeacherSystemAttendanceScreen extends StatefulWidget {
  final bool embedded;
  final VoidCallback? onBack;
  const TeacherSystemAttendanceScreen({
    super.key,
    this.embedded = false,
    this.onBack,
  });

  @override
  State<TeacherSystemAttendanceScreen> createState() =>
      _TeacherSystemAttendanceScreenState();
}

class _TeacherSystemAttendanceScreenState
    extends State<TeacherSystemAttendanceScreen>
    with SingleTickerProviderStateMixin {
  final _map = MapController();
  StreamSubscription<Position>? _gpsSub;
  late final AnimationController _pulse;

  Map<String, dynamic>? _data;
  bool _loading = true;
  bool _punching = false;
  bool _syncing = false;
  bool _following = true;
  bool _moving = false;
  bool _didInitialFit = false;
  bool? _wasInside;
  String? _error;
  String? _deviceKey;
  String? _headerAlert;
  bool _headerAlertError = false;
  int _pending = 0;
  Position? _pos;
  final List<LatLng> _trail = [];
  DateTime? _lastMoveAt;
  DateTime? _lastArriveRingAt;
  Timer? _headerAlertTimer;
  static const double _sheetExtent = 0.42;
  /// Keep campus context visible — avoid street-level zoom after check-in.
  static const double _campusZoom = 16.0;
  static final _ringer = FlutterRingtonePlayer();

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat();
    WidgetsBinding.instance.addPostFrameCallback((_) => _bootstrap());
  }

  @override
  void dispose() {
    _headerAlertTimer?.cancel();
    _gpsSub?.cancel();
    _pulse.dispose();
    _map.dispose();
    super.dispose();
  }

  void _showHeaderAlert(String message, {bool error = false}) {
    final text = message.trim();
    if (text.isEmpty || !mounted) return;
    _headerAlertTimer?.cancel();
    setState(() {
      _headerAlert = text;
      _headerAlertError = error;
    });
    _headerAlertTimer = Timer(Duration(seconds: error ? 5 : 3), () {
      if (!mounted) return;
      setState(() => _headerAlert = null);
    });
  }

  Future<void> _bootstrap() async {
    _deviceKey = await GpsDeviceKeyStore.instance.getOrCreate();
    await _refreshPending();
    await _load();
    unawaited(_startGps());
    unawaited(_tryFlush());
  }

  Future<void> _refreshPending() async {
    final n = await OfflineGpsAttendanceQueue.instance.pendingCount();
    if (mounted) setState(() => _pending = n);
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final key = _deviceKey ?? await GpsDeviceKeyStore.instance.getOrCreate();
      _deviceKey = key;
      if (!mounted) return;
      final res = await context.read<TeacherApi>().systemAttendanceHub(
        deviceKey: key,
      );
      if (!mounted) return;
      if (res['success'] == false) {
        throw FormError(
          s(res['message']).isEmpty ? s(res['error']) : s(res['message']),
        );
      }
      final data = asMap(res['data'] ?? res);
      setState(() {
        _data = data;
        _loading = false;
        _error = null;
      });
      // Fit once on open only — refitting after check-in when you are
      // already on campus zooms into ~meter-scale street view.
      if (!_didInitialFit) {
        _didInitialFit = true;
        _fitMap();
      }
      _notifyAutoClosed(data);
      _notifyHubGates(data);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e is FormError ? e.message : friendlyError(e);
        _loading = false;
      });
    }
  }

  LatLng? get _campusLatLng {
    final c = asMap(_data?['campus']);
    final lat = double.tryParse('${c['latitude'] ?? c['lat'] ?? ''}');
    final lng = double.tryParse('${c['longitude'] ?? c['lng'] ?? c['lon'] ?? ''}');
    if (lat == null || lng == null) return null;
    if (lat == 0 && lng == 0) return null;
    return LatLng(lat, lng);
  }

  double get _radiusM {
    final c = asMap(_data?['campus']);
    return double.tryParse('${c['radius_meters']}') ?? 150;
  }

  String get _campusLabel {
    final name = s(_data?['campus_name']);
    if (name.isNotEmpty) return name;
    final school = s(asMap(_data?['school'])['name']);
    if (school.isNotEmpty) return school;
    return 'Campus';
  }

  double? get _distanceM {
    final me = _pos;
    final campus = _campusLatLng;
    if (me == null || campus == null) return null;
    return Geolocator.distanceBetween(
      me.latitude,
      me.longitude,
      campus.latitude,
      campus.longitude,
    );
  }

  bool get _insideFence {
    final d = _distanceM;
    if (d == null) return false;
    return d <= _radiusM;
  }

  Future<void> _ringAlert({bool strong = false}) async {
    try {
      HapticFeedback.heavyImpact();
      await _ringer.stop();
      if (strong) {
        await AlarmTone.pulse.preview();
      } else {
        await _ringer.playNotification(volume: 1, looping: false);
      }
    } catch (_) {
      HapticFeedback.vibrate();
    }
  }

  void _notifyAutoClosed(Map<String, dynamic> data) {
    final raw = data['auto_closed'];
    if (raw is! List || raw.isEmpty || !mounted) return;
    final l = context.read<LocaleProvider>();
    final n = raw.length;
    _showHeaderAlert(
      l.t(
        '$n siku ilifungwa kiotomatiki (umesahau kutoka).',
        '$n day(s) auto-closed (forgot sign-out).',
      ),
    );
  }

  void _notifyHubGates(Map<String, dynamic> data) {
    if (!mounted) return;
    final l = context.read<LocaleProvider>();
    final lock = asMap(data['device_lock']);
    final schedule = asMap(data['schedule']);
    final today = asMap(data['today']);
    if (lock['requires_unlock'] == true) {
      _showHeaderAlert(
        s(lock['message']).isEmpty
            ? l.t(
                'Muulize Super Admin afungue simu.',
                'Ask Super Admin to unlock this phone.',
              )
            : s(lock['message']),
        error: true,
      );
      return;
    }
    if (schedule.isNotEmpty && schedule['is_working_day'] == false) {
      _showHeaderAlert(
        s(schedule['message']).isEmpty
            ? l.t(
                'Mahudhurio hayaruhusiwi leo.',
                'Attendance is not allowed today.',
              )
            : s(schedule['message']),
        error: true,
      );
      return;
    }
    if (today['day_closed'] == true && s(today['message']).isNotEmpty) {
      _showHeaderAlert(s(today['message']));
    }
  }

  LocationSettings get _liveGpsSettings {
    if (Platform.isAndroid) {
      return AndroidSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        distanceFilter: 0,
        intervalDuration: const Duration(milliseconds: 400),
        // GPS chip path is snappier for walking updates than fused-only.
        forceLocationManager: true,
      );
    }
    if (Platform.isIOS) {
      return AppleSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        activityType: ActivityType.fitness,
        distanceFilter: 0,
        pauseLocationUpdatesAutomatically: false,
        showBackgroundLocationIndicator: false,
      );
    }
    return const LocationSettings(
      accuracy: LocationAccuracy.bestForNavigation,
      distanceFilter: 0,
    );
  }

  void _onGpsFix(Position p) {
    if (!mounted) return;
    final next = LatLng(p.latitude, p.longitude);
    final prev = _pos;
    var moved = false;
    if (prev != null) {
      final d = Geolocator.distanceBetween(
        prev.latitude,
        prev.longitude,
        p.latitude,
        p.longitude,
      );
      // Any perceptible shift counts as movement for live walker UI.
      moved = d >= 0.15;
      if (moved || _trail.isEmpty) {
        if (_trail.isEmpty ||
            Geolocator.distanceBetween(
                  _trail.last.latitude,
                  _trail.last.longitude,
                  next.latitude,
                  next.longitude,
                ) >=
                0.25) {
          _trail.add(next);
          if (_trail.length > 120) {
            _trail.removeRange(0, _trail.length - 120);
          }
        }
        if (moved) _lastMoveAt = DateTime.now();
      }
    } else {
      _trail
        ..clear()
        ..add(next);
      _lastMoveAt = DateTime.now();
      moved = true;
    }

    final stillMoving = _lastMoveAt != null &&
        DateTime.now().difference(_lastMoveAt!) < const Duration(seconds: 4);

    final campus = _campusLatLng;
    bool? nowInside;
    if (campus != null) {
      final dist = Geolocator.distanceBetween(
        p.latitude,
        p.longitude,
        campus.latitude,
        campus.longitude,
      );
      nowInside = dist <= _radiusM;
    }

    setState(() {
      _pos = p;
      _moving = moved || stillMoving;
    });

    if (nowInside != null) {
      if (_wasInside == false && nowInside == true) {
        final last = _lastArriveRingAt;
        if (last == null ||
            DateTime.now().difference(last) > const Duration(seconds: 20)) {
          _lastArriveRingAt = DateTime.now();
          unawaited(_ringAlert(strong: true));
          if (mounted) {
            final l = context.read<LocaleProvider>();
            _showHeaderAlert(
              l.t('Umefika campus', 'You arrived at campus'),
            );
          }
        }
      }
      _wasInside = nowInside;
    }

    // Keep the walker centered while following, without cranking zoom.
    if (_following) {
      try {
        final z = _map.camera.zoom < 15.0 ? _campusZoom : _map.camera.zoom;
        _map.move(next, z.clamp(3.0, 17.0));
      } catch (_) {}
    }
  }

  Future<void> _startGps() async {
    try {
      final serviceOn = await Geolocator.isLocationServiceEnabled();
      if (!serviceOn) return;
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return;
      }

      final first = await Geolocator.getCurrentPosition(
        locationSettings: _liveGpsSettings,
      );
      if (!mounted) return;
      _onGpsFix(first);

      await _gpsSub?.cancel();
      _gpsSub = Geolocator.getPositionStream(
        locationSettings: _liveGpsSettings,
      ).listen(
        _onGpsFix,
        onError: (_) {},
      );
    } catch (_) {
      // Hub still usable without a fix; punch will request GPS again.
    }
  }

  Future<bool> _confirmPunch(String action) async {
    final l = context.read<LocaleProvider>();
    final isIn = action == 'check_in';
    // Ring first, then show the confirm sheet.
    await _ringAlert(strong: true);
    await Future<void>.delayed(const Duration(milliseconds: 280));
    if (!mounted) return false;
    final ok = await showCupertinoDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => CupertinoAlertDialog(
        title: Text(
          isIn
              ? l.t(
                  '"ShuleXpert" Inataka Kuthibitisha Kuingia',
                  '"ShuleXpert" Would Like to Confirm Sign In',
                )
              : l.t(
                  '"ShuleXpert" Inataka Kuthibitisha Kutoka',
                  '"ShuleXpert" Would Like to Confirm Sign Out',
                ),
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l.t('Usiruhusu', "Don't Allow")),
          ),
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l.t('Sawa', 'OK')),
          ),
        ],
      ),
    );
    return ok == true;
  }

  void _moveTo(LatLng point, {double? zoom}) {
    try {
      _map.move(point, zoom ?? math.max(_map.camera.zoom, _campusZoom));
    } catch (_) {}
  }

  /// Expand [center] by [meters] so fitBounds always shows the geofence.
  List<LatLng> _radiusCorners(LatLng center, double meters) {
    final latDelta = meters / 111320.0;
    final cosLat = math.cos(center.latitude * math.pi / 180).abs();
    final lngDelta = meters / (111320.0 * (cosLat < 0.01 ? 0.01 : cosLat));
    return [
      LatLng(center.latitude - latDelta, center.longitude - lngDelta),
      LatLng(center.latitude + latDelta, center.longitude + lngDelta),
    ];
  }

  void _fitMap() {
    final campus = _campusLatLng;
    final me = _pos;
    if (campus == null && me == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        if (campus != null) {
          final points = <LatLng>[
            ..._radiusCorners(campus, _radiusM),
            if (me != null) LatLng(me.latitude, me.longitude),
          ];
          _map.fitCamera(
            CameraFit.bounds(
              bounds: LatLngBounds.fromPoints(points),
              padding: const EdgeInsets.all(48),
              maxZoom: _campusZoom,
            ),
          );
        } else if (me != null) {
          _moveTo(LatLng(me.latitude, me.longitude), zoom: _campusZoom);
        }
      } catch (_) {}
    });
  }

  void _recenter() {
    final me = _pos;
    final campus = _campusLatLng;
    setState(() => _following = true);
    if (campus != null) {
      _fitMap();
    } else if (me != null) {
      _moveTo(LatLng(me.latitude, me.longitude), zoom: _campusZoom);
    } else {
      unawaited(_startGps());
    }
  }

  Future<bool> _isOffline() async {
    final results = await Connectivity().checkConnectivity();
    return results.every((r) => r == ConnectivityResult.none);
  }

  Future<void> _tryFlush() async {
    if (_syncing) return;
    if (await _isOffline()) return;
    final pending = await OfflineGpsAttendanceQueue.instance.pendingCount();
    if (pending <= 0 || !mounted) return;
    final api = context.read<TeacherApi>();
    final l = context.read<LocaleProvider>();
    setState(() => _syncing = true);
    try {
      final result = await OfflineGpsAttendanceQueue.instance.flush(api);
      if (!mounted) return;
      await _refreshPending();
      if (result.accepted > 0 || result.rejected > 0) {
        _showHeaderAlert(
          l.t(
            'Imesawazishwa: ${result.accepted} ok, ${result.rejected} imekataliwa',
            'Synced: ${result.accepted} accepted, ${result.rejected} rejected',
          ),
          error: result.rejected > 0 && result.accepted == 0,
        );
        if (result.messages.isNotEmpty) {
          _showHeaderAlert(result.messages.first, error: true);
        }
        await _load();
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  Future<Position> _readGps() async {
    final l = context.read<LocaleProvider>();
    final serviceOn = await Geolocator.isLocationServiceEnabled();
    if (!serviceOn) {
      throw FormError(
        l.t(
          'Washa GPS / Location kwenye simu yako kisha jaribu tena.',
          'Turn on Location / GPS on your phone, then try again.',
        ),
      );
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied) {
      throw FormError(
        l.t(
          'Ruhusa ya eneo inahitajika.',
          'Location permission is required.',
        ),
      );
    }
    if (permission == LocationPermission.deniedForever) {
      throw FormError(
        l.t(
          'Ruhusa ya eneo imezuiwa. Fungua Settings.',
          'Location permission blocked. Open Settings.',
        ),
      );
    }
    return Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 25),
      ),
    );
  }

  Future<Map<String, dynamic>> _buildPunchBody({
    required String action,
    required Position pos,
    required String clientUuid,
    required DateTime punchedAt,
    bool wasOffline = false,
  }) async {
    final store = GpsDeviceKeyStore.instance;
    final key = _deviceKey ?? await store.getOrCreate();
    return {
      'action': action,
      'device_key': key,
      'device_name': await store.deviceName(),
      'latitude': pos.latitude,
      'longitude': pos.longitude,
      'accuracy_m': pos.accuracy,
      'is_mock_location': pos.isMocked,
      'client_uuid': clientUuid,
      'client_timestamp': punchedAt.toIso8601String(),
      'device_info': await store.deviceInfo(),
      if (wasOffline) 'was_offline': true,
    };
  }

  Future<void> _punch(String action) async {
    if (_punching) return;
    final l = context.read<LocaleProvider>();
    final campus = asMap(_data?['campus']);
    final today = asMap(_data?['today']);
    final lock = asMap(_data?['device_lock']);
    final schedule = asMap(_data?['schedule']);

    if (campus['is_ready'] != true || _campusLatLng == null) {
      _showHeaderAlert(
        l.t('Eneo la campus halijawekwa.', 'Location not set.'),
        error: true,
      );
      return;
    }
    if (lock['requires_unlock'] == true) {
      _showHeaderAlert(
        s(lock['message']).isEmpty
            ? l.t(
                'Muulize Super Admin afungue simu.',
                'Ask Super Admin to unlock this phone.',
              )
            : s(lock['message']),
        error: true,
      );
      return;
    }
    if (today['day_closed'] == true) {
      _showHeaderAlert(
        s(today['message']).isEmpty
            ? l.t(
                'Leo umemaliza — jaribu kesho.',
                'Day closed — try again tomorrow.',
              )
            : s(today['message']),
        error: true,
      );
      return;
    }
    if (action == 'check_in' && today['can_check_in'] != true) {
      _showHeaderAlert(
        s(today['message']).isEmpty
            ? l.t('Huwezi kuingia sasa.', 'Check-in is not available now.')
            : s(today['message']),
        error: true,
      );
      return;
    }
    if (action == 'check_out' && today['can_check_out'] != true) {
      _showHeaderAlert(
        s(today['message']).isEmpty
            ? l.t('Huwezi kutoka sasa.', 'Check-out is not available now.')
            : s(today['message']),
        error: true,
      );
      return;
    }

    if (schedule.isNotEmpty && schedule['is_working_day'] == false) {
      _showHeaderAlert(
        s(schedule['message']).isEmpty
            ? l.t(
                'Mahudhurio hayaruhusiwi leo.',
                'Attendance is not allowed today.',
              )
            : s(schedule['message']),
        error: true,
      );
      return;
    }

    if (!_insideFence) {
      unawaited(_ringAlert(strong: true));
      _showHeaderAlert(
        l.t(
          'Uko nje ya campus. Tembea ndani kisha jaribu tena.',
          'You are outside campus. Move inside, then try again.',
        ),
        error: true,
      );
      return;
    }

    if (!(await _confirmPunch(action))) return;
    if (!mounted) return;

    setState(() => _punching = true);
    Map<String, dynamic>? body;
    try {
      final pos = await _readGps();
      setState(() => _pos = pos);
      final uuid = const Uuid().v4();
      body = await _buildPunchBody(
        action: action,
        pos: pos,
        clientUuid: uuid,
        punchedAt: DateTime.now(),
      );

      if (await _isOffline()) {
        await OfflineGpsAttendanceQueue.instance.enqueue({
          ...body,
          'was_offline': true,
        });
        if (!mounted) return;
        await _refreshPending();
        _showHeaderAlert(
          l.t(
            'Hakuna intaneti — imewekwa kwenye foleni.',
            'Queued — will sync when you are online.',
          ),
        );
        return;
      }

      if (!mounted) return;
      final api = context.read<TeacherApi>();
      final onlineBody = Map<String, dynamic>.from(body)..remove('action');
      final res = action == 'check_in'
          ? await api.systemAttendanceCheckIn(onlineBody)
          : await api.systemAttendanceCheckOut(onlineBody);

      if (!mounted) return;
      HapticFeedback.mediumImpact();
      final payload = asMap(res['data'] ?? res);
      final nextToday = asMap(payload['today']);
      if (nextToday.isNotEmpty && _data != null) {
        setState(() {
          _data = {
            ..._data!,
            'today': nextToday,
          };
        });
      }
      final msg = s(res['message']);
      _showHeaderAlert(
        msg.isEmpty
            ? (action == 'check_in'
                ? l.t('Umefanikiwa kuingia', 'Checked in successfully')
                : l.t('Umefanikiwa kutoka', 'Checked out successfully'))
            : msg,
      );
      await _load();
      unawaited(_tryFlush());
    } catch (e) {
      if (!mounted) return;
      if (isNetworkError(e) && body != null) {
        await OfflineGpsAttendanceQueue.instance.enqueue({
          ...body,
          'was_offline': true,
        });
        await _refreshPending();
        _showHeaderAlert(
          l.t(
            'Hakuna intaneti — imewekwa kwenye foleni.',
            'Offline — queued for sync.',
          ),
        );
      } else {
        _showHeaderAlert(friendlyError(e), error: true);
      }
    } finally {
      if (mounted) setState(() => _punching = false);
    }
  }

  void _zoomBy(double delta) {
    try {
      final cam = _map.camera;
      final next = (cam.zoom + delta).clamp(3.0, 19.0);
      _map.move(cam.center, next);
      if (_following) setState(() => _following = false);
    } catch (_) {}
  }

  String _fmtDistance(double? m) {
    if (m == null) return '—';
    if (m < 1000) return '${m.round()}m';
    return '${(m / 1000).toStringAsFixed(1)}km';
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;
    final campus = asMap(_data?['campus']);
    final today = asMap(_data?['today']);
    final lock = asMap(_data?['device_lock']);
    final schedule = asMap(_data?['schedule']);
    final ready = campus['is_ready'] == true;
    final locationSet = _campusLatLng != null;
    final needsUnlock = lock['requires_unlock'] == true;
    final workingDay = schedule.isEmpty || schedule['is_working_day'] != false;
    final scheduleAllows =
        schedule.isEmpty || schedule['can_punch_today'] != false;
    final dayClosed = today['day_closed'] == true ||
        s(today['day_status']).toLowerCase() == 'closed';
    final dayStatus = s(today['day_status']).toLowerCase();
    // API gates: can_check_in / can_check_out. Client also requires campus fence.
    final canIn = ready &&
        locationSet &&
        !needsUnlock &&
        workingDay &&
        scheduleAllows &&
        !dayClosed &&
        today['can_check_in'] == true &&
        _insideFence;
    final canOut = ready &&
        locationSet &&
        !needsUnlock &&
        workingDay &&
        scheduleAllows &&
        !dayClosed &&
        today['can_check_out'] == true &&
        _insideFence;
    final showPunch = ready &&
        locationSet &&
        !needsUnlock &&
        workingDay &&
        scheduleAllows &&
        !dayClosed;
    final distance = _distanceM;
    final accuracy = _pos?.accuracy;

    final headline = !ready || !locationSet
        ? l.t('Eneo halijawekwa', 'Location not set')
        : needsUnlock
            ? l.t('Simu imefungwa', 'Device locked')
            : !workingDay
                ? l.t('Sio siku ya kazi', 'Non-working day')
                : dayClosed
                    ? l.t('Leo umemaliza', 'Done for today')
                    : !_insideFence
                        ? l.t('Ingia ndani ya campus', 'Enter campus area')
                        : canIn
                            ? l.t('Tayari kuingia', 'Ready to Sign In')
                            : canOut
                                ? l.t('Tayari kutoka', 'Ready to Sign Out')
                                : dayStatus == 'checked_in'
                                    ? l.t('Umeingia', 'Checked in')
                                    : l.t('Leo umemaliza', 'Done for today');

    final primaryAction = canOut && !canIn ? 'check_out' : 'check_in';
    final primaryEnabled = primaryAction == 'check_in' ? canIn : canOut;

    final initial = _campusLatLng ??
        (_pos != null
            ? LatLng(_pos!.latitude, _pos!.longitude)
            : const LatLng(-6.163, 35.7516));

    final sheetH = MediaQuery.sizeOf(context).height * _sheetExtent;

    const sheetBg = Color(0xFF121418);
    final sheet = _BottomSheetPanel(
      palette: palette,
      handle: true,
      maxHeightFactor: _sheetExtent,
      background: sheetBg,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_pending > 0) ...[
            _InfoChip(
              icon: Icons.cloud_upload_rounded,
              color: const Color(0xFF64B5F6),
              text: l.t(
                'Foleni: $_pending ${_syncing ? "(inasawazisha…)" : ""}',
                'Queue: $_pending ${_syncing ? "(syncing…)" : ""}',
              ),
              onTap: _syncing ? null : _tryFlush,
            ),
            const SizedBox(height: 8),
          ],
          if (_error != null && _data == null) ...[
            Text(
              _error!,
              style: const TextStyle(
                fontFamily: 'Century Gothic',
                fontSize: 13,
                color: Color(0xFFFF8A80),
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: _load,
              child: Text(
                l.t('Jaribu tena', 'Retry'),
                style: const TextStyle(color: Colors.white),
              ),
            ),
          ] else ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Text(
                    headline,
                    style: const TextStyle(
                      fontFamily: 'Century Gothic',
                      fontSize: 20,
                      height: 1.15,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                ),
                if (ready && distance != null) ...[
                  const SizedBox(width: 8),
                  Flexible(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: _StatusPill(
                        inside: _insideFence,
                        compact: true,
                        label: _insideFence
                            ? l.t(
                                'Upo · ${_fmtDistance(distance)}',
                                'At Campus · ${_fmtDistance(distance)}',
                              )
                            : l.t(
                                'Nje · ${_fmtDistance(distance)}',
                                'Outside · ${_fmtDistance(distance)}',
                              ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            if (showPunch) ...[
              const SizedBox(height: 18),
              Center(
                child: _InDisplayFingerprintButton(
                  enabled: !_punching && primaryEnabled,
                  busy: _punching,
                  onScan: () => _punch(primaryAction),
                ),
              ),
            ],
            const SizedBox(height: 10),
          ],
        ],
      ),
    );

    return Scaffold(
      backgroundColor: palette.page,
      body: Stack(
        children: [
          FlutterMap(
            mapController: _map,
            options: MapOptions(
              initialCenter: initial,
              initialZoom: _campusZoom,
              minZoom: 4,
              maxZoom: 19,
              interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.all,
                enableMultiFingerGestureRace: true,
              ),
              onPositionChanged: (camera, hasGesture) {
                if (hasGesture && _following) {
                  setState(() => _following = false);
                }
              },
            ),
            children: [
              TileLayer(
                // Free OSM tiles (Carto now requires an API key).
                urlTemplate:
                    'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.shulexpert.shule_xpert',
                maxNativeZoom: 19,
                keepBuffer: 2,
              ),
              if (_campusLatLng != null)
                CircleLayer(
                  circles: [
                    CircleMarker(
                      point: _campusLatLng!,
                      // Match configured campus radius (server still decides punch).
                      radius: _radiusM,
                      useRadiusInMeter: true,
                      color: const Color(0xFF2E7D32).withValues(alpha: 0.08),
                      borderStrokeWidth: 2,
                      borderColor: const Color(0xFF2E7D32).withValues(alpha: 0.8),
                    ),
                  ],
                ),
              // Direct guide line: you → campus (Bolt navigation feel).
              if (_pos != null && _campusLatLng != null)
                PolylineLayer(
                  polylines: [
                    Polyline(
                      points: [
                        LatLng(_pos!.latitude, _pos!.longitude),
                        _campusLatLng!,
                      ],
                      strokeWidth: 4.5,
                      color: AppColors.primary.withValues(alpha: 0.9),
                      borderStrokeWidth: 2,
                      borderColor: Colors.white.withValues(alpha: 0.85),
                      pattern: const StrokePattern.dotted(
                        spacingFactor: 1.6,
                        patternFit: PatternFit.scaleUp,
                      ),
                    ),
                  ],
                ),
              if (_trail.length >= 2)
                PolylineLayer(
                  polylines: [
                    Polyline(
                      points: List<LatLng>.from(_trail),
                      strokeWidth: 4,
                      color: const Color(0xFF1565C0).withValues(alpha: 0.7),
                      borderStrokeWidth: 1.2,
                      borderColor: Colors.white.withValues(alpha: 0.8),
                    ),
                  ],
                ),
              if (_pos != null)
                CircleLayer(
                  circles: [
                    CircleMarker(
                      point: LatLng(_pos!.latitude, _pos!.longitude),
                      radius: math.min(math.max(_pos!.accuracy, 3), 8),
                      useRadiusInMeter: true,
                      color: const Color(0xFF1565C0).withValues(alpha: 0.10),
                      borderStrokeWidth: 1,
                      borderColor:
                          const Color(0xFF1565C0).withValues(alpha: 0.3),
                    ),
                  ],
                ),
              MarkerLayer(
                markers: [
                  if (_campusLatLng != null)
                    Marker(
                      point: _campusLatLng!,
                      width: 150,
                      height: 54,
                      alignment: Alignment.topCenter,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.primary,
                              borderRadius: BorderRadius.circular(10),
                              boxShadow: const [
                                BoxShadow(
                                  color: Color(0x33000000),
                                  blurRadius: 8,
                                  offset: Offset(0, 3),
                                ),
                              ],
                            ),
                            child: Text(
                              _campusLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: 'Century Gothic',
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                fontSize: 12,
                              ),
                            ),
                          ),
                          CustomPaint(
                            size: const Size(14, 8),
                            painter: _PinTailPainter(AppColors.primary),
                          ),
                        ],
                      ),
                    ),
                  if (_pos != null)
                    Marker(
                      point: LatLng(_pos!.latitude, _pos!.longitude),
                      width: 56,
                      height: 56,
                      child: AnimatedBuilder(
                        animation: _pulse,
                        builder: (context, _) {
                          final t = _pulse.value;
                          final pulse = 0.55 + (0.45 * (1 - (t - 0.5).abs() * 2));
                          final heading = _pos!.heading;
                          final turn = (heading.isFinite && heading >= 0)
                              ? heading * math.pi / 180
                              : 0.0;
                          return Stack(
                            alignment: Alignment.center,
                            children: [
                              Transform.scale(
                                scale: _moving ? 0.9 + (0.35 * t) : 1,
                                child: Opacity(
                                  opacity: _moving ? (1 - t) * 0.45 : 0.18,
                                  child: Container(
                                    width: 48,
                                    height: 48,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: const Color(0xFF1565C0)
                                          .withValues(alpha: 0.22),
                                    ),
                                  ),
                                ),
                              ),
                              Transform.rotate(
                                angle: turn,
                                child: Transform.translate(
                                  offset: _moving
                                      ? Offset(0, math.sin(t * math.pi * 2) * 1.6)
                                      : Offset.zero,
                                  child: Container(
                                    width: 40,
                                    height: 40,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: const Color(0xFF1565C0),
                                      border: Border.all(
                                        color: Colors.white,
                                        width: 2.5,
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Color(0x44000000),
                                          blurRadius: _moving ? 10 : 8,
                                          offset: const Offset(0, 2),
                                        ),
                                      ],
                                    ),
                                    child: Icon(
                                      _moving
                                          ? Icons.directions_walk_rounded
                                          : Icons.person_rounded,
                                      color: Colors.white.withValues(
                                        alpha: pulse.clamp(0.7, 1.0),
                                      ),
                                      size: 22,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                ],
              ),
            ],
          ),

          // Top overlays + header alerts (above the map, easy to see)
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_headerAlert != null) ...[
                    Material(
                      color: Colors.transparent,
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                        decoration: BoxDecoration(
                          color: _headerAlertError
                              ? const Color(0xFF7F1D1D)
                              : const Color(0xFF14532D),
                          borderRadius: BorderRadius.circular(14),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x33000000),
                              blurRadius: 10,
                              offset: Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            Icon(
                              _headerAlertError
                                  ? Icons.error_outline_rounded
                                  : Icons.check_circle_outline_rounded,
                              color: Colors.white,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _headerAlert!,
                                style: const TextStyle(
                                  fontFamily: 'Century Gothic',
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                  height: 1.25,
                                ),
                              ),
                            ),
                            GestureDetector(
                              onTap: () => setState(() => _headerAlert = null),
                              child: const Icon(
                                Icons.close_rounded,
                                color: Colors.white70,
                                size: 18,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (widget.onBack != null || !widget.embedded) ...[
                        _MapChip(
                          icon: Icons.arrow_back_rounded,
                          label: l.t('Rudi', 'Back'),
                          onTap: () {
                            if (widget.onBack != null) {
                              widget.onBack!();
                            } else {
                              context.pop();
                            }
                          },
                        ),
                        const SizedBox(width: 8),
                      ],
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _MapChip(
                              leading: Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: _pos == null
                                      ? Colors.orange
                                      : const Color(0xFF2E7D32),
                                  shape: BoxShape.circle,
                                ),
                              ),
                              label: _pos == null
                                  ? l.t('Inatafuta GPS…', 'Getting GPS…')
                                  : _moving
                                      ? l.t(
                                          'Unatembea · ±${accuracy?.round() ?? '—'}m',
                                          'Walking · ±${accuracy?.round() ?? '—'}m',
                                        )
                                      : l.t(
                                          'Live GPS · ±${accuracy?.round() ?? '—'}m',
                                          'Live GPS · ±${accuracy?.round() ?? '—'}m',
                                        ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      _RoundMapBtn(
                        icon: Icons.history_rounded,
                        tooltip: l.t('Historia', 'History'),
                        onTap: () {
                          final teacher =
                              context.read<AuthProvider>().isTeacher;
                          if (teacher) {
                            context.push(
                              '/teacher/m/system-attendance-history',
                            );
                          } else {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) =>
                                    const TeacherSystemAttendanceHistoryScreen(),
                              ),
                            );
                          }
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          // Zoom + recenter (map stays interactive under these chips)
          Positioned(
            right: 12,
            bottom: sheetH + 16,
            child: Column(
              children: [
                _RoundMapBtn(
                  icon: Icons.add_rounded,
                  onTap: () => _zoomBy(1),
                ),
                const SizedBox(height: 8),
                _RoundMapBtn(
                  icon: Icons.remove_rounded,
                  onTap: () => _zoomBy(-1),
                ),
                const SizedBox(height: 8),
                _RoundMapBtn(
                  icon: Icons.my_location_rounded,
                  onTap: _recenter,
                ),
              ],
            ),
          ),

          // Bottom sheet
          Align(
            alignment: Alignment.bottomCenter,
            child: sheet,
          ),

          if (_loading && _data == null)
            const Positioned.fill(
              child: ColoredBox(
                color: Color(0x55FFFFFF),
                child: Center(child: CircularProgressIndicator()),
              ),
            ),
        ],
      ),
    );
  }
}

class _BottomSheetPanel extends StatelessWidget {
  final AppPalette palette;
  final bool handle;
  final double maxHeightFactor;
  final double bottomExtra;
  final Color? background;
  final Widget child;
  const _BottomSheetPanel({
    required this.palette,
    required this.handle,
    required this.maxHeightFactor,
    required this.child,
    this.bottomExtra = 0,
    this.background,
  });

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    final bg = background ?? palette.sheet;
    final dark = background != null;
    return Container(
      width: double.infinity,
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * maxHeightFactor,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: 24,
            offset: Offset(0, -4),
          ),
        ],
      ),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(16, 8, 16, 12 + bottom + bottomExtra),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (handle)
              Container(
                width: 42,
                height: 4,
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                  color: dark
                      ? Colors.white.withValues(alpha: 0.28)
                      : palette.border,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            child,
          ],
        ),
      ),
    );
  }
}

class _RoundMapBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final String? tooltip;
  const _RoundMapBtn({
    required this.icon,
    required this.onTap,
    this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    final btn = Material(
      color: context.palette.card,
      shape: const CircleBorder(),
      elevation: 3,
      shadowColor: const Color(0x33000000),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 42,
          height: 42,
          child: Icon(icon, color: AppColors.primary, size: 22),
        ),
      ),
    );
    if (tooltip == null || tooltip!.isEmpty) return btn;
    return Tooltip(message: tooltip!, child: btn);
  }
}

class _StatusPill extends StatelessWidget {
  final bool inside;
  final String label;
  final bool compact;
  const _StatusPill({
    required this.inside,
    required this.label,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final color = inside ? const Color(0xFF2E7D32) : const Color(0xFFEF6C00);
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 12,
        vertical: compact ? 5 : 8,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            inside ? Icons.near_me_rounded : Icons.navigation_rounded,
            size: compact ? 14 : 16,
            color: color,
          ),
          SizedBox(width: compact ? 4 : 6),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'Century Gothic',
                fontSize: compact ? 11 : 12.5,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoChip extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String text;
  final VoidCallback? onTap;
  const _InfoChip({
    required this.icon,
    required this.color,
    required this.text,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Row(
            children: [
              Icon(icon, color: color, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  text,
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
              ),
              if (onTap != null)
                Icon(Icons.refresh_rounded, size: 18, color: color),
            ],
          ),
        ),
      ),
    );
  }
}

class _MapChip extends StatelessWidget {
  final IconData? icon;
  final Widget? leading;
  final String label;
  final bool filled;
  final VoidCallback? onTap;
  const _MapChip({
    this.icon,
    this.leading,
    required this.label,
    this.filled = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final bg = filled ? AppColors.primary : Colors.white.withValues(alpha: 0.94);
    final fg = filled ? Colors.white : const Color(0xFF1A1A1A);
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(999),
      elevation: 2,
      shadowColor: const Color(0x33000000),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (leading != null) ...[
                leading!,
                const SizedBox(width: 8),
              ],
              if (icon != null) ...[
                Icon(icon, size: 16, color: fg),
                const SizedBox(width: 6),
              ],
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 140),
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: fg,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PinTailPainter extends CustomPainter {
  final Color color;
  const _PinTailPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width / 2, size.height)
      ..lineTo(size.width, 0)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _PinTailPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// In-display fingerprint — lights up while finger is down, then scans.
class _InDisplayFingerprintButton extends StatefulWidget {
  final bool enabled;
  final bool busy;
  final Future<void> Function() onScan;

  const _InDisplayFingerprintButton({
    required this.enabled,
    required this.busy,
    required this.onScan,
  });

  @override
  State<_InDisplayFingerprintButton> createState() =>
      _InDisplayFingerprintButtonState();
}

class _InDisplayFingerprintButtonState
    extends State<_InDisplayFingerprintButton>
    with TickerProviderStateMixin {
  static const _cyan = Color(0xFF4FD1C5);
  static const _cyanBright = Color(0xFFE6FFFC);

  late final AnimationController _idle;
  late final AnimationController _press;
  late final AnimationController _scan;
  bool _fingerDown = false;
  bool _committing = false;

  @override
  void initState() {
    super.initState();
    _idle = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..repeat(reverse: true);
    _press = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 140),
    );
    _scan = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 720),
    );
  }

  @override
  void dispose() {
    _idle.dispose();
    _press.dispose();
    _scan.dispose();
    super.dispose();
  }

  bool get _active => widget.enabled && !widget.busy && !_committing;

  void _onFingerDown(TapDownDetails _) {
    if (!_active) return;
    setState(() => _fingerDown = true);
    HapticFeedback.selectionClick();
    _press.forward();
    _idle.stop();
  }

  Future<void> _onFingerUp([TapUpDetails? _]) async {
    if (!_fingerDown || _committing) return;
    setState(() {
      _fingerDown = false;
      _committing = true;
    });
    HapticFeedback.mediumImpact();
    await _scan.forward(from: 0);
    HapticFeedback.lightImpact();
    try {
      await widget.onScan();
    } finally {
      if (mounted) {
        _scan.reset();
        _press.reverse();
        _idle.repeat(reverse: true);
        setState(() => _committing = false);
      }
    }
  }

  void _onFingerCancel() {
    if (_committing) return;
    setState(() => _fingerDown = false);
    _press.reverse();
    if (!_idle.isAnimating) _idle.repeat(reverse: true);
  }

  @override
  Widget build(BuildContext context) {
    final dim = !_active && !widget.busy;

    return GestureDetector(
      onTapDown: _active ? _onFingerDown : null,
      onTapUp: _active || _fingerDown ? _onFingerUp : null,
      onTapCancel: _onFingerCancel,
      child: AnimatedBuilder(
        animation: Listenable.merge([_idle, _press, _scan]),
        builder: (context, _) {
          final idleT = Curves.easeInOut.transform(_idle.value);
          final pressT = Curves.easeOut.transform(_press.value);
          final scanT = Curves.easeOutCubic.transform(_scan.value);
          final lit = _fingerDown || _committing || widget.busy;
          final intensity = lit
              ? (0.55 + 0.45 * math.max(pressT, scanT))
              : (0.22 + 0.18 * idleT);
          final scale = 1.0 - 0.07 * pressT + 0.02 * scanT;

          return Transform.scale(
            scale: scale,
            child: SizedBox(
              width: 92,
              height: 92,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  if (lit) ...[
                    for (final t in [0.4, 0.7, 1.0])
                      Opacity(
                        opacity:
                            ((1 - (scanT / t).clamp(0.0, 1.0)) * pressT)
                                .clamp(0.0, 0.85),
                        child: Container(
                          width: 64 + 36 * (scanT / t).clamp(0.0, 1.0),
                          height: 64 + 36 * (scanT / t).clamp(0.0, 1.0),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: _cyanBright.withValues(
                                alpha: 0.5 * (1 - scanT),
                              ),
                              width: 1.5,
                            ),
                          ),
                        ),
                      ),
                  ],
                  Container(
                    width: 84,
                    height: 84,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          Color.lerp(
                                const Color(0xFF0B1218),
                                _cyan,
                                lit ? 0.22 + 0.35 * intensity : 0.06,
                              ) ??
                              const Color(0xFF0B1218),
                          const Color(0xFF030508),
                        ],
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: _cyan.withValues(
                            alpha: dim ? 0.12 : intensity,
                          ),
                          blurRadius: lit ? 18 + 14 * intensity : 8,
                          spreadRadius: lit ? 2 + 4 * pressT : 0.5,
                        ),
                        if (lit)
                          BoxShadow(
                            color: _cyanBright.withValues(
                              alpha: 0.35 * intensity,
                            ),
                            blurRadius: 30,
                            spreadRadius: 1,
                          ),
                      ],
                      border: Border.all(
                        color: _cyan.withValues(
                          alpha: dim
                              ? 0.18
                              : (lit ? 0.95 : 0.4 + 0.25 * idleT),
                        ),
                        width: lit ? 2 : 1.4,
                      ),
                    ),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        if (!widget.busy)
                          Icon(
                            Icons.fingerprint_rounded,
                            size: 46,
                            color: (Color.lerp(
                                      _cyan,
                                      _cyanBright,
                                      lit ? intensity : idleT * 0.3,
                                    ) ??
                                    _cyan)
                                .withValues(alpha: dim ? 0.32 : 1),
                          ),
                        if (widget.busy)
                          const SizedBox(
                            width: 26,
                            height: 26,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.4,
                              color: _cyanBright,
                            ),
                          ),
                        if (lit && !widget.busy)
                          ClipOval(
                            child: Align(
                              alignment: Alignment(
                                0,
                                _fingerDown && !_committing
                                    ? -0.2
                                    : -1 + 2 * scanT,
                              ),
                              child: Container(
                                height: _fingerDown && !_committing ? 34 : 18,
                                width: 78,
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      _cyanBright.withValues(alpha: 0),
                                      _cyanBright.withValues(
                                        alpha: 0.55 + 0.25 * pressT,
                                      ),
                                      _cyanBright.withValues(alpha: 0),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
