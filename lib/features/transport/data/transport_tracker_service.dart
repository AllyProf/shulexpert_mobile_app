import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter_ringtone_player/flutter_ringtone_player.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../../board/presentation/board_widgets.dart';
import '../presentation/transport_widgets.dart';
import 'transport_api.dart';

/// App-wide real-time GPS tracker for the Transport Officer role.
///
/// Uses Google FusedLocationProvider (`forceLocationManager: false`,
/// `intervalDuration: 500ms`, `distanceFilter: 0`, `bestForNavigation`) which
/// fuses GPS satellites + Wi-Fi + accelerometer/IMU so real-time walking and
/// driving motion works BOTH indoors and outdoors without stalling.
class TransportTrackerService extends ChangeNotifier {
  final TransportApi api;

  TransportTrackerService(this.api);

  List<Map<String, dynamic>> _vehicles = const [];
  int? _activeVehicleId;
  String? _activeVehicleName;

  Position? _latestPosition;
  LatLng? _currentPoint;
  LatLng? _previousPoint;
  final List<LatLng> _trail = [];

  /// Rolling 4-second history of GPS points for responsive walking/driving
  /// motion detection and smooth heading/speed calculation.
  final List<(DateTime, LatLng)> _recentFixes = [];

  double _speedKmh = 0;
  double? _heading;
  double? _accuracyM;
  DateTime? _lastSentAt;
  DateTime? _lastFixAt;
  DateTime? _lastMovedAt;
  DateTime? _stoppedSince;
  bool _isMoving = false;
  int _sentCount = 0;
  int _gpsFixCount = 0;

  bool _started = false;
  bool _pushing = false;
  bool _inFlight = false;
  bool _reducedAccuracy = false;
  String? _error;

  static const _stopAlarmAsset = 'assets/sounds/alarm_bright.wav';
  final _stopAlarm = FlutterRingtonePlayer();
  bool _stopAlarmRinging = false;
  bool _stopAlarmMuted = false;
  bool _hasActiveTrip = false;
  int _heartbeatTicks = 0;

  StreamSubscription<Position>? _posSub;
  Timer? _heartbeatTimer;
  Timer? _motionWatchdog;

  List<Map<String, dynamic>> get vehicles => _vehicles;
  int? get activeVehicleId => _activeVehicleId;
  String? get activeVehicleName => _activeVehicleName;
  LatLng? get currentPoint => _currentPoint;
  LatLng? get previousPoint => _previousPoint;
  List<LatLng> get trail => List.unmodifiable(_trail);
  double get speedKmh => _speedKmh;
  double? get heading => _heading;
  double? get accuracyM => _accuracyM;
  DateTime? get lastSentAt => _lastSentAt;
  DateTime? get lastFixAt => _lastFixAt;
  DateTime? get stoppedSince => _stoppedSince;
  bool get isMoving => _isMoving;
  int get sentCount => _sentCount;
  int get gpsFixCount => _gpsFixCount;
  bool get isStarted => _started;
  bool get pushing => _pushing;
  bool get reducedAccuracy => _reducedAccuracy;
  String? get error => _error;
  bool get stopAlarmRinging => _stopAlarmRinging;
  bool get stopAlarmMuted => _stopAlarmMuted;
  bool get hasActiveTrip => _hasActiveTrip;

  void setHasActiveTrip(bool active) {
    if (_hasActiveTrip == active) return;
    _hasActiveTrip = active;
    unawaited(_syncStopAlarm());
    notifyListeners();
  }

  Future<void> refreshActiveTrips() async {
    try {
      final res = await api.trips(date: transportTodayIso());
      final d = asMap(res['data'] ?? res);
      final trips = asMaps(d['trips'] ?? d['items'] ?? res['data']);
      final active = trips.any((t) {
        final st = s(t['status']).toLowerCase();
        return st.contains('board') ||
            st.contains('open') ||
            st.contains('active') ||
            st.contains('progress');
      });
      setHasActiveTrip(active);
    } catch (_) {}
  }

