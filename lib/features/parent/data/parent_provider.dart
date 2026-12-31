import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show Icons;

import '../../../core/api/api_exception.dart';
import '../../../core/notifications/local_notifications.dart';
import '../../../core/widgets/in_app_notifier.dart';
import '../../../core/utils/relative_time.dart';
import 'parent_alerts.dart';
import 'parent_api.dart';

class ParentProvider extends ChangeNotifier {
  final ParentApi api;

  ParentProvider(this.api);

  bool loadingDashboard = false;
  bool loadingNotifications = false;
  String? error;
  Map<String, dynamic>? dashboard;
  List<Map<String, dynamic>> notifications = const [];
  int unread = 0;
  int unreadResults = 0;
  int unreadHomePackages = 0;
  int unreadNotes = 0;
  int unreadPastPapers = 0;
  int unreadAnnouncements = 0;
  bool pocketMoneyEnabled = false;
  List<Map<String, dynamic>> resultCards = const [];
  List<Map<String, dynamic>> alerts = const [];
  bool resultsVerified = false;

  List<Map<String, dynamic>> get homeAlerts =>
      mergeHomeAlerts(notifications, alerts);
  List<Map<String, dynamic>> serviceCards = const [];

  bool get hasAnnouncements {
    final d = dashboard;
    if (d == null) return true;
    bool? flag(dynamic v) {
      if (v == true) return true;
      if (v == false) return false;
      return null;
    }

    final direct = flag(d['announcements_enabled']);
    if (direct != null) return direct;
    final features = d['features'];
    if (features is Map) {
      final f =
          flag(features['announcements']) ??
          flag(features['announcements_enabled']);
      if (f != null) return f;
    }
    final school = d['school'];
    if (school is Map) {
      final s = flag(school['announcements_enabled']);
      if (s != null) return s;
    }
    return true;
  }

  bool get hasPocketMoney => pocketMoneyEnabled;

  /// Menu gate: services card, school feature, or a live hub response.
  Future<void> refreshPocketMoneyFlag() async {
    var enabled = _featureOn(dashboard, const [
      'pocket_money',
      'pocket_money_enabled',
    ]);
    try {
      final svc = await api.services();
      _ingestServices(svc);
      if (_payloadHasPocketMoney(svc) || _payloadHasPocketMoney(serviceCards)) {
        enabled = true;
      }
    } catch (_) {}
    try {
      final pm = await api.pocketMoney();
      final code = '${pm['error_code'] ?? pm['code'] ?? ''}';
      if (code == 'pocket_money_disabled' ||
          (pm['success'] == false &&
              '$pm'.toLowerCase().contains('pocket_money_disabled'))) {
        enabled = false;
      } else if (pm['success'] != false) {
        enabled = true;
      }
    } on ApiException catch (e) {
      final hay = '${e.code} ${e.message}'.toLowerCase();
      if (e.code == 'pocket_money_disabled' ||
          hay.contains('pocket_money_disabled') ||
          hay.contains('pocket money is not enabled')) {
        enabled = false;
      }
    } catch (_) {}
    if (pocketMoneyEnabled == enabled) return;
    pocketMoneyEnabled = enabled;
    notifyListeners();
  }

  /// Notifications the parent already read on this device. Kept so a slow or
  /// stale server response can never bring a read item (or the header badge)
  /// back.
  final Set<String> _locallyRead = <String>{};

  /// Notification keys already seen on this device. The first load only fills
  /// this set; later loads raise an in-app banner for anything new.
  final Set<String> _announced = <String>{};
  bool _baselineDone = false;
  bool _resultsBaselineDone = false;
  int _lastUnreadResults = 0;
  Timer? _poller;

  List<Map<String, dynamic>> _announcements = const [];

  /// Updates the parent opened or swiped away from the home card.
  final Set<String> _hiddenUpdates = <String>{};

  /// New school updates for the home card. Empty means the card is hidden.
  List<Map<String, dynamic>> get newUpdates => schoolUpdates(
    unreadNotifications: notifications.where(_isUnread).toList(),
    announcements: hasAnnouncements ? _announcements : const [],
    hidden: _hiddenUpdates,
  );

  /// Takes [updates] off the home card. Anything newer still shows.
  void hideUpdates(Iterable<Map<String, dynamic>> updates) {
    _hiddenUpdates.addAll(updates.map(updateKey));
    notifyListeners();
  }

  // ---- live refresh --------------------------------------------------------

