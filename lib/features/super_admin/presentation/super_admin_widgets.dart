import 'dart:convert';

import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_picker_sheet.dart';
import '../../board/presentation/board_widgets.dart';
import '../data/super_admin_api.dart';

List<Map<String, dynamic>> _mapsFrom(dynamic v) {
  if (v is List) {
    final out = <Map<String, dynamic>>[];
    for (final e in v) {
      if (e is Map) {
        out.add(Map<String, dynamic>.from(e));
      }
    }
    return out;
  }
  if (v is Map) {
    final m = Map<String, dynamic>.from(v);
    for (final key in const [
      'data',
      'items',
      'records',
      'login_logs',
      'loginLogs',
      'system_logs',
      'systemLogs',
      'logs',
      'visitors',
      'web_visitors',
      'users',
    ]) {
      if (m[key] is List) {
        final maps = _mapsFrom(m[key]);
        if (maps.isNotEmpty) return maps;
      }
      if (m[key] is Map) {
        final maps = _mapsFrom(m[key]);
        if (maps.isNotEmpty) return maps;
      }
    }
  }
  if (v is String) {
    final t = v.trim();
    if (t.startsWith('[') || t.startsWith('{')) {
      try {
        return _mapsFrom(jsonDecode(t));
      } catch (_) {}
    }
  }
  return const [];
}

bool _isPagerLinks(List<Map<String, dynamic>> maps) {
  if (maps.isEmpty) return true;
  final f = maps.first;
  return f.containsKey('url') &&
      f.containsKey('label') &&
      f.containsKey('active') &&
      !f.containsKey('username') &&
      !f.containsKey('ip_address');
}

int _listScore(String key, List<Map<String, dynamic>> maps) {
  if (maps.isEmpty || _isPagerLinks(maps)) return -1;
  const preferred = {
    'items': 40,
    'login_logs': 80,
    'loginLogs': 80,
    'system_logs': 80,
    'systemLogs': 80,
    'logs': 70,
    'requests': 50,
    'visitors': 70,
    'web_visitors': 70,
    'users': 50,
    'alerts': 50,
    'tickets': 95,
    'support_tickets': 95,
    'schools': 80,
    'records': 40,
    'data': 20,
  };
  var score = preferred[key] ?? 5;
  final f = maps.first;
  if (f.containsKey('username') ||
      f.containsKey('ip_address') ||
      f.containsKey('ip') ||
      f.containsKey('user_agent') ||
      f.containsKey('logged_at')) {
    score += 60;
  }
  if (f.containsKey('schoolID') &&
      (f.containsKey('school_name') || f.containsKey('registration_number')) &&
      !f.containsKey('subject')) {
    score += 50;
  }
  if (f.containsKey('subject') &&
      (f.containsKey('status') || f.containsKey('priority'))) {
    score += 80;
  }
  score += maps.length.clamp(0, 20);
  return score;
}

List<Map<String, dynamic>> extractSaList(Map<String, dynamic> res) {
  var best = <Map<String, dynamic>>[];
  var bestScore = -1;
  final seen = <int>{};

  void walk(dynamic node, String parentKey, int depth) {
    if (depth > 8) return;
    if (node is List) {
      final maps = _mapsFrom(node);
      final score = _listScore(parentKey, maps);
      if (score > bestScore) {
        bestScore = score;
        best = maps;
      }
      return;
    }
    if (node is! Map) return;
    final id = identityHashCode(node);
    if (!seen.add(id)) return;
    Map<String, dynamic> map;
    try {
      map = Map<String, dynamic>.from(node);
    } catch (_) {
      return;
    }
    const skip = {
      'links',
      'meta',
      'pagination',
      'summary',
      'errors',
      'message',
    };
    for (final e in map.entries) {
      if (skip.contains(e.key)) continue;
      walk(e.value, e.key, depth + 1);
    }
  }

  walk(res, 'data', 0);
  if (best.isNotEmpty) return best;
  return _mapsFrom(res['data'] ?? res['items'] ?? res['logs']);
}

List<Map<String, dynamic>> extractSaActions(Map<String, dynamic> row) =>
    asMaps(row['actions'] ?? asMap(row['data'])['actions']);

String _saActionKey(String raw) =>
    raw.toLowerCase().replaceAll('-', '_').replaceAll(' ', '_');

