import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_picker_sheet.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import '../../../core/widgets/app_sheet_field.dart';
import '../../../core/widgets/skeleton.dart';
import '../../board/presentation/board_widgets.dart';
import '../data/transport_api.dart';
import 'transport_widgets.dart';

/// Transport Students & Passes — `GET/POST /transport/students` + pass issue /
/// activate / revoke actions.
class TransportStudentsScreen extends StatefulWidget {
  final bool embedded;
  final VoidCallback? onBack;
  final VoidCallback? onChanged;

  const TransportStudentsScreen({
    super.key,
    this.embedded = false,
    this.onBack,
    this.onChanged,
  });

  @override
  State<TransportStudentsScreen> createState() =>
      TransportStudentsScreenState();
}

class TransportStudentsScreenState extends State<TransportStudentsScreen> {
  List<Map<String, dynamic>> _students = const [];
  List<Map<String, dynamic>> _routes = const [];
  bool _loading = true;
  String? _error;

  /// 0 = All, 1 = Active, 2 = Revoked / Pending
  int _filter = 0;
  int? _routeId;
  String? _routeName;
  bool _showSearch = false;
  String _query = '';
  final _searchCtrl = TextEditingController();

  Future<void> reload() => _load(soft: true);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load({bool soft = false}) async {
    if (!soft || _students.isEmpty) setState(() => _loading = true);
    try {
      final api = context.read<TransportApi>();
      final passFilter = switch (_filter) {
        1 => 'active',
        2 => 'revoked',
        _ => null,
      };
      final res = await api.students(
        routeId: _routeId,
        passStatus: passFilter,
      );
      if (!mounted) return;
      if (res['success'] == false) {
        throw FormError(
          s(res['message']).isEmpty ? s(res['error']) : s(res['message']),
        );
      }
      final data = asMap(res['data'] ?? res);
      final list = asMaps(data['students'] ?? data['items'] ?? res['data']);
      var routes = asMaps(data['routes']);
      if (routes.isEmpty && _routes.isEmpty) {
        try {
          final dash = await api.dashboard();
          routes = asMaps(asMap(dash['data'] ?? dash)['routes']);
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() {
        _students = list;
        if (routes.isNotEmpty) _routes = routes;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e is FormError ? e.message : friendlyError(e);
      });
    }
  }

  Future<void> _pickRoute() async {
    final l = context.read<LocaleProvider>();
    if (_routes.isEmpty) return;
    final p = await showAppPickerSheet(
      context: context,
      title: l.t('Chuja kwa Njia', 'Filter by Route'),
      options: [
        AppPickerOption(id: '', label: l.t('Njia Zote', 'All Routes')),
        for (final r in _routes)
          AppPickerOption(
            id: '${transportInt(r['routeID'] ?? r['id']) ?? ''}',
            label: routeLabel(r),
            icon: Icons.alt_route_rounded,
          ),
      ],
    );
    if (p == null || !mounted) return;
    setState(() {
      _routeId = p.id.isEmpty ? null : int.tryParse(p.id);
      _routeName = p.id.isEmpty ? null : p.label;
    });
    await _load(soft: true);
  }

  Future<void> _passAction(int regId, String action) async {
    final l = context.read<LocaleProvider>();
    final api = context.read<TransportApi>();
    try {
      final res = switch (action) {
        'issue' => await api.issuePass(regId),
        'activate' => await api.activatePass(regId),
        _ => await api.revokePass(regId),
      };
      if (!mounted) return;
      if (res['success'] == false) {
        throw FormError(
          s(res['message']).isEmpty ? s(res['error']) : s(res['message']),
        );
      }
      showAppToast(
        context,
        s(res['message']).isEmpty
            ? l.t('Imefanikiwa', 'Updated successfully')
            : s(res['message']),
      );
      await _load(soft: true);
      widget.onChanged?.call();
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, friendlyError(e), error: true);
    }
  }