  /// Keeps the header badge and alert counts fresh while the app is open.
  void startAutoRefresh({Duration every = const Duration(seconds: 30)}) {
    _poller?.cancel();
    _poller = Timer.periodic(every, (timer) {
      loadNotifications(silent: true);
      // Announcements change rarely, so check them less often.
      if (timer.tick % 4 == 0) refreshAnnouncements();
    });
  }

  Future<void> refreshAnnouncements() async {
    if (!hasAnnouncements) return;
    try {
      final a = await api.announcements();
      final ad = (a['data'] as Map?)?.cast<String, dynamic>() ?? a;
      _announcements = _asMaps(ad['announcements']);
      unreadAnnouncements = _asInt(ad['unread_count']) ?? unreadAnnouncements;
      notifyListeners();
    } catch (_) {}
  }

  void stopAutoRefresh() {
    _poller?.cancel();
    _poller = null;
  }

  @override
  void dispose() {
    stopAutoRefresh();
    super.dispose();
  }

  // ---- loading -------------------------------------------------------------

  Future<void> loadHome() async {
    loadingDashboard = true;
    error = null;
    notifyListeners();
    try {
      final dash = await api.dashboard();
      dashboard = (dash['data'] as Map?)?.cast<String, dynamic>() ?? dash;
      resultCards = _asMaps(dashboard?['result_cards']);
      final dashboardAlerts = _asMaps(dashboard?['alerts']);
      await _loadPublishedResults();
      alerts = tidyParentAlerts(dashboardAlerts, publishedCards: resultCards);
      final badges = dashboard?['badges'];
      unreadAnnouncements =
          _asInt(dashboard?['unread_announcements']) ??
          (badges is Map ? _asInt(badges['unread_announcements']) : null) ??
          unreadAnnouncements;
      await refreshPocketMoneyFlag();
      await loadNotifications(silent: true);
      await refreshAnnouncements();
    } on ApiException catch (e) {
      error = e.message;
    } catch (e) {
      error = friendlyError(e);
    } finally {
      loadingDashboard = false;
      notifyListeners();
    }
  }

  /// Home cards must match what the results screen can actually open.
  Future<void> _loadPublishedResults() async {
    try {
      final res = await api.resultsHub();
      final data = (res['data'] as Map?)?.cast<String, dynamic>() ?? res;
      resultCards = sortNewestFirst(_asMaps(data['result_cards']));
      resultsVerified = true;
    } catch (_) {
      // Keep the parent's notifications when results could not be checked.
      resultCards = const [];
      resultsVerified = false;
    }
  }

  Future<void> loadNotifications({bool silent = false}) async {
    if (!silent) {
      loadingNotifications = true;
      notifyListeners();
    }
    try {
      final res = await api.notifications();
      final data = (res['data'] as Map?)?.cast<String, dynamic>() ?? res;
      final raw = data['notifications'] ?? res['notifications'];
      final fromServer = raw is List
          ? raw.whereType<Map>().map((e) => e.cast<String, dynamic>()).toList()
          : <Map<String, dynamic>>[];

      _announceNew(fromServer);
      final serverListedUnread = fromServer.where(_isUnread).length;
      notifications = tidyParentAlerts(
        [
          for (final n in fromServer)
            _locallyRead.contains(_key(n))
                ? {...n, 'is_viewed': true, 'is_read': true}
                : n,
        ],
        publishedCards: resultCards,
        hideUnreleased: resultsVerified,
      );
      resultCards = stampPublishTimes(resultCards, notifications);

      final serverUnread =
          _asInt(res['unread']) ??
          _asInt(data['unread']) ??
          _asInt(data['unread_count']) ??
          serverListedUnread;
      // Unread items the server knows about that are beyond the returned list.
      final beyondList = math.max(0, serverUnread - serverListedUnread);
      unread = notifications.where(_isUnread).length + beyondList;

      // What the parent sees in the list is the truth for the alerts; fall
      // back to server counters only when the list itself is empty.
      if (notifications.isEmpty) {
        unreadResults =
            _asInt(res['unread_results']) ??
            _asInt(data['unread_results']) ??
            _countBySource(_resultSources);
        unreadHomePackages =
            _asInt(res['unread_home_packages']) ??
            _asInt(data['unread_home_packages']) ??
            _countBySource(_packageSources);
        unreadNotes =
            _asInt(res['unread_notes']) ??
            _asInt(data['unread_notes']) ??
            _countBySource(_noteSources);
        unreadPastPapers =
            _asInt(res['unread_past_papers']) ??
            _asInt(data['unread_past_papers']) ??
            _countBySource(_paperSources);
      } else {
        _recountCategories();
      }
      _announceResultBump();
      error = null;
    } on ApiException catch (e) {
      if (!silent) error = e.message;
    } catch (e) {
      if (!silent) error = friendlyError(e);
    } finally {
      if (!silent) loadingNotifications = false;
      notifyListeners();
    }
  }