Map<String, dynamic> saAction(Map<String, dynamic> row, String key) {
  final want = _saActionKey(key);
  for (final a in extractSaActions(row)) {
    final k = _saActionKey(s(a['key'] ?? a['action'] ?? a['name']));
    if (k == want || k.contains(want)) return a;
  }
  return const {};
}

bool saHasAction(Map<String, dynamic> row, String key) =>
    saAction(row, key).isNotEmpty;

String saViewPath(Map<String, dynamic> row) {
  final view = saAction(row, 'view');
  return s(
    view['view_path'] ??
        view['path'] ??
        view['url'] ??
        row['view_path'] ??
        row['view_url'],
  );
}

int? saIdFromPath(String path) {
  final m = RegExp(r'(\d+)(?:/view)?/?$').firstMatch(path.trim());
  return m == null ? null : int.tryParse(m.group(1)!);
}

Map<String, dynamic> extractSaMeta(Map<String, dynamic> res) {
  final data = asMap(res['data'] ?? res);
  final nested = asMap(
    data['login_logs'] ??
        data['system_logs'] ??
        data['logs'] ??
        data['items'] ??
        data['visitors'],
  );
  if (nested['current_page'] != null || nested['last_page'] != null) {
    return nested;
  }
  return asMap(
    nested['meta'] ??
        nested['pagination'] ??
        data['meta'] ??
        data['pagination'] ??
        res['meta'],
  );
}

Map<String, dynamic> extractSaData(Map<String, dynamic> res) =>
    asMap(res['data'] ?? res);

int? saId(Map<String, dynamic> row) => asInt(
      row['id'] ??
          row['request_id'] ??
          row['log_id'] ??
          row['login_id'] ??
          row['alert_id'],
    );

Future<List<Map<String, dynamic>>> loadAllSaPages(
  Future<Map<String, dynamic>> Function(int page) fetch,
) async {
  final all = <Map<String, dynamic>>[];
  var page = 1;
  while (true) {
    final res = await fetch(page);
    final chunk = extractSaList(res);
    all.addAll(chunk);
    final meta = extractSaMeta(res);
    final last = asInt(meta['last_page'] ?? meta['lastPage']);
    final current =
        asInt(meta['current_page'] ?? meta['currentPage']) ?? page;
    if (chunk.isEmpty) break;
    if (last == null) {
      if (chunk.length < 20) break;
    } else if (current >= last) {
      break;
    }
    page += 1;
    if (page > 50) break;
  }
  return all;
}

Widget saTable(BuildContext context, String heading, List<(String, String)> rows) {
  final visible = [for (final r in rows) if (r.$2.trim().isNotEmpty) r];
  if (visible.isEmpty) return const SizedBox.shrink();
  final palette = context.palette;
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        heading.toUpperCase(),
        style: TextStyle(
          fontFamily: 'Century Gothic',
          fontWeight: FontWeight.w700,
          fontSize: 12,
          letterSpacing: 0.4,
          color: palette.muted,
        ),
      ),
      const SizedBox(height: 8),
      Material(
        color: palette.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: palette.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            for (var i = 0; i < visible.length; i++)
              saKv(
                context,
                visible[i].$1,
                visible[i].$2,
                last: i == visible.length - 1,
              ),
          ],
        ),
      ),
    ],
  );
}

Widget saKv(
  BuildContext context,
  String label,
  String value, {
  bool last = false,
  Color? valueColor,
}) {
  final palette = context.palette;
  return Container(
    decoration: BoxDecoration(
      border: last
          ? null
          : Border(bottom: BorderSide(color: palette.border, width: 0.8)),
    ),
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 118,
          child: Text(
            label,
            style: TextStyle(
              fontFamily: 'Century Gothic',
              fontWeight: FontWeight.w700,
              fontSize: 12.5,
              color: palette.muted,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: TextStyle(
              fontFamily: 'Century Gothic',
              fontWeight: FontWeight.w700,
              fontSize: 13.5,
              color: valueColor ?? palette.text,
              height: 1.35,
            ),
          ),
        ),
      ],
    ),
  );
}