  void _openStudentDetail(Map<String, dynamic> st) {
    final l = context.read<LocaleProvider>();
    final regId = transportInt(st['id'] ?? st['transport_student_id']);
    final name = s(st['student_name'] ?? st['full_name'] ?? st['name']);
    final cls = s(st['class_name'] ?? st['class_label'] ?? st['class']);
    final route = s(st['route_name'] ?? asMap(st['route'])['name']);
    final pickup = s(
      st['pickup_point_name'] ?? asMap(st['pickup_point'])['name'],
    );
    final passStatus = s(
      st['pass_status'] ?? asMap(st['pass'])['status'] ?? st['status'],
    );
    final passCode = s(
      st['pass_code'] ?? asMap(st['pass'])['code'] ?? st['qr_code'],
    );
    final statusLower = passStatus.toLowerCase();
    final hasPass = passCode.isNotEmpty || statusLower.isNotEmpty;
    final isActive = statusLower == 'active';

    showTransportDetailSheet(
      context,
      sheetTitle: l.t('Maelezo ya Mwanafunzi', 'Student Pass Details'),
      heading: name.isEmpty ? '—' : name,
      rows: [
        (l.t('Darasa', 'Class'), cls, null),
        (l.t('Njia', 'Route'), route, null),
        (l.t('Kituo', 'Pickup point'), pickup, null),
        (
          l.t('Hali ya Pass', 'Pass status'),
          passStatus.isEmpty ? l.t('Haina pass', 'No pass') : passStatus,
          transportStatusColor(passStatus),
        ),
        (l.t('Msimbo wa Pass', 'Pass code'), passCode, transportBlue),
      ],
      actions: [
        if (regId != null)
          Row(
            children: [
              if (!hasPass || statusLower == 'none' || statusLower == 'pending')
                Expanded(
                  child: SizedBox(
                    height: 46,
                    child: FilledButton(
                      onPressed: () {
                        Navigator.pop(context);
                        _passAction(regId, 'issue');
                      },
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text(
                        l.t('Toa Pass', 'Issue Pass'),
                        style: const TextStyle(
                          fontFamily: 'Century Gothic',
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ),
              if (hasPass && !isActive) ...[
                if (!hasPass || statusLower == 'none' || statusLower == 'pending')
                  const SizedBox(width: 10),
                Expanded(
                  child: SizedBox(
                    height: 46,
                    child: FilledButton(
                      onPressed: () {
                        Navigator.pop(context);
                        _passAction(regId, 'activate');
                      },
                      style: FilledButton.styleFrom(
                        backgroundColor: transportGreen,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text(
                        l.t('Washa Pass', 'Activate Pass'),
                        style: const TextStyle(
                          fontFamily: 'Century Gothic',
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
              if (isActive)
                Expanded(
                  child: SizedBox(
                    height: 46,
                    child: OutlinedButton(
                      onPressed: () {
                        Navigator.pop(context);
                        _passAction(regId, 'revoke');
                      },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: transportRed,
                        side: const BorderSide(color: transportRed),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text(
                        l.t('Sitisha Pass', 'Revoke Pass'),
                        style: const TextStyle(
                          fontFamily: 'Century Gothic',
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
      ],
    );
  }

  Future<void> _openRegisterSheet() async {
    final l = context.read<LocaleProvider>();
    final api = context.read<TransportApi>();

    if (_routes.isEmpty) {
      try {
        final dash = await api.dashboard();
        _routes = asMaps(asMap(dash['data'] ?? dash)['routes']);
      } catch (_) {}
    }
    if (!mounted) return;

    int? selectedStudentId;
    String? selectedStudentName;
    Map<String, dynamic>? selectedRoute;
    int? pickupId;
    String? pickupName;
    final studentIdCtrl = TextEditingController();
    var lastSearch = <Map<String, dynamic>>[];

    final msg = await showFormSheet(
      context: context,
      title: l.t('Sajili Mwanafunzi', 'Register Transport Student'),
      submitLabel: l.t('Sajili', 'Register'),
      fields: (ctx, set) {
        final pickups = asMaps(selectedRoute?['pickup_points']);
        return [
          AppSheetField(
            label: '${l.t('Tafuta Mwanafunzi', 'Find Student')} *',
            value: selectedStudentName,
            placeholder: l.t('Andika jina la mwanafunzi…', 'Search student name…'),
            icon: Icons.person_search_rounded,
            onTap: () async {
              final p = await showAsyncSearchPickerSheet(
                context: ctx,
                title: l.t('Tafuta Mwanafunzi', 'Search Student'),
                searchHint: l.t('Jina la mwanafunzi', 'Student name'),
                emptyHint: l.t(
                  'Andika angalau herufi 2',
                  'Type at least 2 characters',
                ),
                minChars: 2,
                onSearch: (q) async {
                  final res = await api.searchStudents(q);
                  final d = asMap(res['data'] ?? res);
                  lastSearch = asMaps(
                    d['students'] ?? d['items'] ?? res['data'],
                  );
                  return [
                    for (var i = 0; i < lastSearch.length; i++)
                      AppPickerOption(
                        id: '$i',
                        label: s(
                          lastSearch[i]['student_name'] ??
                              lastSearch[i]['full_name'] ??
                              lastSearch[i]['name'],
                        ),
                        subtitle: s(
                          lastSearch[i]['class_name'] ??
                              lastSearch[i]['admission_number'],
                        ),
                        icon: Icons.person_outline_rounded,
                      ),
                  ];
                },
              );
              if (p == null) return;
              final i = int.tryParse(p.id) ?? -1;
              if (i < 0 || i >= lastSearch.length) return;
              set(() {
                selectedStudentName = p.label;
                selectedStudentId = transportInt(
                  lastSearch[i]['studentID'] ??
                      lastSearch[i]['student_id'] ??
                      lastSearch[i]['id'],
                );
              });
            },
          ),
          if (selectedStudentId == null)
            BoardTextField(
              label: l.t('Au weka ID ya Mwanafunzi', 'Or enter Student ID'),
              controller: studentIdCtrl,
              keyboardType: TextInputType.number,
            ),
          AppSheetField(
            label: '${l.t('Njia', 'Route')} *',
            value: selectedRoute == null ? null : routeLabel(selectedRoute!),
            placeholder: l.t('Chagua njia', 'Select route'),
            icon: Icons.alt_route_rounded,
            onTap: () async {
              if (_routes.isEmpty) return;
              final p = await showAppPickerSheet(
                context: ctx,
                title: l.t('Chagua Njia', 'Select Route'),
                options: [
                  for (var i = 0; i < _routes.length; i++)
                    AppPickerOption(
                      id: '$i',
                      label: routeLabel(_routes[i]),
                      icon: Icons.alt_route_rounded,
                    ),
                ],
              );
              if (p == null) return;
              final idx = int.tryParse(p.id) ?? -1;
              if (idx < 0 || idx >= _routes.length) return;
              set(() {
                selectedRoute = _routes[idx];
                pickupId = null;
                pickupName = null;
              });
            },
          ),
          if (pickups.isNotEmpty)
            AppSheetField(
              label: l.t('Kituo cha Kuchukulia', 'Pickup Point'),
              value: pickupName,
              placeholder: l.t('Chagua kituo', 'Select pickup point'),
              icon: Icons.place_outlined,
              onTap: () async {
                final p = await showAppPickerSheet(
                  context: ctx,
                  title: l.t('Chagua Kituo', 'Select Pickup Point'),
                  options: [
                    for (final pp in pickups)
                      AppPickerOption(
                        id: '${transportInt(pp['pickup_point_id'] ?? pp['id']) ?? ''}',
                        label: s(pp['name'] ?? pp['pickup_point_name']),
                        icon: Icons.place_outlined,
                      ),
                  ],
                );
                if (p == null) return;
                set(() {
                  pickupId = int.tryParse(p.id);
                  pickupName = p.label;
                });
              },
            ),
        ];
      },
      onSubmit: () async {
        final sid =
            selectedStudentId ?? int.tryParse(studentIdCtrl.text.trim());
        final rid = transportInt(
          selectedRoute?['routeID'] ?? selectedRoute?['id'],
        );
        if (sid == null) {
          throw FormError(l.t('Chagua mwanafunzi', 'Please select a student'));
        }
        if (rid == null) {
          throw FormError(l.t('Chagua njia', 'Please select a route'));
        }
        final res = await api.registerStudent({
          'studentID': sid,
          'student_id': sid,
          'route_id': rid,
          'transport_route_id': rid,
          'pickup_point_id': ?pickupId,
        });
        if (res['success'] == false) {
          throw FormError(
            s(res['message']).isEmpty ? s(res['error']) : s(res['message']),
          );
        }
        return s(res['message']).isEmpty
            ? l.t('Mwanafunzi amesajiliwa', 'Student registered')
            : s(res['message']);
      },
    );

    WidgetsBinding.instance.addPostFrameCallback((_) => studentIdCtrl.dispose());
    if (msg != null && mounted) {
      showAppToast(context, msg);
      await _load(soft: true);
      widget.onChanged?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;

    final filtered = _query.trim().isEmpty
        ? _students
        : _students.where((st) {
            final q = _query.trim().toLowerCase();
            final hay = [
              s(st['student_name'] ?? st['full_name'] ?? st['name']),
              s(st['route_name'] ?? asMap(st['route'])['name']),
              s(st['pass_code'] ?? asMap(st['pass'])['code']),
            ].join(' ').toLowerCase();
            return hay.contains(q);
          }).toList();

    final tabs = [
      (0, l.t('Wote', 'All')),
      (1, l.t('Hai', 'Active')),
      (2, l.t('Zilizositishwa', 'Revoked')),
    ];

    return AppScreenScaffold(
      title: l.t('Wanafunzi & Pass', 'Students & Passes'),
      subtitle: _routeName,
      showBack: !widget.embedded || widget.onBack != null,
      onBack: widget.onBack,
      actions: [
        IconButton(
          tooltip: l.t('Tafuta', 'Search'),
          onPressed: () {
            setState(() {
              _showSearch = !_showSearch;
              if (!_showSearch) {
                _query = '';
                _searchCtrl.clear();
              }
            });
          },
          icon: Icon(
            _showSearch ? Icons.close_rounded : Icons.search_rounded,
            color: Colors.white,
          ),
        ),
        if (_routes.isNotEmpty)
          IconButton(
            tooltip: l.t('Njia', 'Route'),
            onPressed: _pickRoute,
            icon: const Icon(Icons.alt_route_rounded, color: Colors.white),
          ),
        IconButton(
          tooltip: l.t('Sajili', 'Register'),
          onPressed: _openRegisterSheet,
          icon: const Icon(Icons.person_add_alt_1_rounded, color: Colors.white),
        ),
      ],
      body: ColoredBox(
        color: palette.page,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: palette.chip,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    for (final t in tabs)
                      Expanded(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () {
                            if (_filter == t.$1) return;
                            setState(() => _filter = t.$1);
                            _load(soft: true);
                          },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 160),
                            padding: const EdgeInsets.symmetric(vertical: 9),
                            decoration: BoxDecoration(
                              color: _filter == t.$1
                                  ? palette.card
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(10),
                              boxShadow: _filter == t.$1
                                  ? const [
                                      BoxShadow(
                                        color: Color(0x14000000),
                                        blurRadius: 3,
                                        offset: Offset(0, 1),
                                      ),
                                    ]
                                  : null,
                            ),
                            child: Text(
                              t.$2,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontFamily: 'Century Gothic',
                                fontWeight: FontWeight.w800,
                                fontSize: 12,
                                color: _filter == t.$1
                                    ? AppColors.primary
                                    : palette.muted,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (_showSearch)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: TextField(
                  controller: _searchCtrl,
                  autofocus: true,
                  onChanged: (v) => setState(() => _query = v),
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 14,
                    color: palette.text,
                  ),
                  decoration: InputDecoration(
                    hintText: l.t('Tafuta jina au pass…', 'Search student or pass…'),
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    filled: true,
                    fillColor: palette.card,
                    contentPadding: const EdgeInsets.symmetric(vertical: 10),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: palette.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: palette.border),
                    ),
                  ),
                ),
              ),
            Expanded(
              child: _loading && _students.isEmpty
                  ? const SkeletonList()
                  : _error != null && _students.isEmpty
                  ? AppEmptyState(
                      title: _error!,
                      actionLabel: l.t('Jaribu tena', 'Try again'),
                      onAction: _load,
                    )
                  : filtered.isEmpty
                  ? RefreshIndicator(
                      color: AppColors.primary,
                      onRefresh: () => _load(soft: true),
                      child: ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(16, 28, 16, 110),
                        children: [
                          AppEmptyState(
                            title: l.t(
                              'Hakuna wanafunzi wa usafiri',
                              'No transport students',
                            ),
                            actionLabel: l.t('Sajili Mwanafunzi', 'Register'),
                            onAction: _openRegisterSheet,
                          ),
                        ],
                      ),
                    )
                  : RefreshIndicator(
                      color: AppColors.primary,
                      onRefresh: () => _load(soft: true),
                      child: ListView.builder(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: EdgeInsets.fromLTRB(
                          16,
                          4,
                          16,
                          widget.embedded ? 110 : 28,
                        ),
                        itemCount: filtered.length,
                        itemBuilder: (_, i) {
                          final st = filtered[i];
                          final name = s(
                            st['student_name'] ?? st['full_name'] ?? st['name'],
                          );
                          final route = s(
                            st['route_name'] ?? asMap(st['route'])['name'],
                          );
                          final pickup = s(
                            st['pickup_point_name'] ??
                                asMap(st['pickup_point'])['name'],
                          );
                          final passStatus = s(
                            st['pass_status'] ??
                                asMap(st['pass'])['status'] ??
                                st['status'],
                          );
                          final tone = transportStatusColor(passStatus);
                          final sub = [
                            if (route.isNotEmpty) route,
                            if (pickup.isNotEmpty) pickup,
                          ].join(' · ');

                          return TransportListCard(
                            leadingIcon: Icons.badge_outlined,
                            leadingColor: AppColors.primary,
                            title: name,
                            subtitle: sub,
                            statusText: passStatus.isEmpty
                                ? l.t('Haina pass', 'No pass')
                                : passStatus,
                            statusColor: tone,
                            statusIcon: transportStatusIcon(passStatus),
                            onTap: () => _openStudentDetail(st),
                          );
                        },
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