  /// When exam/results unread rises (even without a notification row), toast + tray.
  void _announceResultBump() {
    final next = unreadResults;
    if (!_resultsBaselineDone) {
      _resultsBaselineDone = true;
      _lastUnreadResults = next;
      return;
    }
    final prev = _lastUnreadResults;
    _lastUnreadResults = next;
    if (next <= prev) return;
    final delta = next - prev;
    final title = delta == 1
        ? 'New exam results published'
        : '$delta new exam results published';
    const message = 'Tap to open results';
    InAppNotifier.show(
      title: title,
      message: message,
      route: '/parent-results',
      icon: Icons.assignment_turned_in_rounded,
    );
    LocalNotifications.show(
      id: 7100 + (DateTime.now().millisecondsSinceEpoch % 100),
      title: title,
      body: message,
    );
  }

  void _announceNew(List<Map<String, dynamic>> fromServer) {
    final fresh = <Map<String, dynamic>>[];
    for (final n in fromServer) {
      final k = _key(n);
      if (_announced.add(k) &&
          _baselineDone &&
          _isUnread(n) &&
          !_locallyRead.contains(k)) {
        fresh.add(n);
      }
    }
    _baselineDone = true;
    if (fresh.isEmpty) return;
    final first = fresh.first;
    final extra = fresh.length > 1 ? '  (+${fresh.length - 1})' : '';
    final title = '${first['title'] ?? 'New notification'}$extra';
    final message = '${first['message'] ?? first['body'] ?? ''}';
    final source =
        '${first['source'] ?? first['type'] ?? first['screen'] ?? ''}'
            .toLowerCase();
    final isExam =
        source.contains('exam') ||
        source.contains('result') ||
        source.contains('published') ||
        title.toLowerCase().contains('exam') ||
        title.toLowerCase().contains('result') ||
        title.toLowerCase().contains('published');
    final route = isExam ? '/parent-results' : '/notices';
    final icon = isExam
        ? Icons.assignment_turned_in_rounded
        : Icons.notifications_active_rounded;

    InAppNotifier.show(
      title: title,
      message: message,
      route: route,
      icon: icon,
    );

    // Also raise a system tray notification (works when app is open/background).
    final id =
        int.tryParse('${first['id']}') ??
        DateTime.now().millisecondsSinceEpoch.remainder(100000);
    LocalNotifications.show(
      id: 7000 + (id % 1000),
      title: title,
      body: message.isEmpty ? 'ShuleXpert' : message,
    );
  }

  /// Forget what was seen (called on sign-out).
  void reset() {
    stopAutoRefresh();
    _announced.clear();
    _locallyRead.clear();
    _hiddenUpdates.clear();
    _announcements = const [];
    _baselineDone = false;
    _resultsBaselineDone = false;
    _lastUnreadResults = 0;
    notifications = const [];
    unread = 0;
    unreadResults = 0;
    unreadHomePackages = 0;
    unreadNotes = 0;
    unreadPastPapers = 0;
    unreadAnnouncements = 0;
    pocketMoneyEnabled = false;
    resultCards = const [];
    resultsVerified = false;
    alerts = const [];
    serviceCards = const [];
    dashboard = null;
    notifyListeners();
  }

  // ---- helpers -------------------------------------------------------------

  static const _resultSources = [
    'results',
    'result',
    'exam',
    'exams',
    'report',
    'published',
  ];
  static const _packageSources = ['home_package', 'home_packages', 'package'];
  static const _noteSources = ['note', 'notes'];
  static const _paperSources = ['past_paper', 'past_papers'];

  String _key(Map<String, dynamic> n) => updateKey(n);

  bool _flagTrue(dynamic v) =>
      v == true || v == 1 || v == '1' || v == 'true' || v == 'yes';

  bool _flagFalse(dynamic v) =>
      v == false || v == 0 || v == '0' || v == 'false' || v == 'no';

  bool _isUnread(Map<String, dynamic> n) {
    if (_locallyRead.contains(_key(n))) return false;
    final viewed = n['is_viewed'] ?? n['is_read'] ?? n['viewed'] ?? n['read'];
    if (_flagFalse(viewed)) return true;
    if (_flagTrue(viewed)) return false;
    if (_flagTrue(n['unread'])) return true;
    // No explicit read flag → treat as unread so exam/result alerts appear.
    return viewed == null;
  }