  void toggleStopAlarmMute() {
    _stopAlarmMuted = !_stopAlarmMuted;
    _syncStopAlarm();
    notifyListeners();
  }

  Future<void> _syncStopAlarm() async {
    // Ring only when an active trip has started AND the bus has been stopped >= 3s.
    final stoppedLongEnough =
        _stoppedSince != null &&
        DateTime.now().difference(_stoppedSince!).inSeconds >= 3;
    final shouldRing =
        _started &&
        _hasActiveTrip &&
        _currentPoint != null &&
        !_isMoving &&
        stoppedLongEnough &&
        !_stopAlarmMuted;

    if (shouldRing) {
      if (_stopAlarmRinging) return;
      _stopAlarmRinging = true;
      try {
        await _stopAlarm.stop();
        await _stopAlarm.play(
          fromAsset: _stopAlarmAsset,
          volume: 1.0,
          looping: true,
          asAlarm: true,
        );
      } catch (_) {
        _stopAlarmRinging = false;
      }
    } else {
      if (!_stopAlarmRinging) return;
      _stopAlarmRinging = false;
      try {
        await _stopAlarm.stop();
      } catch (_) {}
    }
  }

  LocationSettings get _liveGpsSettings {
    if (!kIsWeb && Platform.isAndroid) {
      return AndroidSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        distanceFilter: 0,
        intervalDuration: const Duration(milliseconds: 500),
        // FusedLocationProvider fuses GPS + Wi-Fi + IMU so walking works
        // smoothly both indoors and outdoors at 2 Hz.
        forceLocationManager: false,
      );
    }
    if (!kIsWeb && Platform.isIOS) {
      return AppleSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        activityType: ActivityType.automotiveNavigation,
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

  Future<void> ensureStarted({
    int? vehicleId,
    String? vehicleName,
    List<Map<String, dynamic>>? vehicles,
  }) async {
    if (vehicles != null && vehicles.isNotEmpty) {
      _vehicles = vehicles;
    }
    if (_vehicles.isEmpty) {
      try {
        final res = await api.vehicles();
        final d = asMap(res['data'] ?? res);
        final list = asMaps(d['vehicles'] ?? d['items'] ?? res['data']);
        if (list.isNotEmpty) _vehicles = list;
      } catch (_) {}
    }

    if (vehicleId != null) {
      _activeVehicleId = vehicleId;
      _activeVehicleName = vehicleName ?? _activeVehicleName;
    } else if (_activeVehicleId == null && _vehicles.isNotEmpty) {
      final first = _vehicles.first;
      _activeVehicleId = transportInt(
        first['vehicleID'] ?? first['transport_vehicle_id'] ?? first['id'],
      );
      _activeVehicleName = vehicleLabel(first);
    }

    if (_activeVehicleId == null) {
      notifyListeners();
      return;
    }

    if (_started) {
      notifyListeners();
      return;
    }

    final hasPerm = await _ensurePermission();
    if (!hasPerm) {
      notifyListeners();
      return;
    }

    _started = true;
    notifyListeners();
    unawaited(refreshActiveTrips());

    // Seed immediately with last known fix if available (non-blocking).
    try {
      final last = await Geolocator.getLastKnownPosition();
      if (last != null) {
        _onGpsFix(last, isSeed: true);
        unawaited(_sendLatestToServer());
      }
    } catch (_) {}

    // Start continuous 500ms FusedLocationProvider stream IMMEDIATELY (never
    // blocked by a slow getCurrentPosition call!).
    await _posSub?.cancel();
    _posSub = Geolocator.getPositionStream(
      locationSettings: _liveGpsSettings,
    ).listen(
      (pos) {
        _onGpsFix(pos);
        final sinceLast = _lastSentAt == null
            ? 999
            : DateTime.now().difference(_lastSentAt!).inSeconds;
        if (sinceLast >= (_isMoving ? 3 : 6)) {
          unawaited(_sendLatestToServer());
        }
      },
      onError: (Object err) {
        debugPrint('[TransportGPS] stream error: $err');
      },
    );

    // Constant 5s server heartbeat pushing the latest streamed fix.
    _heartbeatTimer?.cancel();
    _heartbeatTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      _heartbeatTicks += 1;
      if (_latestPosition != null) {
        unawaited(_sendLatestToServer());
      }
      if (_heartbeatTicks % 4 == 0) {
        unawaited(refreshActiveTrips());
      }
    });