Widget saStatusDateRow(
  BuildContext context, {
  required String status,
  required Color color,
  required String date,
  IconData icon = Icons.check_circle_rounded,
}) {
  final palette = context.palette;
  return Row(
    children: [
      Icon(icon, size: 15, color: color),
      const SizedBox(width: 5),
      Text(
        status,
        style: TextStyle(
          fontFamily: 'Century Gothic',
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
      if (date.isNotEmpty) ...[
        const Spacer(),
        Flexible(
          child: Text(
            date,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.right,
            style: TextStyle(
              fontFamily: 'Century Gothic',
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: palette.muted,
            ),
          ),
        ),
      ],
    ],
  );
}

Future<String?> showSaActionGrid({
  required BuildContext context,
  required String title,
  required List<AppPickerOption> options,
}) {
  return showModalBottomSheet<String>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      final palette = AppPalette.of(ctx);
      return Material(
        color: palette.sheet,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: palette.divider,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    title,
                    style: TextStyle(
                      fontFamily: 'Century Gothic',
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: palette.text,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                GridView.count(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  crossAxisCount: 3,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 1.05,
                  children: [
                    for (final o in options)
                      Material(
                        color: palette.page,
                        borderRadius: BorderRadius.circular(16),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () => Navigator.pop(ctx, o.id),
                          child: Padding(
                            padding: const EdgeInsets.all(8),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Container(
                                  width: 44,
                                  height: 44,
                                  decoration: BoxDecoration(
                                    color: (o.iconColor ?? AppColors.primary)
                                        .withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Icon(
                                    o.icon ?? Icons.more_horiz_rounded,
                                    color: o.iconColor ?? AppColors.primary,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  o.label,
                                  textAlign: TextAlign.center,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontFamily: 'Century Gothic',
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: palette.text,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

Widget saHeaderIcon({
  required IconData icon,
  required String tooltip,
  required VoidCallback onPressed,
  bool active = false,
}) {
  return IconButton(
    tooltip: tooltip,
    onPressed: onPressed,
    icon: Stack(
      clipBehavior: Clip.none,
      children: [
        Icon(icon, color: Colors.white),
        if (active)
          const Positioned(
            right: -1,
            top: -1,
            child: CircleAvatar(
              radius: 4,
              backgroundColor: Color(0xFFFFCC80),
            ),
          ),
      ],
    ),
  );
}

Color saStatusColor(String raw) {
  final s = raw.toLowerCase().replaceAll('-', '_').replaceAll(' ', '_');
  if (s.contains('in_progress') || s == 'progress' || s == 'info') {
    return const Color(0xFF1565C0);
  }
  if (s.contains('waiting')) return const Color(0xFFEF6C00);
  if (s.contains('resolved')) return AppColors.success;
  if (s.contains('closed')) return const Color(0xFF607D8B);
  if (s == 'open' || s.contains('opened')) return const Color(0xFF00897B);
  if (s.contains('urgent')) return AppColors.error;
  if (s.contains('high')) return const Color(0xFFE65100);
  if (s.contains('medium') || s.contains('normal')) {
    return const Color(0xFF1565C0);
  }
  if (s.contains('low')) return const Color(0xFF00897B);
  if (s.contains('pending') || s.contains('unread') || s.contains('new')) {
    return AppColors.primary;
  }
  if (s.contains('ready') ||
      s.contains('success') ||
      s.contains('read') ||
      s.contains('live')) {
    return AppColors.success;
  }
  if (s.contains('reject') || s.contains('danger') || s.contains('block')) {
    return const Color(0xFFC62828);
  }
  if (s.contains('warn')) return AppColors.warning;
  if (s.contains('inactive') || s.contains('off')) {
    return const Color(0xFF607D8B);
  }
  if (s.contains('active') || s.contains('demo')) {
    return AppColors.primary;
  }
  return AppColors.textHint;
}

IconData saTicketStatusIcon(String raw) {
  final s = raw.toLowerCase().replaceAll('-', '_').replaceAll(' ', '_');
  if (s.contains('in_progress') || s.contains('progress')) {
    return Icons.autorenew_rounded;
  }
  if (s.contains('waiting')) return Icons.schedule_rounded;
  if (s.contains('resolved')) return Icons.check_circle_rounded;
  if (s.contains('closed')) return Icons.lock_rounded;
  return Icons.fiber_manual_record_rounded;
}

typedef SaPageFetch = Future<Map<String, dynamic>> Function(int page);

extension SuperAdminApiPages on SuperAdminApi {}