  int _countBySource(List<String> sources) {
    return notifications.where((n) {
      if (!_isUnread(n)) return false;
      final source = '${n['source'] ?? n['type'] ?? n['screen'] ?? ''}'
          .toLowerCase();
      return sources.any((s) => source.contains(s));
    }).length;
  }

  void _recountCategories() {
    unreadResults = _countBySource(_resultSources);
    unreadHomePackages = _countBySource(_packageSources);
    unreadNotes = _countBySource(_noteSources);
    unreadPastPapers = _countBySource(_paperSources);
  }

  // ---- mark read -----------------------------------------------------------

  /// Marks every unread notification as read (clears header/nav badge).
  Future<void> markAllRead() async {
    for (final n in notifications) {
      _locallyRead.add(_key(n));
    }
    // Optimistic UI so the header badge clears immediately.
    notifications = [
      for (final n in notifications) {...n, 'is_viewed': true, 'is_read': true},
    ];
    unread = 0;
    unreadResults = 0;
    unreadHomePackages = 0;
    unreadNotes = 0;
    unreadPastPapers = 0;
    notifyListeners();
    try {
      await api.markNotificationsRead({'source': 'all'});
      await loadNotifications(silent: true);
      if (unread == 0) _locallyRead.clear();
    } catch (_) {}
  }

  /// Marks unread notifications whose source/type/screen/event/title match
  /// any of [sources] (e.g. results, notes) and clears related badges.
  Future<void> markSourcesRead(List<String> sources) async {
    if (sources.isEmpty) return;
    final needles = sources.map((s) => s.toLowerCase()).toList();
    final toMark = <Map<String, dynamic>>[];
    for (final n in notifications) {
      if (!_isUnread(n)) continue;
      final hay =
          '${n['event'] ?? ''} ${n['source'] ?? ''} ${n['type'] ?? ''} ${n['screen'] ?? ''} ${n['title'] ?? ''}'
              .toLowerCase();
      if (!needles.any(hay.contains)) continue;
      _locallyRead.add(_key(n));
      toMark.add(n);
    }
    if (toMark.isEmpty) {
      _recountCategories();
      notifyListeners();
      return;
    }
    final idSet = {for (final n in toMark) '${n['id']}'};
    notifications = [
      for (final n in notifications)
        if (idSet.contains('${n['id']}'))
          {...n, 'is_viewed': true, 'is_read': true}
        else
          n,
    ];
    unread = notifications.where(_isUnread).length;
    _recountCategories();
    notifyListeners();
    for (final n in toMark) {
      final id = n['id'];
      if (id == null) continue;
      try {
        await api.markNotificationsRead({
          'source': '${n['source'] ?? 'all'}',
          'id': id,
        });
      } catch (_) {}
    }
    await loadNotifications(silent: true);
  }

  Future<void> markResultsRead() => markSourcesRead(_resultSources);
  Future<void> markPackagesRead() => markSourcesRead(_packageSources);
  Future<void> markNotesRead() => markSourcesRead(_noteSources);
  Future<void> markPastPapersRead() => markSourcesRead(_paperSources);
  Future<void> markFeesRead() =>
      markSourcesRead(['fee', 'fees', 'payment', 'payments', 'ada']);
  Future<void> markAttendanceRead() =>
      markSourcesRead(['attendance', 'mahudhurio']);
  Future<void> markPermissionsRead() =>
      markSourcesRead(['permission', 'permissions']);

  Future<void> markOneRead({
    required String source,
    required dynamic id,
  }) async {
    for (final n in notifications) {
      if ('${n['id']}' == '$id') _locallyRead.add(_key(n));
    }
    notifications = [
      for (final n in notifications)
        if ('${n['id']}' == '$id')
          {...n, 'is_viewed': true, 'is_read': true}
        else
          n,
    ];
    unread = notifications.where(_isUnread).length;
    _recountCategories();
    notifyListeners();
    await api.markNotificationsRead({'source': source, 'id': id});
    await loadNotifications(silent: true);
  }

  List<Map<String, dynamic>> _asMaps(dynamic raw) {
    if (raw is! List) return const [];
    return raw.whereType<Map>().map((e) => e.cast<String, dynamic>()).toList();
  }

