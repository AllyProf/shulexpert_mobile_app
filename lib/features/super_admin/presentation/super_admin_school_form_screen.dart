import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_form_fields.dart';
import '../../../core/widgets/country_dial_codes.dart';
import '../../../core/widgets/app_picker_sheet.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import '../../../core/widgets/app_sheet_field.dart';
import '../../../core/widgets/image_adjust_page.dart';
import '../../../core/widgets/skeleton.dart';
import '../../board/presentation/board_widgets.dart';
import '../data/super_admin_api.dart';
import 'super_admin_widgets.dart';

class SuperAdminSchoolFormScreen extends StatefulWidget {
  final int? schoolId;
  const SuperAdminSchoolFormScreen({super.key, this.schoolId});

  @override
  State<SuperAdminSchoolFormScreen> createState() =>
      _SuperAdminSchoolFormScreenState();
}

class _SuperAdminSchoolFormScreenState
    extends State<SuperAdminSchoolFormScreen> {
  final _name = TextEditingController();
  final _reg = TextEditingController();
  final _exam = TextEditingController();
  final _ward = TextEditingController();
  final _village = TextEditingController();
  final _address = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _year = TextEditingController();
  final _sender = TextEditingController();
  final _orgName = TextEditingController();
  final _suspend = TextEditingController();

  String _type = '';
  String _ownership = '';
  String _environment = 'Demo';
  String _status = 'Active';
  String _region = '';
  String _regionSlug = '';
  String _district = '';
  String _districtSlug = '';
  bool _underOrg = false;
  bool _portal = true;
  bool _twoFactor = false;
  bool _loginOk = true;
  String? _logoPath;
  String? _stampPath;
  String? _signPath;
  String? _orgLogoPath;

  List<String> _types = const ['Primary', 'Secondary', 'Advanced'];
  List<String> _owns = const ['Public', 'Private'];
  List<String> _envs = const ['Demo', 'Live'];
  List<String> _statuses = const ['Active', 'Inactive'];
  String _locationsApi = 'https://tz-locations-api.mwemanoor.workers.dev/v1';
  String _defaultPassword = 'Admin@3345';

  Map<String, String> _errors = {};
  bool _loading = true;
  bool _saving = false;
  String? _error;
  int _step = 0;
  static const _stepCount = 4;
  DialCountry _phoneCountry = kDefaultDialCountry;

  bool get _isEdit => widget.schoolId != null;

  void _setPhone(String raw) {
    var digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.startsWith('0') && digits.length >= 10) {
      digits = digits.substring(1);
    }
    final matched = matchDialCountry(digits);
    if (matched != null) {
      _phoneCountry = matched;
      _phone.text = digits.substring(matched.dialCode.length);
      return;
    }
    _phone.text = digits;
  }

  String _fullPhone() {
    final local = _phone.text.trim().replaceAll(RegExp(r'[^0-9]'), '');
    if (local.isEmpty) return '';
    if (local.startsWith(_phoneCountry.dialCode)) return local;
    return '${_phoneCountry.dialCode}$local';
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _bootstrap());
  }

  @override
  void dispose() {
    _name.dispose();
    _reg.dispose();
    _exam.dispose();
    _ward.dispose();
    _village.dispose();
    _address.dispose();
    _email.dispose();
    _phone.dispose();
    _year.dispose();
    _sender.dispose();
    _orgName.dispose();
    _suspend.dispose();
    super.dispose();
  }

  List<String> _optList(dynamic raw) {
    if (raw is List) {
      return [
        for (final e in raw)
          if (e is Map)
            s(e['value'] ?? e['label'] ?? e['name'] ?? e['id'])
          else
            '$e'.trim(),
      ].where((e) => e.isNotEmpty).toList();
    }
    return const [];
  }

  void _fillFrom(Map<String, dynamic> row) {
    _name.text = s(row['school_name']);
    _reg.text = s(row['registration_number']);
    _exam.text = s(row['exam_center_number']);
    _type = s(row['school_type']);
    _ownership = s(row['ownership']);
    _environment = s(row['environment']).isEmpty
        ? 'Demo'
        : s(row['environment']);
    _status = s(row['status']).isEmpty ? 'Active' : s(row['status']);
    _region = s(row['region']);
    _district = s(row['district']);
    _ward.text = s(row['ward']);
    _village.text = s(row['village']);
    _address.text = s(row['address']);
    _email.text = s(row['email']);
    _setPhone(s(row['phone']));
    _year.text = s(row['established_year']);
    _sender.text = s(row['senderID'] ?? row['sender_id']);
    _underOrg =
        row['is_under_organization'] == true ||
        s(row['organization_name']).isNotEmpty;
    _orgName.text = s(row['organization_name']);
    _portal = row['student_portal_enabled'] != false;
    _twoFactor = row['two_factor_enabled'] == true;
    _loginOk =
        row['login_status'] != 0 &&
        row['login_status'] != '0' &&
        row['blocked'] != true;
    _suspend.text = s(row['suspension_reason']);
  }

  Future<void> _bootstrap() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final api = context.read<SuperAdminApi>();
      final formRes = await api.schoolForm();
      if (!mounted) return;
      final data = extractSaData(formRes);
      final options = asMap(formRes['options'] ?? data['options']);
      final types = _optList(options['school_types'] ?? data['school_types']);
      final owns = _optList(options['ownership'] ?? data['ownership']);
      final envs = _optList(options['environments'] ?? data['environments']);
      final st = _optList(options['statuses'] ?? data['statuses']);
      if (types.isNotEmpty) _types = types;
      if (owns.isNotEmpty) _owns = owns;
      if (envs.isNotEmpty) _envs = envs;
      if (st.isNotEmpty) _statuses = st;
      final loc = s(data['locations_api'] ?? options['locations_api']);
      if (loc.isNotEmpty) _locationsApi = loc.replaceAll(RegExp(r'/$'), '');
      final pwd = s(data['default_admin_password']);
      if (pwd.isNotEmpty) _defaultPassword = pwd;
      if (_isEdit) {
        final res = await api.school(widget.schoolId!);
        if (!mounted) return;
        final school = extractSaData(res);
        final nested = asMap(school['school']);
        _fillFrom(nested.isNotEmpty ? nested : school);
      }
      setState(() => _loading = false);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e is FormError ? e.message : friendlyError(e);
        _loading = false;
      });
    }
  }

  List<AppPickerOption> _locOptions(dynamic raw) {
    List list;
    if (raw is List) {
      list = raw;
    } else if (raw is Map) {
      list = raw['data'] is List
          ? raw['data'] as List
          : raw['regions'] is List
          ? raw['regions'] as List
          : raw['districts'] is List
          ? raw['districts'] as List
          : raw['wards'] is List
          ? raw['wards'] as List
          : const [];
    } else {
      list = const [];
    }
    return [
      for (final e in list)
        if (e is Map)
          AppPickerOption(
            id: s(e['slug'] ?? e['id'] ?? e['code']),
            label: s(e['name'] ?? e['label'] ?? e['region'] ?? e['district']),
          )
        else if ('$e'.trim().isNotEmpty)
          AppPickerOption(id: '$e', label: '$e'),
    ].where((e) => e.label.isNotEmpty).toList();
  }

  Future<List<AppPickerOption>> _fetchLoc(String path) async {
    final uri = Uri.parse(
      path.startsWith('http') ? path : '$_locationsApi$path',
    );
    final res = await http.get(uri, headers: {'Accept': 'application/json'});
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw ApiException(
        friendlyError(ApiException('', statusCode: res.statusCode)),
      );
    }
    final decoded = jsonDecode(res.body);
    return _locOptions(decoded);
  }

  Future<void> _pickRegion() async {
    final l = context.read<LocaleProvider>();
    try {
      final options = await _fetchLoc('/regions');
      if (!mounted) return;
      final p = await pickFromSheet(
        context: context,
        title: l.t('Mkoa', 'Region'),
        options: options,
      );
      if (p == null) return;
      setState(() {
        _region = p.label;
        _regionSlug = p.id.isEmpty ? p.label : p.id;
        _district = '';
        _districtSlug = '';
        _errors.remove('region');
      });
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, friendlyError(e), error: true);
    }
  }

  Future<void> _pickDistrict() async {
    final l = context.read<LocaleProvider>();
    if (_region.isEmpty) {
      showAppToast(
        context,
        l.t('Chagua mkoa kwanza', 'Choose a region first'),
        error: true,
      );
      return;
    }
    try {
      final slug = _regionSlug.isEmpty ? _region : _regionSlug;
      final options = await _fetchLoc('/regions/$slug/districts');
      if (!mounted) return;
      final p = await pickFromSheet(
        context: context,
        title: l.t('Wilaya', 'District'),
        options: options,
      );
      if (p == null) return;
      setState(() {
        _district = p.label;
        _districtSlug = p.id.isEmpty ? p.label : p.id;
        _errors.remove('district');
      });
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, friendlyError(e), error: true);
    }
  }

  Future<void> _pickWard() async {
    final l = context.read<LocaleProvider>();
    if (_district.isEmpty) {
      showAppToast(
        context,
        l.t('Chagua wilaya kwanza', 'Choose a district first'),
        error: true,
      );
      return;
    }
    try {
      final slug = _districtSlug.isEmpty ? _district : _districtSlug;
      final options = await _fetchLoc('/districts/$slug/wards');
      if (!mounted || options.isEmpty) return;
      final p = await pickFromSheet(
        context: context,
        title: l.t('Kata', 'Ward'),
        options: options,
      );
      if (p == null) return;
      setState(() => _ward.text = p.label);
    } catch (_) {}
  }

  Future<void> _pickFile({required void Function(String path) onPicked}) async {
    final l = context.read<LocaleProvider>();
    final source = await pickFromSheet(
      context: context,
      title: l.t('Picha', 'Photo'),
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
    if (source == null) return;
    final file = await ImagePicker().pickImage(
      source: source.id == 'camera' ? ImageSource.camera : ImageSource.gallery,
    );
    if (file == null || !mounted) return;
    final adjusted = await ImageAdjustPage.open(
      context,
      path: file.path,
      title: l.t('Panga picha', 'Adjust photo'),
      useLabel: l.t('Tumia', 'Use'),
      cancelLabel: l.t('Ghairi', 'Cancel'),
    );
    if (adjusted == null) return;
    final bytes = await File(adjusted).length();
    if (bytes > 5 * 1024 * 1024) {
      if (!mounted) return;
      showAppToast(
        context,
        l.t('Picha isizidi 5 MB', 'Image must be under 5 MB'),
        error: true,
      );
      return;
    }
    setState(() => onPicked(adjusted));
  }

  Widget _card(BuildContext context, List<Widget> children, {double gap = 12}) {
    final palette = context.palette;
    return Material(
      color: palette.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: palette.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0 && gap > 0) SizedBox(height: gap),
              children[i],
            ],
          ],
        ),
      ),
    );
  }

  Widget _settingTile(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    final palette = context.palette;
    return Material(
      color: palette.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: palette.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => onChanged(!value),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: AppColors.primary, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontFamily: 'Century Gothic',
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 12,
                        color: palette.muted,
                        height: 1.25,
                      ),
                    ),
                  ],
                ),
              ),
              Switch.adaptive(value: value, onChanged: onChanged),
            ],
          ),
        ),
      ),
    );
  }

  Map<String, String> _errorsForStep(int step, LocaleProvider l) {
    final e = <String, String>{};
    if (step == 0) {
      if (_name.text.trim().isEmpty) {
        e['school_name'] = l.t('Andika jina', 'Enter a name');
      }
      if (!_isEdit && _reg.text.trim().isEmpty) {
        e['registration_number'] = l.t(
          'Andika namba',
          'Enter registration number',
        );
      }
      if (_type.isEmpty) {
        e['school_type'] = l.t('Chagua aina', 'Choose a type');
      }
      if (_ownership.isEmpty) {
        e['ownership'] = l.t('Chagua umiliki', 'Choose ownership');
      }
      if (_status.isEmpty) {
        e['status'] = l.t('Chagua hali', 'Choose a status');
      }
    }
    if (step == 1) {
      if (_region.isEmpty) {
        e['region'] = l.t('Chagua mkoa', 'Choose a region');
      }
      if (_district.isEmpty) {
        e['district'] = l.t('Chagua wilaya', 'Choose a district');
      }
    }
    if (step == 3 && !_loginOk && _suspend.text.trim().isEmpty) {
      e['suspension_reason'] = l.t('Andika sababu', 'Enter a reason');
    }
    return e;
  }

  int _stepForField(String key) {
    const step0 = {
      'school_name',
      'registration_number',
      'school_type',
      'ownership',
      'environment',
      'status',
      'exam_center_number',
    };
    const step1 = {'region', 'district', 'ward', 'village', 'address'};
    const step2 = {
      'phone',
      'email',
      'established_year',
      'senderID',
      'sender_id',
      'school_logo',
    };
    if (step0.contains(key)) return 0;
    if (step1.contains(key)) return 1;
    if (step2.contains(key)) return 2;
    return 3;
  }

  Future<void> _save() async {
    final l = context.read<LocaleProvider>();
    Map<String, String> all = {};
    for (var i = 0; i < _stepCount; i++) {
      all.addAll(_errorsForStep(i, l));
    }
    if (all.isNotEmpty) {
      setState(() {
        _errors = all;
        _step = _stepForField(all.keys.first);
      });
      return;
    }
    if (!await confirmAction(
      context,
      sw: _isEdit ? 'Hifadhi mabadiliko ya shule?' : 'Sajili shule hii?',
      en: _isEdit ? 'Save changes to this school?' : 'Register this school?',
    )) {
      return;
    }
    if (!mounted) return;
    setState(() {
      _errors = {};
      _saving = true;
    });
    try {
      final body = <String, dynamic>{
        if (_isEdit) 'schoolID': widget.schoolId,
        'school_name': _name.text.trim(),
        'registration_number': _reg.text.trim(),
        'school_type': _type,
        'ownership': _ownership,
        'region': _region,
        'district': _district,
        'status': _status,
        'environment': _environment,
        'exam_center_number': _exam.text.trim(),
        'ward': _ward.text.trim(),
        'village': _village.text.trim(),
        'address': _address.text.trim(),
        'email': _email.text.trim(),
        'phone': _fullPhone(),
        if (_year.text.trim().isNotEmpty) 'established_year': _year.text.trim(),
        'senderID': _sender.text,
        'is_under_organization': _underOrg,
        if (_underOrg) 'organization_name': _orgName.text.trim(),
        'student_portal_enabled': _portal,
        'two_factor_enabled': _twoFactor,
        'login_status': _loginOk ? 1 : 0,
        if (!_loginOk) 'suspension_reason': _suspend.text.trim(),
      };
      final res = await context.read<SuperAdminApi>().saveSchool(
        id: widget.schoolId,
        body: body,
        logoPath: _logoPath,
        stampPath: _isEdit ? _stampPath : null,
        signaturePath: _isEdit ? _signPath : null,
        orgLogoPath: _orgLogoPath,
      );
      if (!mounted) return;
      final admin = asMap(res['admin']);
      final created = asMap(extractSaData(res));
      final newId = asInt(
        created['schoolID'] ?? created['id'] ?? res['schoolID'],
      );
      final msg = s(res['message']).isEmpty
          ? l.t('Imehifadhiwa', 'Saved')
          : s(res['message']);
      if (!_isEdit && admin.isNotEmpty) {
        await showAppConfirm(
          context,
          title: l.t('Akaunti ya admin', 'Admin account'),
          message: [
            msg,
            '',
            '${l.t('Jina la mtumiaji', 'Username')}: ${s(admin['username'])}',
            '${l.t('Nenosiri', 'Password')}: ${s(admin['password']).isEmpty ? _defaultPassword : s(admin['password'])}',
          ].join('\n'),
          confirmLabel: l.t('Sawa', 'OK'),
        );
      } else {
        showAppToast(context, msg);
      }
      if (!mounted) return;
      if (!_isEdit && newId != null) {
        context.go('/super-admin/schools/$newId');
      } else {
        context.pop();
      }
    } catch (e) {
      if (!mounted) return;
      final fields = formFieldErrors(e);
      setState(() {
        _errors = fields;
        if (fields.isNotEmpty) _step = _stepForField(fields.keys.first);
      });
      showAppToast(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;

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
      body = FormSheetScope(
        errors: _errors,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Column(
                children: [
                  Row(
                    children: [
                      for (var i = 0; i < _stepCount; i++) ...[
                        if (i > 0)
                          Expanded(
                            child: Container(
                              height: 2,
                              color: i <= _step
                                  ? AppColors.primary
                                  : palette.border,
                            ),
                          ),
                        CircleAvatar(
                          radius: 12,
                          backgroundColor: i <= _step
                              ? AppColors.primary
                              : palette.chip,
                          child: Text(
                            '${i + 1}',
                            style: TextStyle(
                              fontFamily: 'Century Gothic',
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: i <= _step ? Colors.white : palette.muted,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    [
                      l.t('Shule', 'School'),
                      l.t('Mahali', 'Location'),
                      l.t('Mawasiliano', 'Contact'),
                      l.t('Mipangilio', 'Settings'),
                    ][_step],
                    style: TextStyle(
                      fontFamily: 'Century Gothic',
                      fontWeight: FontWeight.w800,
                      color: palette.text,
                    ),
                  ),
                ],
              ),
            ),
            if (_step == 0)
              _card(context, [
                BoardTextField(
                  label: l.t('Jina la shule', 'School name'),
                  controller: _name,
                  errorKey: 'school_name',
                ),
                BoardTextField(
                  label: l.t('Namba ya usajili', 'Registration number'),
                  controller: _reg,
                  errorKey: 'registration_number',
                ),
                AppSheetField(
                  label: l.t('Aina', 'Type'),
                  value: _type.isEmpty ? null : _type,
                  error: _errors['school_type'],
                  placeholder: l.t('Chagua', 'Choose'),
                  onTap: () async {
                    final p = await pickFromSheet(
                      context: context,
                      title: l.t('Aina', 'Type'),
                      options: [
                        for (final t in _types)
                          AppPickerOption(id: t, label: t),
                      ],
                    );
                    if (p != null) setState(() => _type = p.id);
                  },
                ),
                AppSheetField(
                  label: l.t('Umiliki', 'Ownership'),
                  value: _ownership.isEmpty ? null : _ownership,
                  error: _errors['ownership'],
                  placeholder: l.t('Chagua', 'Choose'),
                  onTap: () async {
                    final p = await pickFromSheet(
                      context: context,
                      title: l.t('Umiliki', 'Ownership'),
                      options: [
                        for (final t in _owns) AppPickerOption(id: t, label: t),
                      ],
                    );
                    if (p != null) setState(() => _ownership = p.id);
                  },
                ),
                AppSheetField(
                  label: l.t('Mazingira', 'Environment'),
                  value: _environment,
                  placeholder: l.t('Chagua', 'Choose'),
                  onTap: () async {
                    final p = await pickFromSheet(
                      context: context,
                      title: l.t('Mazingira', 'Environment'),
                      options: [
                        for (final t in _envs) AppPickerOption(id: t, label: t),
                      ],
                    );
                    if (p != null) setState(() => _environment = p.id);
                  },
                ),
                AppSheetField(
                  label: l.t('Hali', 'Status'),
                  value: _status,
                  error: _errors['status'],
                  placeholder: l.t('Chagua', 'Choose'),
                  onTap: () async {
                    final p = await pickFromSheet(
                      context: context,
                      title: l.t('Hali', 'Status'),
                      options: [
                        for (final t in _statuses)
                          AppPickerOption(id: t, label: t),
                      ],
                    );
                    if (p != null) setState(() => _status = p.id);
                  },
                ),
                BoardTextField(
                  label: l.t('Kituo cha mtihani', 'Exam centre number'),
                  controller: _exam,
                  errorKey: 'exam_center_number',
                ),
              ]),
            if (_step == 1)
              _card(context, [
                AppSheetField(
                  label: l.t('Mkoa', 'Region'),
                  value: _region.isEmpty ? null : _region,
                  error: _errors['region'],
                  placeholder: l.t('Chagua', 'Choose'),
                  onTap: _pickRegion,
                ),
                AppSheetField(
                  label: l.t('Wilaya', 'District'),
                  value: _district.isEmpty ? null : _district,
                  error: _errors['district'],
                  placeholder: l.t('Chagua', 'Choose'),
                  onTap: _pickDistrict,
                ),
                AppSheetField(
                  label: l.t('Kata', 'Ward'),
                  value: _ward.text.isEmpty ? null : _ward.text,
                  placeholder: l.t('Chagua', 'Choose'),
                  onTap: _pickWard,
                ),
                BoardTextField(
                  label: l.t('Kijiji', 'Village'),
                  controller: _village,
                  errorKey: 'village',
                ),
                BoardTextField(
                  label: l.t('Anwani', 'Address'),
                  controller: _address,
                  errorKey: 'address',
                  maxLines: 2,
                ),
              ]),
            if (_step == 2)
              _card(context, [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l.t('Simu', 'Phone'),
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: palette.muted,
                      ),
                    ),
                    const SizedBox(height: 6),
                    AppPhoneField(
                      controller: _phone,
                      country: _phoneCountry,
                      onCountryChanged: (c) =>
                          setState(() => _phoneCountry = c),
                    ),
                    if ((_errors['phone'] ?? '').isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          _errors['phone']!,
                          style: const TextStyle(
                            fontFamily: 'Century Gothic',
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.error,
                          ),
                        ),
                      ),
                  ],
                ),
                BoardTextField(
                  label: l.t('Barua pepe', 'Email'),
                  controller: _email,
                  errorKey: 'email',
                  keyboardType: TextInputType.emailAddress,
                ),
                BoardTextField(
                  label: l.t('Mwaka wa kuanzishwa', 'Established year'),
                  controller: _year,
                  errorKey: 'established_year',
                  keyboardType: TextInputType.number,
                ),
                TextField(
                  controller: _sender,
                  maxLength: 11,
                  textCapitalization: TextCapitalization.characters,
                  inputFormatters: [
                    LengthLimitingTextInputFormatter(11),
                    FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9 ]')),
                  ],
                  decoration: InputDecoration(
                    labelText: 'Sender ID',
                    counterText: '${_sender.text.length}/11',
                    errorText: _errors['senderID'] ?? _errors['sender_id'],
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                AppSheetField(
                  label: l.t('Nembo', 'School logo'),
                  value: _logoPath == null
                      ? l.t('Si lazima', 'Optional')
                      : l.t('Imechaguliwa', 'Selected'),
                  placeholder: l.t('Si lazima', 'Optional'),
                  onTap: () => _pickFile(onPicked: (p) => _logoPath = p),
                ),
                if (_isEdit) ...[
                  AppSheetField(
                    label: l.t('Muhuri', 'Stamp'),
                    value: _stampPath == null
                        ? l.t('Si lazima', 'Optional')
                        : l.t('Imechaguliwa', 'Selected'),
                    placeholder: l.t('Si lazima', 'Optional'),
                    onTap: () => _pickFile(onPicked: (p) => _stampPath = p),
                  ),
                  AppSheetField(
                    label: l.t('Sahihi', 'Signature'),
                    value: _signPath == null
                        ? l.t('Si lazima', 'Optional')
                        : l.t('Imechaguliwa', 'Selected'),
                    placeholder: l.t('Si lazima', 'Optional'),
                    onTap: () => _pickFile(onPicked: (p) => _signPath = p),
                  ),
                ],
              ]),
            if (_step == 3) ...[
              _settingTile(
                context,
                icon: Icons.account_tree_outlined,
                title: l.t('Shirika', 'Organization'),
                subtitle: l.t(
                  'Shule ipo chini ya shirika',
                  'This school belongs to an organization',
                ),
                value: _underOrg,
                onChanged: (v) => setState(() => _underOrg = v),
              ),
              if (_underOrg) ...[
                const SizedBox(height: 8),
                _card(context, [
                  BoardTextField(
                    label: l.t('Jina la shirika', 'Organization name'),
                    controller: _orgName,
                    errorKey: 'organization_name',
                  ),
                  AppSheetField(
                    label: l.t('Nembo ya shirika', 'Organization logo'),
                    value: _orgLogoPath == null
                        ? l.t('Si lazima', 'Optional')
                        : l.t('Imechaguliwa', 'Selected'),
                    placeholder: l.t('Si lazima', 'Optional'),
                    onTap: () => _pickFile(onPicked: (p) => _orgLogoPath = p),
                  ),
                ]),
              ],
              const SizedBox(height: 8),
              _settingTile(
                context,
                icon: Icons.school_outlined,
                title: l.t('Langoni la wanafunzi', 'Student portal'),
                subtitle: l.t(
                  'Wanafunzi waingie kwenye akaunti',
                  'Students can sign in to their portal',
                ),
                value: _portal,
                onChanged: (v) => setState(() => _portal = v),
              ),
              const SizedBox(height: 8),
              _settingTile(
                context,
                icon: Icons.verified_user_outlined,
                title: l.t('Uthibitisho wa hatua mbili', 'Two-factor login'),
                subtitle: l.t(
                  'OTP wakati wa kuingia',
                  'Ask for OTP when users log in',
                ),
                value: _twoFactor,
                onChanged: (v) => setState(() => _twoFactor = v),
              ),
              const SizedBox(height: 8),
              _settingTile(
                context,
                icon: Icons.login_rounded,
                title: l.t('Ruhusu kuingia', 'Allow login'),
                subtitle: l.t(
                  'Watumiaji wa shule wanaweza kuingia',
                  'School users can sign in',
                ),
                value: _loginOk,
                onChanged: (v) => setState(() => _loginOk = v),
              ),
              if (!_loginOk) ...[
                const SizedBox(height: 8),
                _card(context, [
                  BoardTextField(
                    label: l.t('Sababu ya kuzuia', 'Suspension reason'),
                    controller: _suspend,
                    errorKey: 'suspension_reason',
                    maxLines: 3,
                  ),
                ]),
              ],
            ],
          ],
        ),
      );
    }

    return AppScreenScaffold(
      title: _isEdit
          ? l.t('Hariri shule', 'Edit school')
          : l.t('Sajili shule', 'Register school'),
      subtitle: l.t(
        'Hatua ${_step + 1} kati ya $_stepCount',
        'Step ${_step + 1} of $_stepCount',
      ),
      bottomBar: _loading || _error != null
          ? null
          : Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
              decoration: BoxDecoration(
                color: palette.card,
                border: Border(top: BorderSide(color: palette.border)),
              ),
              child: SafeArea(
                top: false,
                child: Row(
                  children: [
                    if (_step > 0) ...[
                      SizedBox(
                        height: 50,
                        width: 110,
                        child: OutlinedButton(
                          onPressed: _saving
                              ? null
                              : () => setState(() => _step -= 1),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.primary,
                            side: const BorderSide(color: AppColors.primary),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: Text(
                            l.t('Rudi', 'Back'),
                            style: const TextStyle(
                              fontFamily: 'Century Gothic',
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: SizedBox(
                        height: 50,
                        child: ElevatedButton(
                          onPressed: _saving
                              ? null
                              : () {
                                  if (_step < _stepCount - 1) {
                                    final e = _errorsForStep(_step, l);
                                    if (e.isNotEmpty) {
                                      setState(() => _errors = e);
                                      return;
                                    }
                                    setState(() {
                                      _errors = {};
                                      _step += 1;
                                    });
                                    return;
                                  }
                                  _save();
                                },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: _saving
                              ? const SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : Text(
                                  _step < _stepCount - 1
                                      ? l.t('Endelea', 'Next')
                                      : l.t('Hifadhi', 'Save'),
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
              ),
            ),
      body: body,
    );
  }
}
