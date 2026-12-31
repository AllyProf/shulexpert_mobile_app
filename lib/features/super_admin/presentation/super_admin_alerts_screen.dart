import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../../core/api/api_config.dart';
import '../../../core/api/api_exception.dart';
import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_network_image.dart';
import '../../../core/widgets/app_picker_sheet.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import '../../../core/widgets/app_sheet_field.dart';
import '../../../core/widgets/image_adjust_page.dart';
import '../../../core/widgets/skeleton.dart';
import '../../board/presentation/board_widgets.dart';
import '../data/super_admin_api.dart';
import 'super_admin_widgets.dart';

class SuperAdminAlertsScreen extends StatefulWidget {
  final int? initialSchoolId;
  final int? highlightAlertId;
  final String? initialUserType;
  const SuperAdminAlertsScreen({
    super.key,
    this.initialSchoolId,
    this.highlightAlertId,
    this.initialUserType,
  });

  @override
  State<SuperAdminAlertsScreen> createState() => _SuperAdminAlertsScreenState();
}

class _SuperAdminAlertsScreenState extends State<SuperAdminAlertsScreen> {
  List<Map<String, dynamic>> _schools = [];
  List<AppPickerOption> _institutions = [];
  String _visibleLabel = 'Visible — show this alert';
  int? _schoolId;
  String _schoolLabel = '';
  String _userType = 'All';
  List<Map<String, dynamic>> _alerts = [];
  List<AppPickerOption> _roles = [];
  List<AppPickerOption> _userTypes = const [];
  List<String> _alertTypes = const ['info', 'warning', 'success', 'danger'];
  Map<String, dynamic> _webBannerSpec = const {
    'width': 1920,
    'height': 720,
    'max_kb': 4096,
    'aspect_ratio': '8:3',
    'field': 'banner_image',
  };
  Map<String, dynamic> _mobileBannerSpec = const {
    'width': 1200,
    'height': 400,
    'max_kb': 4096,
    'aspect_ratio': '3:1',
    'field': 'mobile_banner_image',
  };
  bool _loading = true;
  bool _loadingList = false;
  String? _error;

  static const _fallbackTypes = [
    'All',
    'Admin',
    'Teacher',
    'Staff',
    'parent',
  ];

  int _specInt(Map<String, dynamic> spec, String key, int fallback) =>
      asInt(spec[key]) ?? fallback;

  double _specRatio(Map<String, dynamic> spec) {
    final raw = s(spec['aspect_ratio']);
    final parts = raw.split(':');
    if (parts.length == 2) {
      final a = double.tryParse(parts[0]);
      final b = double.tryParse(parts[1]);
      if (a != null && b != null && b != 0) return a / b;
    }
    final w = _specInt(spec, 'width', 1200);
    final h = _specInt(spec, 'height', 400);
    return h == 0 ? 3 : w / h;
  }

  String _typeLabel(String id) {
    if (id == 'parent') return 'Parent';
    if (id == 'info') return 'Info';
    if (id == 'warning') return 'Warning';
    if (id == 'success') return 'Success';
    if (id == 'danger') return 'Danger';
    return id;
  }

  dynamic _unwrapChoiceList(dynamic raw) {
    if (raw is Map) {
      final m = Map<String, dynamic>.from(raw);
      for (final key in const [
        'options',
        'items',
        'choices',
        'schools',
        'values',
        'data',
      ]) {
        if (m[key] is List) return m[key];
      }
    }
    return raw;
  }

  List<AppPickerOption> _parseOptions(dynamic raw) {
    final source = _unwrapChoiceList(raw);
    if (source is List) {
      return [
        for (final e in source)
          if (e is Map)
            AppPickerOption(
              id: s(
                e['value'] ??
                    e['id'] ??
                    e['schoolID'] ??
                    e['user_type'] ??
                    e['key'],
              ),
              label: s(
                e['label'] ??
                    e['school_name'] ??
                    e['name'] ??
                    e['value'] ??
                    e['id'],
              ),
            )
          else if ('$e'.trim().isNotEmpty)
            AppPickerOption(id: '$e', label: _typeLabel('$e')),
      ].where((e) => e.id.isNotEmpty).toList();
    }
    if (source is Map) {
      final m = Map<String, dynamic>.from(source);
      if (m.containsKey('field') ||
          m.containsKey('placeholder') ||
          m.containsKey('type')) {
        return const [];
      }
      return [
        for (final e in m.entries)
          AppPickerOption(id: '${e.key}', label: '${e.value}'),
      ].where((e) => e.id.isNotEmpty && e.id != '0').toList();
    }
    return const [];
  }

  AppPickerOption? _institutionChoice(dynamic raw, String allLabel) {
    if (raw is! Map) return null;
    final e = Map<String, dynamic>.from(raw);
    final sid = asInt(
      e['schoolID'] ?? e['school_id'] ?? e['id'] ?? e['value'],
    );
    final key = s(e['key']);
    final label = s(
      e['label'] ??
          e['school_name'] ??
          e['name'] ??
          e['institution_name'] ??
          e['institution'],
    );
    final isAll = _flagTrue(e['all_schools']) ||
        _isAllInstitution(key) ||
        _isAllInstitution(s(e['value']));
    if (isAll && (sid == null || sid <= 0)) {
      return AppPickerOption(
        id: 'all',
        label: label.isEmpty ? allLabel : label,
      );
    }
    if (sid == null || sid <= 0) return null;
    return AppPickerOption(
      id: '$sid',
      label: label.isEmpty ? 'School $sid' : label,
    );
  }