  void _ingestServices(dynamic raw) {
    final found = <Map<String, dynamic>>[];

    void add(
      Map<String, dynamic> m, {
      String section = '',
      String sectionTitle = '',
    }) {
      final title = '${m['title'] ?? m['label'] ?? m['name'] ?? ''}'.trim();
      final key = '${m['key'] ?? m['id'] ?? m['code'] ?? m['slug'] ?? ''}'
          .trim();
      final path =
          '${m['path'] ?? m['web_path'] ?? m['route'] ?? m['href'] ?? ''}'
              .trim();
      if (path.isEmpty && key.isEmpty) return;
      if (title.isEmpty && path.isEmpty) return;
      found.add({
        'key': key,
        'title': title.isEmpty ? key.replaceAll('_', ' ') : title,
        'subtitle': '${m['subtitle'] ?? m['description'] ?? ''}'.trim(),
        'path': path,
        'icon': '${m['icon'] ?? ''}',
        'section': '${m['section'] ?? section}',
        'section_title':
            '${m['section_title'] ?? m['section_label'] ?? sectionTitle}',
      });
    }

    void walk(dynamic v, {String section = '', String sectionTitle = ''}) {
      if (v is Map) {
        final data = v['data'];
        if (data is Map || data is List) {
          walk(data, section: section, sectionTitle: sectionTitle);
        }
        final sections = v['sections'];
        if (sections is List) {
          for (final s in sections) {
            if (s is! Map) continue;
            final sm = s.cast<String, dynamic>();
            final st =
                '${sm['title'] ?? sm['label'] ?? sm['name'] ?? sm['key'] ?? ''}';
            final sk = '${sm['key'] ?? sm['id'] ?? ''}';
            walk(
              sm['cards'] ?? sm['services'] ?? sm['items'],
              section: sk,
              sectionTitle: st,
            );
          }
        }
        for (final list in [v['services'], v['cards'], v['items'], v['menu']]) {
          if (list is List) {
            walk(list, section: section, sectionTitle: sectionTitle);
          }
        }
        final looksLikeCard =
            v.containsKey('path') ||
            v.containsKey('web_path') ||
            (v.containsKey('key') && v.containsKey('title'));
        if (looksLikeCard &&
            !v.containsKey('sections') &&
            v['services'] is! List &&
            v['cards'] is! List) {
          add(
            v.cast<String, dynamic>(),
            section: section,
            sectionTitle: sectionTitle,
          );
        }
      } else if (v is List) {
        for (final e in v) {
          walk(e, section: section, sectionTitle: sectionTitle);
        }
      }
    }

    walk(raw);
    if (found.isNotEmpty) serviceCards = found;
  }

  int? _asInt(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse('$value');
  }

  bool _truthy(dynamic v) {
    if (v == true || v == 1 || v == '1') return true;
    if (v is Map) {
      return v['enabled'] == true ||
          v['on'] == true ||
          v['value'] == true ||
          v['pocket_money'] == true;
    }
    final t = '$v'.toLowerCase();
    return t == 'true' || t == 'on' || t == 'yes';
  }

  bool _featureOn(Map<String, dynamic>? d, List<String> keys) {
    if (d == null) return false;
    bool inMap(Map m) {
      for (final k in keys) {
        if (_truthy(m[k])) return true;
      }
      final features = m['features'];
      if (features is Map) {
        for (final k in keys) {
          if (_truthy(features[k])) return true;
        }
      }
      if (features is List) {
        for (final e in features) {
          final t = '$e'.toLowerCase().replaceAll(' ', '_');
          if (t.contains('pocket')) return true;
        }
      }
      return false;
    }

    if (inMap(d)) return true;
    final school = d['school'];
    if (school is Map && inMap(Map<String, dynamic>.from(school))) return true;
    return false;
  }

  bool _payloadHasPocketMoney(dynamic data) {
    var found = false;
    void walk(dynamic v) {
      if (found || v == null) return;
      if (v is Map) {
        final blob = [
          v['key'],
          v['id'],
          v['code'],
          v['slug'],
          v['name'],
          v['title'],
          v['label'],
          v['section'],
          v['path'],
          v['web_path'],
          v['route'],
          v['href'],
        ].map((e) => '$e'.toLowerCase()).join(' ');
        if (blob.contains('pocket')) {
          found = true;
          return;
        }
        for (final e in v.values) {
          walk(e);
        }
      } else if (v is List) {
        for (final e in v) {
          walk(e);
        }
      } else {
        final t = '$v'.toLowerCase();
        if (t.contains('pocket_money') || t.contains('pocket-money')) {
          found = true;
        }
      }
    }

    walk(data);
    return found;
  }
}