    // 1-second motion & stop-alarm watchdog.
    _motionWatchdog?.cancel();
    _motionWatchdog = Timer.periodic(const Duration(seconds: 1), (_) {
      final now = DateTime.now();
      if (_isMoving && _lastMovedAt != null) {
        if (now.difference(_lastMovedAt!) >= const Duration(seconds: 5)) {
          _isMoving = false;
          _speedKmh = 0;
          _stoppedSince ??= now;
          notifyListeners();
        }
      }
      unawaited(_syncStopAlarm());
    });
  }

  Future<void> selectVehicle(int vehicleId, String name) async {
    final changed = _activeVehicleId != vehicleId;
    _activeVehicleId = vehicleId;
    _activeVehicleName = name;
    if (changed) {
      _trail.clear();
      if (_currentPoint != null) _trail.add(_currentPoint!);
    }
    notifyListeners();
    if (!_started) {
      await ensureStarted(vehicleId: vehicleId, vehicleName: name);
    } else if (_latestPosition != null) {
      await _sendLatestToServer();
    } else {
      await pushNow();
    }
  }

  Future<bool> _ensurePermission() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        _error = 'Location service (GPS) is disabled';
        notifyListeners();
        return false;
      }
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        _error = 'Location permission denied';
        notifyListeners();
        return false;
      }
      // On Android 12+, "Approximate" (Coarse-only) permission makes Android
      // throttle GPS to once every 10 minutes! Detect & prompt for Precise.
      try {
        var acc = await Geolocator.getLocationAccuracy();
        if (acc == LocationAccuracyStatus.reduced) {
          await Geolocator.requestPermission();
          acc = await Geolocator.getLocationAccuracy();
        }
        _reducedAccuracy = acc == LocationAccuracyStatus.reduced;
      } catch (_) {
        _reducedAccuracy = false;
      }
      _error = null;
      return true;
    } catch (e) {
      _error = '$e';
      notifyListeners();
      return false;
    }
  }

  Future<bool> pushNow() async {
    if (_activeVehicleId == null || _inFlight) return false;
    final hasPerm = await _ensurePermission();
    if (!hasPerm) return false;

    if (_latestPosition != null) {
      return _sendLatestToServer();
    }

    _inFlight = true;
    _pushing = true;
    notifyListeners();
    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: _liveGpsSettings,
      );
      _onGpsFix(pos);
      _inFlight = false;
      return await _sendLatestToServer();
    } catch (_) {
      return false;
    } finally {
      _inFlight = false;
      _pushing = false;
      notifyListeners();
    }
  }

  void _onGpsFix(Position p, {bool isSeed = false}) {
    final now = DateTime.now();
    final next = LatLng(p.latitude, p.longitude);
    final prev = _latestPosition;
    var moved = false;
    double stepMeters = 0;

    if (!isSeed) _gpsFixCount += 1;

    if (prev != null) {
      stepMeters = Geolocator.distanceBetween(
        prev.latitude,
        prev.longitude,
        p.latitude,
        p.longitude,
      );
    }

    // Track rolling 4-second window so walking speed & displacement are crisp
    _recentFixes.add((now, next));
    _recentFixes.removeWhere((e) => now.difference(e.$1).inSeconds > 4);

    double windowMeters = 0;
    double windowSecs = 0;
    if (_recentFixes.length >= 2) {
      windowMeters = Geolocator.distanceBetween(
        _recentFixes.first.$2.latitude,
        _recentFixes.first.$2.longitude,
        next.latitude,
        next.longitude,
      );
      windowSecs = now.difference(_recentFixes.first.$1).inMilliseconds / 1000.0;
    }

    // Require real net directional progress (filters out 0.2m-0.5m stationary
    // GPS jitter so stopping is detected accurately and triggers the alarm!).
    final hwSpeedKmh = (p.speed.isFinite && p.speed >= 0.42)
        ? p.speed * 3.6
        : 0.0;
    if (!isSeed && (hwSpeedKmh >= 1.5 || windowMeters >= 1.8)) {
      moved = true;
      _lastMovedAt = now;
    }

    if (prev != null) {
      if (moved) {
        _previousPoint = LatLng(prev.latitude, prev.longitude);
        if (!p.heading.isFinite || p.heading <= 0) {
          if (_recentFixes.length >= 2 && windowMeters >= 1.2) {
            _heading = const Distance().bearing(_recentFixes.first.$2, next);
          }
        }
      }
      if (moved &&
          (_trail.isEmpty ||
              Geolocator.distanceBetween(
                    _trail.last.latitude,
                    _trail.last.longitude,
                    next.latitude,
                    next.longitude,
                  ) >=
                  0.8)) {
        _trail.add(next);
        if (_trail.length > 160) {
          _trail.removeRange(0, _trail.length - 160);
        }
      }
    } else {
      _trail
        ..clear()
        ..add(next);
    }

    var computedSpeedKmh = hwSpeedKmh;
    if (computedSpeedKmh < 1.0 && windowMeters >= 1.5 && windowSecs >= 0.8) {
      final est = (windowMeters / windowSecs) * 3.6;
      if (est <= 140) computedSpeedKmh = est;
    }

    final stillMoving =
        _lastMovedAt != null &&
        now.difference(_lastMovedAt!) < const Duration(seconds: 5);

    _latestPosition = p;
    _currentPoint = next;
    _lastFixAt = now;
    _accuracyM = p.accuracy;
    if (p.heading.isFinite && p.heading > 0) _heading = p.heading;

    _isMoving = moved || stillMoving;
    if (_isMoving) {
      _stoppedSince = null;
      _stopAlarmMuted = false; // re-arm alarm automatically for next stop
      _speedKmh = double.parse(computedSpeedKmh.toStringAsFixed(1));
    } else {
      _speedKmh = 0.0;
      _stoppedSince ??= now;
    }

    debugPrint(
      '[TransportGPS] fix#$_gpsFixCount step=${stepMeters.toStringAsFixed(2)}m '
      'win=${windowMeters.toStringAsFixed(2)}m speed=${_speedKmh}km/h moving=$_isMoving',
    );

    unawaited(_syncStopAlarm());
    notifyListeners();
  }

  Future<bool> _sendLatestToServer() async {
    final vid = _activeVehicleId;
    final pos = _latestPosition;
    if (vid == null || pos == null || _inFlight) return false;

    _inFlight = true;
    _pushing = true;
    notifyListeners();
    try {
      final res = await api.pushLocation(
        vehicleId: vid,
        lat: pos.latitude,
        lng: pos.longitude,
        speedKmh: _speedKmh,
        heading: _heading,
        accuracyM: _accuracyM,
      );
      if (res['success'] == false) {
        _error = s(res['message']).isNotEmpty
            ? s(res['message'])
            : s(res['error']);
        return false;
      }
      _lastSentAt = DateTime.now();
      _sentCount += 1;
      _error = null;
      return true;
    } catch (_) {
      return false;
    } finally {
      _inFlight = false;
      _pushing = false;
      notifyListeners();
    }
  }

  void stop() {
    _posSub?.cancel();
    _posSub = null;
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    _motionWatchdog?.cancel();
    _motionWatchdog = null;
    _started = false;
    _pushing = false;
    _inFlight = false;
    _hasActiveTrip = false;
    _stopAlarmRinging = false;
    unawaited(_stopAlarm.stop());
    notifyListeners();
  }

  @override
  void dispose() {
    stop();
    super.dispose();
  }
}