  List<AppPickerOption> _choicesFrom(dynamic raw, String allLabel) {
    final source = _unwrapChoiceList(raw);
    if (source is! List) return const [];
    final out = <AppPickerOption>[];
    final seen = <String>{};
    for (final e in source) {
      final o = _institutionChoice(e, allLabel);
      if (o == null || o.label.isEmpty || o.label.startsWith('{')) continue;
      if (!seen.add(o.id)) continue;
      out.add(o);
    }
    return out;
  }

  List<AppPickerOption> _institutionOptions(
    dynamic raw, {
    required String allLabel,
  }) {
    final seen = <String>{'all'};
    final out = <AppPickerOption>[
      AppPickerOption(id: 'all', label: allLabel),
    ];
    void add(AppPickerOption? o) {
      if (o == null || o.id == 'all' || o.id.isEmpty) return;
      if (o.label.isEmpty || o.label.startsWith('{')) return;
      if (!seen.add(o.id)) return;
      out.add(o);
    }

    for (final o in _choicesFrom(raw, allLabel)) {
      add(o);
    }
    for (final sc in _schools) {
      add(_institutionChoice(sc, allLabel));
    }
    final named = out.where((e) => e.id != 'all').toList()
      ..sort((a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()));
    return [
      AppPickerOption(id: 'all', label: allLabel),
      ...named,
    ];
  }

  bool _isAllInstitution(String id) {
    final v = id.trim().toLowerCase().replaceAll('_', ' ');
    return v == 'all' ||
        v == '0' ||
        v == 'all schools' ||
        v == 'all institutions' ||
        v == 'all school' ||
        v == 'all institution';
  }

  Set<String> _excludeIdsFrom(Map<String, dynamic> row) {
    final raw = row['exclude_school_ids'] ??
        row['excluded_school_ids'] ??
        row['except_school_ids'] ??
        row['except_schools'];
    final out = <String>{};
    if (raw is List) {
      for (final e in raw) {
        if (e is Map) {
          final id = asInt(e['schoolID'] ?? e['id'] ?? e['value']);
          if (id != null && id > 0) out.add('$id');
        } else {
          final id = asInt(e) ?? int.tryParse('$e');
          if (id != null && id > 0) out.add('$id');
        }
      }
    }
    return out;
  }

  bool _flagTrue(dynamic v) => v == true || v == 1 || v == '1';

  bool _flagFalse(dynamic v) => v == false || v == 0 || v == '0';

  List<AppPickerOption> _rolesFrom(
    Map<String, dynamic> optRes,
    String userType,
  ) {
    final opt = extractSaData(optRes);
    if (userType == 'Staff') {
      return _parseOptions(
        optRes['professions'] ?? opt['professions'],
      );
    }
    if (userType == 'Teacher') {
      return _parseOptions(optRes['roles'] ?? opt['roles']);
    }
    return const [];
  }

  List<Map<String, dynamic>> _alertsFrom(Map<String, dynamic> res) {
    if (res['data'] is List) return asMaps(res['data']);
    final data = extractSaData(res);
    for (final key in const ['alerts', 'system_alerts', 'items', 'data']) {
      final rows = asMaps(data[key] ?? res[key]);
      if (rows.isNotEmpty) return rows;
    }
    return extractSaList(res);
  }

  String _absUrl(String raw) {
    if (raw.isEmpty) return '';
    if (raw.startsWith('http://') || raw.startsWith('https://')) return raw;
    final path = raw.startsWith('/') ? raw : '/$raw';
    return '${ApiConfig.serverRoot}$path';
  }

  bool _hasMobileBanner(Map<String, dynamic> row) {
    if (row['has_mobile_banner'] == false) return false;
    return s(row['mobile_banner_url']).isNotEmpty;
  }

  bool _hasWebBanner(Map<String, dynamic> row) {
    if (row['has_banner'] == false) return false;
    return s(row['banner_url']).isNotEmpty;
  }

  Color? _hexColor(dynamic raw) {
    var h = s(raw).replaceAll('#', '');
    if (h.length == 6) h = 'FF$h';
    if (h.length != 8) return null;
    return Color(int.parse(h, radix: 16));
  }

  @override
  void initState() {
    super.initState();
    final initialType = s(widget.initialUserType);
    if (initialType.isNotEmpty) _userType = initialType;
    WidgetsBinding.instance.addPostFrameCallback((_) => _bootstrap());
  }

  Future<void> _bootstrap() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final api = context.read<SuperAdminApi>();
      final l = context.read<LocaleProvider>();
      final allLabel = l.t('Taasisi zote', 'All institutions');
      final res = await api.alertsBootstrap();
      if (!mounted) return;
      final data = extractSaData(res);
      _schools = asMaps(data['schools'] ?? res['schools']);
      final form = asMap(data['form'] ?? res['form']);
      if (_schools.isEmpty) {
        _schools = [
          for (final e in asMaps(_unwrapChoiceList(form['institution'])))
            if (!_flagTrue(e['all_schools']) &&
                asInt(e['schoolID'] ?? e['id']) != null)
              e,
        ];
      }
      try {
        final schoolRes = await api.schools(page: 1, perPage: 200);
        if (!mounted) return;
        final extra = extractSaList(schoolRes);
        if (extra.isNotEmpty) {
          final byId = <int, Map<String, dynamic>>{
            for (final sc in _schools)
              if (asInt(sc['schoolID'] ?? sc['id']) != null)
                asInt(sc['schoolID'] ?? sc['id'])!: sc,
          };
          for (final sc in extra) {
            final id = asInt(sc['schoolID'] ?? sc['id']);
            if (id != null) byId[id] = sc;
          }
          _schools = byId.values.toList();
        }
      } catch (_) {}
      _institutions = _institutionOptions(
        form['institution'],
        allLabel: allLabel,
      );
      final visible = asMap(form['visible']);
      final visibleLabel = s(visible['label']);
      if (visibleLabel.isNotEmpty) _visibleLabel = visibleLabel;
      final types = _parseOptions(
        data['user_types'] ??
            data['types'] ??
            res['user_types'] ??
            res['types'],
      );
      _userTypes = types.isNotEmpty
          ? types
          : [
              for (final t in _fallbackTypes)
                AppPickerOption(id: t, label: _typeLabel(t)),
            ];
      final alertTypes = [
        for (final t in asMaps(data['alert_types']).isNotEmpty
            ? asMaps(data['alert_types'])
            : const <Map<String, dynamic>>[])
          s(t['value'] ?? t['id']),
      ].where((e) => e.isNotEmpty).toList();
      if (alertTypes.isEmpty && data['alert_types'] is List) {
        for (final e in data['alert_types'] as List) {
          if ('$e'.trim().isNotEmpty) alertTypes.add('$e'.trim());
        }
      }
      if (alertTypes.isNotEmpty) _alertTypes = alertTypes;
      final banner = asMap(data['banner'] ?? res['banner']);
      final web = asMap(banner['web']);
      final mobile = asMap(banner['mobile']);
      if (web.isNotEmpty) _webBannerSpec = web;
      if (mobile.isNotEmpty) {
        _mobileBannerSpec = mobile;
      } else if (banner.isNotEmpty && web.isEmpty) {
        _webBannerSpec = banner;
        _mobileBannerSpec = banner;
      }
      if (!_userTypes.any((e) => e.id == _userType)) {
        _userType = _userTypes.first.id;
      }
      final wanted = widget.initialSchoolId;
      if (wanted != null) {
        for (final sc in _schools) {
          if (asInt(sc['schoolID'] ?? sc['id']) == wanted) {
            _schoolId = wanted;
            _schoolLabel = s(sc['school_name'] ?? sc['name']);
            break;
          }
        }
        _schoolId ??= wanted;
      }
      setState(() => _loading = false);
      await _reload();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e is FormError ? e.message : friendlyError(e);
        _loading = false;
      });
    }
  }

  Future<void> _pickSchool() async {
    final l = context.read<LocaleProvider>();
    final picked = await pickFromSheet(
      context: context,
      title: l.t('Shule', 'School'),
      options: _institutionOptions(
        null,
        allLabel: l.t('Taasisi zote', 'All institutions'),
      ),
    );
    if (picked == null) return;
    setState(() {
      _schoolId = picked.id == 'all' ? null : int.tryParse(picked.id);
      _schoolLabel = picked.id == 'all' ? '' : picked.label;
    });
    await _reload();
  }

  Future<void> _pickType() async {
    final l = context.read<LocaleProvider>();
    final picked = await pickFromSheet(
      context: context,
      title: l.t('Aina', 'User type'),
      options: _userTypes.isEmpty
          ? [
              for (final t in _fallbackTypes)
                AppPickerOption(id: t, label: _typeLabel(t)),
            ]
          : _userTypes,
    );
    if (picked == null) return;
    setState(() => _userType = picked.id);
    await _reload();
  }

  Future<void> _reload() async {
    setState(() => _loadingList = true);
    try {
      final api = context.read<SuperAdminApi>();
      final listRes = await api.alertsList(
        schoolId: _schoolId,
        userType: _userType,
      );
      Map<String, dynamic> optRes = const {};
      if (_schoolId != null &&
          (_userType == 'Teacher' || _userType == 'Staff')) {
        try {
          optRes = await api.alertOptions(
            schoolId: _schoolId!,
            userType: _userType,
          );
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() {
        _alerts = _alertsFrom(listRes);
        _roles = _rolesFrom(optRes, _userType);
        _loadingList = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingList = false);
      showAppToast(context, friendlyError(e), error: true);
    }
  }

  Widget _formCard(BuildContext context, List<Widget> children) {
    final palette = context.palette;
    return Material(
      color: palette.page,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: palette.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) const SizedBox(height: 12),
              children[i],
            ],
          ],
        ),
      ),
    );
  }

  Widget _flagRow({
    required String title,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    final palette = context.palette;
    return InkWell(
      onTap: () => onChanged(!value),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          children: [
            Icon(
              value ? Icons.check_circle_rounded : Icons.circle_outlined,
              size: 20,
              color: value ? AppColors.primary : palette.muted,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'Century Gothic',
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: palette.text,
                ),
              ),
            ),
            Switch.adaptive(
              value: value,
              onChanged: onChanged,
              activeThumbColor: AppColors.primary,
            ),
          ],
        ),
      ),
    );
  }

  Widget _bannerSlot({
    required BuildContext context,
    required Map<String, dynamic> spec,
    required String title,
    required String subtitle,
    required String? localPath,
    required String? networkUrl,
    required bool removed,
    required VoidCallback onPick,
    required VoidCallback onClear,
  }) {
    final palette = context.palette;
    final l = context.read<LocaleProvider>();
    final has = localPath != null ||
        (networkUrl != null && networkUrl.isNotEmpty && !removed);
    Widget image;
    if (localPath != null) {
      image = Image.file(File(localPath), fit: BoxFit.cover);
    } else if (has && networkUrl != null) {
      image = AppNetworkImage(networkUrl);
    } else {
      image = Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.add_photo_alternate_outlined,
              size: 28, color: palette.muted),
          const SizedBox(height: 6),
          Text(
            l.t('Ongeza', 'Add'),
            style: TextStyle(
              fontFamily: 'Century Gothic',
              fontWeight: FontWeight.w700,
              fontSize: 12,
              color: palette.muted,
            ),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontFamily: 'Century Gothic',
            fontWeight: FontWeight.w800,
            fontSize: 13,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          subtitle,
          style: TextStyle(
            fontFamily: 'Century Gothic',
            fontSize: 11,
            color: palette.muted,
          ),
        ),
        const SizedBox(height: 8),
        Material(
          color: palette.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(
              color: has ? palette.border : palette.muted.withValues(alpha: 0.35),
              width: has ? 0.8 : 1.2,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPick,
            child: Stack(
              children: [
                AspectRatio(
                  aspectRatio: _specRatio(spec),
                  child: has
                      ? image
                      : ColoredBox(color: palette.chip, child: image),
                ),
                if (has)
                  Positioned(
                    top: 6,
                    right: 6,
                    child: Material(
                      color: Colors.black54,
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: onClear,
                        child: const Padding(
                          padding: EdgeInsets.all(6),
                          child: Icon(
                            Icons.close_rounded,
                            size: 16,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Future<String?> _pickBanner(
    BuildContext ctx,
    Map<String, dynamic> spec,
  ) async {
    final l = context.read<LocaleProvider>();
    final isWeb = s(spec['field']) == 'banner_image';
    final w = _specInt(spec, 'width', isWeb ? 1920 : 1200);
    final h = _specInt(spec, 'height', isWeb ? 720 : 400);
    final maxKb = _specInt(spec, 'max_kb', 4096);
    final source = await pickFromSheet(
      context: ctx,
      title: l.t('Bango', 'Banner'),
      options: [
        AppPickerOption(
          id: 'gallery',
          label: l.t('Albamu', 'Gallery'),
          icon: Icons.photo_library_rounded,
        ),
        AppPickerOption(
          id: 'camera',
          label: l.t('Piga picha', 'Camera'),
          icon: Icons.photo_camera_rounded,
        ),
      ],
    );
    if (source == null) return null;
    final file = await ImagePicker().pickImage(
      source:
          source.id == 'camera' ? ImageSource.camera : ImageSource.gallery,
    );
    if (file == null || !mounted) return null;
    final adjusted = await ImageAdjustPage.open(
      ctx,
      path: file.path,
      title: l.t('Kata bango', 'Crop banner'),
      useLabel: l.t('Tumia', 'Use'),
      cancelLabel: l.t('Ghairi', 'Cancel'),
      lockRatio: _specRatio(spec),
      outputWidth: w,
      outputHeight: h,
    );
    if (adjusted == null) return null;
    final bytes = await File(adjusted).length();
    if (bytes > maxKb * 1024) {
      if (!mounted) return null;
      showAppToast(
        context,
        l.t('Bango lisizidi $maxKb KB', 'Banner must be under $maxKb KB'),
        error: true,
      );
      return null;
    }
    return adjusted;
  }

  String _dateLabel(String raw) {
    final d = DateTime.tryParse(raw);
    if (d == null) return raw;
    return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
  }

  Future<void> _edit({Map<String, dynamic>? existing}) async {
    final l = context.read<LocaleProvider>();
    final api = context.read<SuperAdminApi>();
    final isCreate = existing == null;
    var formSchoolId = asInt(existing?['schoolID']);
    var allSchools = false;
    var excludeIds = <String>{};
    if (existing != null) {
      if (_flagTrue(existing['all_schools'])) {
        allSchools = true;
        formSchoolId = null;
      } else if (_flagFalse(existing['all_schools'])) {
        allSchools = false;
      } else {
        allSchools = formSchoolId == null || formSchoolId == 0;
        if (allSchools) formSchoolId = null;
      }
      excludeIds = _excludeIdsFrom(existing);
    } else {
      formSchoolId ??= _schoolId;
      allSchools = formSchoolId == null;
    }
    var formSchoolLabel = s(existing?['school_name']);
    if (allSchools) {
      formSchoolLabel = '';
    } else if (formSchoolLabel.isEmpty && formSchoolId != null) {
      for (final o in _institutions) {
        if (o.id == '$formSchoolId') {
          formSchoolLabel = o.label;
          break;
        }
      }
      if (formSchoolLabel.isEmpty) {
        for (final sc in _schools) {
          if (asInt(sc['schoolID'] ?? sc['id']) == formSchoolId) {
            formSchoolLabel = s(sc['school_name'] ?? sc['name']);
            break;
          }
        }
      }
    }
    List<AppPickerOption> schoolOptions() => [
          for (final o in _institutions)
            if (o.id != 'all') o,
        ];
    List<AppPickerOption> institutionPicker() {
      final allLabel = l.t('Taasisi zote', 'All institutions');
      return _institutionOptions(null, allLabel: allLabel);
    }
    String exceptLabel() {
      if (excludeIds.isEmpty) {
        return l.t('Hakuna', 'None');
      }
      final names = [
        for (final o in schoolOptions())
          if (excludeIds.contains(o.id)) o.label,
      ];
      if (names.length <= 2) return names.join(', ');
      return '${names.take(2).join(', ')} +${names.length - 2}';
    }
    final message = TextEditingController(text: s(existing?['message']));
    var alertType = s(existing?['alert_type']).isEmpty
        ? 'info'
        : s(existing?['alert_type']);
    var targetUserType = s(
      existing?['target_user_type'] ?? existing?['user_type'],
    );
    if (targetUserType.isEmpty) targetUserType = _userType;
    var appliesAll = existing?['applies_to_all'] != false;
    var active = existing == null
        ? true
        : !_flagFalse(existing['is_active']);
    var marquee = existing?['is_marquee'] == true;
    var bold = existing?['is_bold'] == true;
    var showOnPublic = existing?['show_on_public_site'] == true ||
        existing?['show_on_public_site'] == 1 ||
        existing?['show_on_public_site'] == '1';
    var startsAt = s(existing?['starts_at']);
    var endsAt = s(existing?['ends_at']);
    String? roleId =
        '${asInt(existing?['target_role_id'] ?? existing?['target_profession_id']) ?? ''}';
    if (roleId.isEmpty) roleId = null;
    var formRoles = List<AppPickerOption>.from(_roles);
    String? webPath;
    String? mobilePath;
    var removeWeb = false;
    var removeMobile = false;
    final existingWeb = _hasWebBanner(existing ?? const {});
    final existingMobile = _hasMobileBanner(existing ?? const {});

    if (formSchoolId != null &&
        (targetUserType == 'Teacher' || targetUserType == 'Staff') &&
        (targetUserType != _userType || formSchoolId != _schoolId)) {
      try {
        formRoles = _rolesFrom(
          await api.alertOptions(
            schoolId: formSchoolId,
            userType: targetUserType,
          ),
          targetUserType,
        );
      } catch (_) {
        formRoles = [];
      }
    }

    Future<void> loadRoles(String type, StateSetter set) async {
      if (type != 'Teacher' && type != 'Staff') {
        set(() {
          formRoles = [];
          appliesAll = true;
          roleId = null;
        });
        return;
      }
      final sid = formSchoolId;
      if (sid == null) {
        set(() => formRoles = []);
        return;
      }
      try {
        final opt = await api.alertOptions(schoolId: sid, userType: type);
        if (!mounted) return;
        set(() => formRoles = _rolesFrom(opt, type));
      } catch (_) {
        if (!mounted) return;
        set(() => formRoles = []);
      }
    }

    String specHint(Map<String, dynamic> spec, String sw, String en) {
      final hint = s(spec['hint']);
      if (hint.isNotEmpty) return hint;
      final w = _specInt(spec, 'width', 0);
      final h = _specInt(spec, 'height', 0);
      if (w > 0 && h > 0) return '$sw · ${w}×$h';
      return en;
    }

    final webHint = specHint(
      _webBannerSpec,
      'Tovuti',
      l.t('Tovuti · 1920×720', 'Website · 1920×720'),
    );
    final mobileHint = specHint(
      _mobileBannerSpec,
      'Simu',
      l.t('Simu · 1200×400', 'Mobile app · 1200×400'),
    );

    final msg = await showFormSheet(
      context: context,
      title: existing == null
          ? l.t('Arifa mpya', 'New alert')
          : l.t('Hariri arifa', 'Edit alert'),
      submitLabel:
          existing == null ? l.t('Hifadhi', 'Save') : l.t('Sasisha', 'Update'),
      fields: (ctx, set) => [
        _formCard(ctx, [
          AppSheetField(
            label: l.t('Shule', 'Institution'),
            value: allSchools
                ? l.t('Taasisi zote', 'All institutions')
                : (formSchoolLabel.isEmpty ? null : formSchoolLabel),
            error: FormSheetScope.errorFor(ctx, 'schoolID') ??
                FormSheetScope.errorFor(ctx, 'all_schools'),
            placeholder: l.t('Chagua', 'Choose'),
            onTap: () async {
              final p = await pickFromSheet(
                context: ctx,
                title: l.t('Shule', 'Institution'),
                options: institutionPicker(),
              );
              if (p == null) return;
              set(() {
                allSchools = p.id == 'all';
                if (allSchools) {
                  formSchoolId = null;
                  formSchoolLabel = '';
                  appliesAll = true;
                  roleId = null;
                  formRoles = [];
                } else {
                  formSchoolId = int.tryParse(p.id);
                  formSchoolLabel = p.label;
                  excludeIds = {};
                }
              });
              if (!allSchools) await loadRoles(targetUserType, set);
            },
          ),
          if (allSchools)
            AppSheetField(
              label: l.t('Isipokuwa shule hizi', 'Except these schools'),
              value: exceptLabel(),
              error: FormSheetScope.errorFor(ctx, 'exclude_school_ids'),
              placeholder: l.t('Si lazima', 'Optional'),
              onTap: () async {
                final picked = await pickMulti(
                  context: ctx,
                  title: l.t('Isipokuwa shule hizi', 'Except these schools'),
                  doneLabel: l.t('Tayari', 'Done'),
                  options: schoolOptions(),
                  selected: excludeIds,
                );
                if (picked == null) return;
                set(() => excludeIds = picked);
              },
            ),
          AppSheetField(
            label: l.t('Aina', 'Type'),
            value: _typeLabel(alertType),
            error: FormSheetScope.errorFor(ctx, 'alert_type'),
            placeholder: l.t('Chagua', 'Choose'),
            onTap: () async {
              final p = await pickFromSheet(
                context: ctx,
                title: l.t('Aina', 'Type'),
                options: [
                  for (final t in _alertTypes)
                    AppPickerOption(id: t, label: _typeLabel(t)),
                ],
              );
              if (p != null) set(() => alertType = p.id);
            },
          ),
          BoardTextField(
            label: l.t('Ujumbe', 'Message'),
            controller: message,
            errorKey: 'message',
            maxLines: 4,
          ),
          AppSheetField(
            label: l.t('Aina ya mtumiaji', 'User type'),
            error: FormSheetScope.errorFor(ctx, 'target_user_type'),
            placeholder: l.t('Chagua', 'Choose'),
            value: _userTypes
                    .cast<AppPickerOption?>()
                    .firstWhere(
                      (e) => e?.id == targetUserType,
                      orElse: () => null,
                    )
                    ?.label ??
                _typeLabel(targetUserType),
            onTap: () async {
              final p = await pickFromSheet(
                context: ctx,
                title: l.t('Aina ya mtumiaji', 'User type'),
                options: _userTypes.isEmpty
                    ? [
                        for (final t in _fallbackTypes)
                          AppPickerOption(id: t, label: _typeLabel(t)),
                      ]
                    : _userTypes,
              );
              if (p == null) return;
              set(() => targetUserType = p.id);
              await loadRoles(p.id, set);
            },
          ),
          if (formRoles.isNotEmpty)
            AppSheetField(
              label: l.t('Jukumu', 'Role / profession'),
              placeholder: l.t('Chagua', 'Choose'),
              value: appliesAll
                  ? l.t('Wote', 'All')
                  : (formRoles.cast<AppPickerOption?>().firstWhere(
                        (e) => e?.id == roleId,
                        orElse: () => null,
                      )?.label ??
                      l.t('Wote', 'All')),
              onTap: () async {
                final p = await pickFromSheet(
                  context: ctx,
                  title: l.t('Jukumu', 'Role'),
                  options: [
                    AppPickerOption(id: 'all', label: l.t('Wote', 'All')),
                    ...formRoles,
                  ],
                );
                if (p == null) return;
                set(() {
                  appliesAll = p.id == 'all';
                  roleId = p.id == 'all' ? null : p.id;
                });
              },
            ),
        ]),
        _formCard(ctx, [
          Text(
            l.t('Mabango (si lazima)', 'Banners (optional)'),
            style: TextStyle(
              fontFamily: 'Century Gothic',
              fontWeight: FontWeight.w800,
              fontSize: 13,
              color: ctx.palette.text,
            ),
          ),
          _bannerSlot(
            context: ctx,
            spec: _webBannerSpec,
            title: l.t('Tovuti', 'Website'),
            subtitle: webHint,
            localPath: webPath,
            networkUrl: existingWeb ? _absUrl(s(existing?['banner_url'])) : null,
            removed: removeWeb,
            onPick: () async {
              final path = await _pickBanner(ctx, _webBannerSpec);
              if (path == null) return;
              set(() {
                webPath = path;
                removeWeb = false;
              });
            },
            onClear: () => set(() {
              webPath = null;
              removeWeb = true;
            }),
          ),
          _bannerSlot(
            context: ctx,
            spec: _mobileBannerSpec,
            title: l.t('Simu', 'Mobile app'),
            subtitle: mobileHint,
            localPath: mobilePath,
            networkUrl: existingMobile
                ? _absUrl(s(existing?['mobile_banner_url']))
                : null,
            removed: removeMobile,
            onPick: () async {
              final path = await _pickBanner(ctx, _mobileBannerSpec);
              if (path == null) return;
              set(() {
                mobilePath = path;
                removeMobile = false;
              });
            },
            onClear: () => set(() {
              mobilePath = null;
              removeMobile = true;
            }),
          ),
        ]),
        _formCard(ctx, [
          _flagRow(
            title: _visibleLabel.isEmpty
                ? l.t('Inaonekana — onyesha arifa hii', 'Visible — show this alert')
                : _visibleLabel,
            value: active,
            onChanged: (v) => set(() => active = v),
          ),
          AppSheetField(
            label: l.t('Inaanza', 'Starts'),
            value: startsAt.isEmpty ? null : _dateLabel(startsAt),
            placeholder: l.t('Si lazima', 'Optional'),
            onTap: () async {
              final d = await pickDateString(ctx, initial: startsAt);
              if (d != null) set(() => startsAt = d);
            },
          ),
          AppSheetField(
            label: l.t('Inaisha', 'Ends'),
            value: endsAt.isEmpty ? null : _dateLabel(endsAt),
            placeholder: l.t('Si lazima', 'Optional'),
            onTap: () async {
              final d = await pickDateString(ctx, initial: endsAt);
              if (d != null) set(() => endsAt = d);
            },
          ),
          _flagRow(
            title: l.t('Onyesha kwenye tovuti', 'Replace public home hero'),
            value: showOnPublic,
            onChanged: (v) => set(() => showOnPublic = v),
          ),
          _flagRow(
            title: l.t('Marquee', 'Marquee'),
            value: marquee,
            onChanged: (v) => set(() => marquee = v),
          ),
          _flagRow(
            title: l.t('Nene', 'Bold'),
            value: bold,
            onChanged: (v) => set(() => bold = v),
          ),
        ]),
      ],
      onSubmit: () async {
        final text = message.text.trim();
        if (text.isEmpty) {
          throw FormError(
            l.t('Andika ujumbe', 'Enter a message'),
            field: 'message',
          );
        }
        if (text.length > 1500) {
          throw FormError(
            l.t('Ujumbe ni mrefu', 'Message max 1500'),
            field: 'message',
          );
        }
        if (!allSchools && formSchoolId == null) {
          throw FormError(
            l.t('Chagua shule', 'Choose a school'),
            field: 'schoolID',
          );
        }
        if (allSchools && excludeIds.length >= _schools.length) {
          throw FormError(
            l.t('Acha angalau shule moja', 'Leave at least one school'),
            field: 'exclude_school_ids',
          );
        }
        if (targetUserType.isEmpty) {
          throw FormError(
            l.t('Chagua aina', 'Choose a user type'),
            field: 'target_user_type',
          );
        }
        if (startsAt.isNotEmpty &&
            endsAt.isNotEmpty &&
            endsAt.compareTo(startsAt) < 0) {
          throw FormError(
            l.t('Mwisho uwe baada ya kuanza', 'End must be on or after start'),
            field: 'ends_at',
          );
        }
        final needsRole = !allSchools &&
            (targetUserType == 'Teacher' || targetUserType == 'Staff') &&
            !appliesAll;
        if (needsRole && (roleId == null || roleId!.isEmpty)) {
          throw FormError(
            l.t('Chagua jukumu', 'Choose a role'),
            field: targetUserType == 'Staff'
                ? 'target_profession_id'
                : 'target_role_id',
          );
        }
        final parsedRole = int.tryParse(roleId ?? '');
        final exclude = [
          for (final id in excludeIds)
            if (int.tryParse(id) != null) int.parse(id),
        ];
        final body = api.alertBody(
          schoolId: formSchoolId,
          allSchools: allSchools,
          excludeSchoolIds: allSchools ? exclude : const [],
          showOnPublicSite: showOnPublic,
          startsAt: startsAt,
          endsAt: endsAt,
          targetUserType: targetUserType,
          appliesToAll: appliesAll,
          targetRoleId: parsedRole,
          targetProfessionId: parsedRole,
          alertType: alertType,
          message: text,
          isMarquee: marquee,
          isActive: active,
          isBold: bold,
        );
        final existingId = saId(existing ?? {});
        final res = await api.saveAlert(
          id: existingId,
          body: body,
          bannerPath: webPath,
          mobileBannerPath: mobilePath,
          removeBanner: removeWeb && existingId != null,
          removeMobileBanner: removeMobile && existingId != null,
        );
        final count = asInt(res['created_count']);
        if (count != null && count > 1) {
          return l.t(
            'Imeundwa kwa shule $count',
            'Created for $count schools',
          );
        }
        return s(res['message']).isEmpty
            ? l.t('Imehifadhiwa', 'Saved')
            : s(res['message']);
      },
    );
    message.dispose();
    if (!mounted || msg == null) return;
    showAppToast(context, msg);
    await _reload();
  }

  Future<void> _delete(int id) async {
    final l = context.read<LocaleProvider>();
    final ok = await showAppConfirm(
      context,
      title: l.t('Futa arifa', 'Delete alert'),
      message: l.t('Futa arifa hii?', 'Delete this alert?'),
    );
    if (!ok || !mounted) return;
    try {
      await context.read<SuperAdminApi>().deleteAlert(id);
      if (!mounted) return;
      showAppToast(context, l.t('Imefutwa', 'Deleted'));
      await _reload();
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, friendlyError(e), error: true);
    }
  }

  Widget _bannerCard(String url) {
    return AspectRatio(
      aspectRatio: _specRatio(_mobileBannerSpec),
      child: AppNetworkImage(url, width: double.infinity),
    );
  }

  Widget _typeChip(String type, {String? label}) {
    final color = saStatusColor(type);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label ?? _typeLabel(type),
        style: TextStyle(
          fontFamily: 'Century Gothic',
          fontSize: 11,
          fontWeight: FontWeight.w800,
          color: color,
        ),
      ),
    );
  }

  Widget _alertTile(Map<String, dynamic> row) {
    final l = context.read<LocaleProvider>();
    final palette = context.palette;
    final id = saId(row);
    final type = s(row['alert_type']);
    final highlighted =
        widget.highlightAlertId != null && id == widget.highlightAlertId;
    final banner =
        _hasMobileBanner(row) ? _absUrl(s(row['mobile_banner_url'])) : '';
    final active = row['is_active'] != false;
    final text = s(row['message']);
    return Opacity(
      opacity: active ? 1 : 0.55,
      child: Material(
        color: palette.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(
            color: highlighted
                ? saStatusColor(type).withValues(alpha: 0.45)
                : palette.border,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (banner.isNotEmpty) _bannerCard(banner),
            Padding(
              padding: EdgeInsets.fromLTRB(
                14,
                banner.isNotEmpty ? 10 : 14,
                14,
                12,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (s(row['school_name']).isNotEmpty) ...[
                    Text(
                      s(row['school_name']),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: palette.muted,
                      ),
                    ),
                    const SizedBox(height: 4),
                  ],
                  Text(
                    text,
                    maxLines: banner.isNotEmpty ? 2 : 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Century Gothic',
                      fontSize: 14,
                      height: 1.35,
                      fontWeight: row['is_bold'] == true
                          ? FontWeight.w800
                          : FontWeight.w600,
                      color: _hexColor(row['text_color']) ?? palette.text,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      _typeChip(type),
                      if (!active) ...[
                        const SizedBox(width: 6),
                        _typeChip(
                          'closed',
                          label: l.t('Imelala', 'Off'),
                        ),
                      ],
                      Expanded(
                        child: Text(
                          s(row['created_at_label']),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.right,
                          style: TextStyle(
                            fontFamily: 'Century Gothic',
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: palette.muted,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (id != null)
                    Row(
                      children: [
                        const Spacer(),
                        TextButton(
                          onPressed: () => _edit(existing: row),
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: Text(
                            l.t('Hariri', 'Edit'),
                            style: const TextStyle(
                              fontFamily: 'Century Gothic',
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () => _delete(id),
                          style: TextButton.styleFrom(
                            foregroundColor: const Color(0xFFC62828),
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: Text(
                            l.t('Futa', 'Delete'),
                            style: const TextStyle(
                              fontFamily: 'Century Gothic',
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();

    Widget body;
    if (_loading) {
      body = const SkeletonList();
    } else if (_error != null) {
      body = AppEmptyState(
        title: _error!,
        actionLabel: l.t('Jaribu tena', 'Try again'),
        onAction: _bootstrap,
      );
    } else {
      body = Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Row(
              children: [
                Expanded(
                  flex: 3,
                  child: AppSheetField(
                    label: l.t('Shule', 'School'),
                    value: _schoolLabel.isEmpty ? null : _schoolLabel,
                    placeholder: l.t('Taasisi zote', 'All institutions'),
                    onTap: _pickSchool,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: AppSheetField(
                    label: l.t('Aina', 'Type'),
                    value: _userTypes
                            .cast<AppPickerOption?>()
                            .firstWhere(
                              (e) => e?.id == _userType,
                              orElse: () => null,
                            )
                            ?.label ??
                        _typeLabel(_userType),
                    placeholder: l.t('Chagua', 'Choose'),
                    onTap: _pickType,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: _loadingList
                ? const SkeletonList()
                : RefreshIndicator(
                    onRefresh: _reload,
                    child: _alerts.isEmpty
                        ? ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            children: [
                              SizedBox(
                                height:
                                    MediaQuery.sizeOf(context).height * 0.18,
                              ),
                              AppEmptyState(
                                title: l.t('Hakuna arifa', 'No alerts'),
                              ),
                            ],
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                            itemCount: _alerts.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 10),
                            itemBuilder: (context, i) =>
                                _alertTile(_alerts[i]),
                          ),
                  ),
          ),
        ],
      );
    }

    return AppScreenScaffold(
      title: l.t('Arifa za mfumo', 'System alerts'),
      subtitle: l.t('Bango la kichwa', 'Header banners'),
      actions: [
        IconButton(
          tooltip: l.t('Arifa mpya', 'New alert'),
          onPressed: () => _edit(),
          icon: const Icon(Icons.add_rounded, color: Colors.white),
        ),
      ],
      body: body,
    );
  }
}
