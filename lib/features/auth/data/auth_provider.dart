import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/api/app_busy.dart';
import '../../../core/api/session_events.dart';
import '../../../core/api/token_store.dart';
import '../../../core/capabilities/cap_module.dart';
import '../../../core/services/biometric_auth_service.dart';
import '../../../core/services/push_notifications.dart';
import '../../../core/services/system_alerts.dart';
import '../../../core/widgets/in_app_notifier.dart';
import '../../teacher/data/teacher_provider.dart' show DutyHomeBannerSession;
import 'auth_api.dart';
import 'login_problem.dart';
import 'saved_account.dart';
import 'user_role.dart';

/// Parent auth against the live school API.
class AuthProvider extends ChangeNotifier {
  final TokenStore tokenStore;
  final AuthApi authApi;
  final _store = SavedAccountStore();

  bool _isAuthenticated = false;
  bool _isLoading = false;
  bool _isBlocked = false;
  String? _errorMessage;
  LoginProblem? _loginProblem;
  String _userName = '';
  String _schoolName = '';
  String _email = '';
  String? _photo;
  UserRole _role = UserRole.parent;
  String _positionName = '';
  String _contextLabel = '';
  int? _parentId;
  int? _schoolId;
  int? _selectedStudentId;
  List<Map<String, dynamic>> _children = const [];
  bool _forcePasswordChange = false;
  List<CapModule> _modules = const [];
  List<String> _managementCategories = const [];
  bool _isTransportOfficer = false;
  bool _isHostelStaffFlag = false;
  bool _holdLoginRoute = false;
  Future<void>? _endingSession;
  Future<void>? _loggingOut;

  AuthProvider({required this.tokenStore, required this.authApi}) {
    SessionEvents.onUnauthorized = _handleUnauthorized;
    SessionEvents.onPasswordChangeRequired = _handlePasswordChangeRequired;
  }

  /// The server rejected our token (expired, revoked, password reset).
  Future<void> _handleUnauthorized() {
    final pending = _endingSession;
    if (pending != null) return pending;
    // A 401 that lands while the user is logging out is expected.
    if (!_isAuthenticated || _loggingOut != null) return Future.value();
    return _endingSession = _endSession().whenComplete(
      () => _endingSession = null,
    );
  }

  Future<void> _endSession() async {
    try {
      await BiometricAuthService.instance.clear();
    } catch (_) {}
    await _clearSession();
    notifyListeners();
    InAppNotifier.show(
      title: 'Session ended',
      message: 'Please sign in again.',
      route: '/login',
    );
  }

  /// Teacher still on the default password: the server blocks every
  /// endpoint except the change-password ones.
  Future<void> _handlePasswordChangeRequired() async {
    if (!_isAuthenticated || _forcePasswordChange) return;
    _forcePasswordChange = true;
    await _persistSession();
    notifyListeners();
  }

  bool get isAuthenticated => _isAuthenticated;
  bool get isLoading => _isLoading;
  bool get isBlocked => _isBlocked;
  String? get errorMessage => _errorMessage;

  /// Why the last sign-in was refused, when the reason is known.
  LoginProblem? get loginProblem => _loginProblem;
  String get userName => _userName;
  String get schoolName => _schoolName;
  String get email => _email;
  String? get photo => _photo;
  UserRole get role => _role;
  bool get isParent => _role == UserRole.parent;
  bool get isBoard => _role == UserRole.board;
  bool get isTeacher => _role == UserRole.teacher;
  bool get isWatchman => _role == UserRole.watchman;
  bool get isHostel => _role == UserRole.hostel;
  bool get isTransport => _role == UserRole.transport;
  bool get isStaff => _role == UserRole.staff;
  bool get isSuperAdmin => _role == UserRole.superAdmin;

  /// Keep `/login` mounted until the fingerprint prompt finishes.
  bool get holdLoginRoute => _holdLoginRoute;

  void setHoldLoginRoute(bool value) {
    _holdLoginRoute = value;
  }

  void releaseLoginRoute() {
    if (!_holdLoginRoute) return;
    _holdLoginRoute = false;
    notifyListeners();
  }

  /// Where this session should open after login.
  String get landingRoute {
    if (isSuperAdmin) return '/super-admin';
    if (isBoard) return '/board';
    if (isTeacher) return '/teacher';
    if (isWatchman) return '/watchman';
    if (isStaff) {
      final transport = canOpenScreen('transport');
      final hostel = canOpenScreen('hostel');
      // A dedicated Transport Officer opens their dashboard, not the tile picker.
      if (transport && !hostel) return '/transport';
      if (hostel && !transport) return '/hostel';
      return '/staff';
    }
    if (isHostel) return '/hostel';
    if (isTransport) return '/transport';
    return '/home';
  }

  List<CapModule> get modules => _modules;
  List<String> get managementCategories => _managementCategories;
  bool get isTransportOfficerFlag => _isTransportOfficer;
  bool get isHostelStaffFlag => _isHostelStaffFlag;

  /// Home tiles: assigned `modules[]`, plus Transport/Hostel flags if missing.
  List<CapModule> get assignedModules {
    final list = [..._modules];
    if (_isTransportOfficer && !list.any((m) => m.isTransport)) {
      list.add(
        CapModule.fallback(
          key: 'transport',
          label: 'Transport',
          apiPrefix: '/api/v1/transport',
        ),
      );
    }
    if (_isHostelStaffFlag && !list.any((m) => m.isHostel)) {
      list.add(
        CapModule.fallback(
          key: 'hostel',
          label: 'Hostel',
          apiPrefix: '/api/v1/hostel',
        ),
      );
    }
    return list;
  }

  bool canOpenScreen(String screen) {
    final k = screen.trim().toLowerCase();
    if (k == 'transport' && _isTransportOfficer) return true;
    if ((k == 'hostel' || k == 'accommodation') && _isHostelStaffFlag) {
      return true;
    }
    return assignedModules.any((m) => m.matches(screen));
  }

  void _applyCapabilities(Map<String, dynamic>? caps) {
    if (caps == null || caps.isEmpty) return;
    if (caps.containsKey('modules')) {
      _modules = CapModule.listFrom(caps['modules']);
    }
    if (caps.containsKey('management_permission_categories')) {
      _managementCategories =
          managementCategoriesFrom(caps['management_permission_categories']);
    }
    if (caps.containsKey('is_transport_officer')) {
      _isTransportOfficer = caps['is_transport_officer'] == true;
    }
    if (caps.containsKey('is_hostel_staff')) {
      _isHostelStaffFlag = caps['is_hostel_staff'] == true;
    }
    final roles = caps['roles'];
    if (roles is List && roles.isNotEmpty && roles.first is Map) {
      final name = '${(roles.first as Map)['name'] ?? ''}'.trim();
      if (name.isNotEmpty) {
        _positionName = name;
        _contextLabel = name;
      }
    }
  }

  /// True when the school requires the teacher to change the default password
  /// before using the app.
  bool get needsPasswordChange => _forcePasswordChange;
  String get positionName => _positionName;
  String get contextLabel => _contextLabel;
  int? get parentId => _parentId;
  int? get schoolId => _schoolId;
  int? get selectedStudentId => _selectedStudentId;
  List<Map<String, dynamic>> get children => _children;

  Future<void> bootstrap() async {
    // No silent auto-login on cold start. User must sign in again with
    // password or fingerprint after the app is closed.
    await PushNotifications.instance.preserveTokenAcrossLogout();
    await _clearSession();
    notifyListeners();
  }

  Future<SavedAccount?> loadSavedAccount() => _store.load();

  Future<void> clearSavedAccount() => _store.clear();

  Future<bool> login(
    String username,
    String password,
    String deviceName, {
    UserRole role = UserRole.parent,
    bool preferChangePassword = false,
  }) {
    return AppBusy.run(() async {
      try {
        return await _login(
          username,
          password,
          deviceName,
          preferChangePassword: preferChangePassword,
        );
      } finally {
        if (_isLoading) {
          _isLoading = false;
          notifyListeners();
        }
      }
    });
  }

  Future<bool> _login(
    String username,
    String password,
    String deviceName, {
    bool preferChangePassword = false,
  }) async {
    _isLoading = true;
    _errorMessage = null;
    _loginProblem = null;
    _isBlocked = false;
    notifyListeners();

    if (username.trim().isEmpty || password.isEmpty) {
      _isLoading = false;
      _errorMessage = 'Invalid credentials';
      notifyListeners();
      return false;
    }

    try {
      final res = await authApi.login(
        username: username.trim(),
        password: password,
        deviceName: deviceName,
      );
      final data = (res['data'] as Map?)?.cast<String, dynamic>() ?? {};
      final user = (data['user'] as Map?)?.cast<String, dynamic>() ?? {};
      final staff = (data['staff'] as Map?)?.cast<String, dynamic>() ?? {};
      final hostelRolesRaw = staff['hostel_roles'] ?? data['hostel_roles'];
      final hostelRoles = hostelRolesRaw is List
          ? hostelRolesRaw
              .map((e) => '$e'.trim())
              .where((e) => e.isNotEmpty)
              .toList()
          : <String>[];
      final userType = '${user['user_type'] ?? ''}'.toLowerCase();
      final loginCaps =
          (data['capabilities'] as Map?)?.cast<String, dynamic>() ?? {};
      final superAdminBlock =
          (data['super_admin'] as Map?)?.cast<String, dynamic>() ?? {};
      final isSuperAdmin =
          userType.contains('superadmin') ||
          userType.contains('super_admin') ||
          userType.replaceAll(' ', '') == 'superadmin' ||
          loginCaps['is_super_admin'] == true ||
          superAdminBlock.isNotEmpty;
      final isBoard = !isSuperAdmin && userType.contains('board');
      final isWatchman =
          !isSuperAdmin &&
          !isBoard &&
          (userType.contains('watchman') || data['watchmanID'] != null);
      final isTeacher =
          !isSuperAdmin &&
          !isBoard &&
          !isWatchman &&
          (userType.contains('teacher') ||
              (userType != 'parent' &&
                  userType != 'staff' &&
                  data['teacherID'] != null));
      final isStaffUser =
          !isSuperAdmin &&
          !isBoard &&
          !isWatchman &&
          !isTeacher &&
          (userType == 'staff' ||
              userType.contains('matron') ||
              userType.contains('patron') ||
              userType.contains('hostel') ||
              userType.contains('transport') ||
              staff.isNotEmpty ||
              loginCaps.isNotEmpty ||
              data['is_transport_officer'] == true ||
              data['is_hostel_staff'] == true ||
              staff['is_transport_officer'] == true ||
              staff['is_hostel_staff'] == true ||
              hostelRoles.isNotEmpty);
      if (userType.isNotEmpty &&
          userType != 'parent' &&
          !isSuperAdmin &&
          !isBoard &&
          !isTeacher &&
          !isWatchman &&
          !isStaffUser) {
        _isLoading = false;
        _loginProblem = LoginProblem.noAccess(userType);
        _errorMessage = _loginProblem!.message;
        notifyListeners();
        return false;
      }

      final token = '${data['token'] ?? ''}';
      if (token.isEmpty) {
        _isLoading = false;
        _errorMessage = 'Login succeeded but no token was returned';
        notifyListeners();
        return false;
      }

      await tokenStore.write(token);
      _schoolId = _asInt(data['schoolID']);
      _modules = const [];
      _managementCategories = const [];
      _isTransportOfficer =
          staff['is_transport_officer'] == true ||
          data['is_transport_officer'] == true ||
          loginCaps['is_transport_officer'] == true;
      _isHostelStaffFlag =
          staff['is_hostel_staff'] == true ||
          data['is_hostel_staff'] == true ||
          loginCaps['is_hostel_staff'] == true ||
          hostelRoles.isNotEmpty;
      _applyCapabilities(loginCaps);
      // SMS reset → prefer change-password before using the app.
      if (preferChangePassword) {
        _forcePasswordChange = true;
      }
      if (isSuperAdmin) {
        _role = UserRole.superAdmin;
        _parentId = null;
        _children = const [];
        _schoolId = _asInt(data['schoolID']);
        _userName =
            '${superAdminBlock['display_name'] ?? superAdminBlock['name'] ?? user['name'] ?? username.trim()}';
        _email =
            '${superAdminBlock['email'] ?? user['email'] ?? username.trim()}';
        _photo = null;
        _positionName =
            '${superAdminBlock['display_name'] ?? 'Super Administrator'}';
        _schoolName = 'ShuleXpert';
        _contextLabel = _positionName;
        _isAuthenticated = true;
        try {
          await _hydrateSuperAdminFromApi();
        } catch (_) {}
      } else if (isBoard) {
        _role = UserRole.board;
        final member =
            (data['board_member'] as Map?)?.cast<String, dynamic>() ?? {};
        final school = (data['school'] as Map?)?.cast<String, dynamic>() ?? {};
        _parentId = null;
        _userName = '${member['full_name'] ?? user['name'] ?? username.trim()}';
        _email = '${member['email'] ?? user['email'] ?? username.trim()}';
        _positionName = '${member['position_name'] ?? ''}';
        _schoolName = '${school['school_name'] ?? ''}';
        _photo = null;
        _children = const [];
        _contextLabel = _positionName;
        _isAuthenticated = true;
        try {
          await _hydrateBoardFromApi();
        } catch (_) {}
      } else if (isWatchman) {
        _role = UserRole.watchman;
        final watchman =
            (data['watchman'] as Map?)?.cast<String, dynamic>() ?? {};
        final school = (data['school'] as Map?)?.cast<String, dynamic>() ?? {};
        _parentId = null;
        _children = const [];
        _photo = null;
        _userName =
            '${watchman['full_name'] ?? user['name'] ?? username.trim()}';
        _email =
            '${watchman['phone_number'] ?? user['name'] ?? username.trim()}';
        _positionName = 'Watchman';
        _schoolName = '${school['school_name'] ?? school['name'] ?? ''}';
        _contextLabel = _positionName;
        _isAuthenticated = true;
        try {
          await _hydrateWatchmanFromApi();
        } catch (_) {}
      } else if (isStaffUser) {
        _role = UserRole.staff;
        final school = (data['school'] as Map?)?.cast<String, dynamic>() ?? {};
        _parentId = null;
        _children = const [];
        _photo = staff['photo']?.toString();
        _userName =
            '${staff['full_name'] ?? staff['name'] ?? user['name'] ?? username.trim()}';
        _email =
            '${staff['phone_number'] ?? staff['phone'] ?? staff['email'] ?? user['name'] ?? username.trim()}';
        _positionName = _positionName.isNotEmpty
            ? _positionName
            : (hostelRoles.isNotEmpty
                  ? hostelRoles.join(' / ')
                  : (_isTransportOfficer ? 'Transport Officer' : 'Staff'));
        _schoolName = '${school['school_name'] ?? school['name'] ?? ''}';
        _contextLabel = _positionName;
        _isAuthenticated = true;
        try {
          await _hydrateStaffFromApi();
        } catch (_) {}
      } else if (isTeacher) {
        _role = UserRole.teacher;
        _forcePasswordChange =
            preferChangePassword || data['force_password_change'] == true;
        final teacher =
            (data['teacher'] as Map?)?.cast<String, dynamic>() ?? {};
        _parentId = null;
        _children = const [];
        _userName =
            '${teacher['full_name'] ?? user['name'] ?? username.trim()}';
        _email = '${teacher['employee_number'] ?? username.trim()}';
        _photo = teacher['photo']?.toString();
        _positionName = '';
        _schoolName = '';
        _contextLabel = _email;
        _isAuthenticated = true;
        try {
          await _hydrateTeacherFromApi();
        } catch (_) {}
      } else {
        _role = UserRole.parent;
        _parentId = _asInt(data['parentID']);
        final parent = (data['parent'] as Map?)?.cast<String, dynamic>() ?? {};
        _userName = '${parent['full_name'] ?? user['name'] ?? username.trim()}';
        _email = '${parent['phone'] ?? user['name'] ?? username.trim()}';
        _photo = parent['photo']?.toString();
        _isAuthenticated = true;
        try {
          await _hydrateParentFromApi();
        } catch (_) {}
      }

      // The new token was rejected while the profile was loading.
      await _endingSession;
      if (!_isAuthenticated) {
        _errorMessage = friendlyError(
          const ApiException('', statusCode: 401),
        );
        return false;
      }

      await _persistSession();
      _isLoading = false;
      await _saveQuickLoginAccount();
      if (_role != UserRole.superAdmin) {
        SystemAlerts.instance
          ..setRole(_role)
          ..ingest(res);
        // ignore: unawaited_futures
        SystemAlerts.instance.refresh();
      }
      notifyListeners();
      // Register FCM after Bearer token is saved (fire-and-forget).
      // ignore: unawaited_futures
      PushNotifications.instance.registerWithBackend(
        appRole: _role == UserRole.superAdmin ? 'superadmin' : _role.storageKey,
        schoolId: _schoolId,
        deviceName: _role == UserRole.superAdmin
            ? 'SuperAdmin Android'
            : deviceName,
      );
      return true;
    } on ApiException catch (e) {
      _isLoading = false;
      _isAuthenticated = false;
      _isBlocked = e.statusCode == 429;
      _loginProblem = LoginProblem.from(e);
      _errorMessage = _loginProblem!.message;
      notifyListeners();
      return false;
    } catch (e) {
      _isLoading = false;
      _isAuthenticated = false;
      _errorMessage = friendlyError(e);
      notifyListeners();
      return false;
    }
  }

  Future<void> _hydrateBoardFromApi() async {
    final res = await authApi.boardProfile();
    final data = (res['data'] as Map?)?.cast<String, dynamic>() ?? res;
    final member = (data['member'] as Map?)?.cast<String, dynamic>() ?? {};
    final school = (data['school'] as Map?)?.cast<String, dynamic>() ?? {};
    _userName = '${member['full_name'] ?? _userName}';
    _email = '${member['email'] ?? _email}';
    _positionName = '${member['position_name'] ?? _positionName}';
    _schoolName = '${school['school_name'] ?? _schoolName}';
    _schoolId = _asInt(school['schoolID'] ?? member['schoolID']) ?? _schoolId;
    _contextLabel = _positionName;
  }

  Future<void> _hydrateWatchmanFromApi() async {
    Map<String, dynamic> res;
    try {
      res = await authApi.me();
    } catch (_) {
      res = {};
    }
    var data = (res['data'] as Map?)?.cast<String, dynamic>() ?? res;
    var watchman =
        (data['watchman'] as Map?)?.cast<String, dynamic>() ?? {};
    var school = (data['school'] as Map?)?.cast<String, dynamic>() ?? {};
    if (watchman.isEmpty) {
      try {
        final profile = await authApi.watchmanProfile();
        data = (profile['data'] as Map?)?.cast<String, dynamic>() ?? profile;
        watchman =
            (data['watchman'] as Map?)?.cast<String, dynamic>() ?? data;
        school = (data['school'] as Map?)?.cast<String, dynamic>() ?? school;
      } catch (_) {}
    }
    _userName = '${watchman['full_name'] ?? _userName}';
    _email = '${watchman['phone_number'] ?? watchman['email'] ?? _email}';
    _schoolName = '${school['school_name'] ?? school['name'] ?? _schoolName}';
    _schoolId =
        _asInt(school['schoolID'] ?? watchman['schoolID']) ?? _schoolId;
    _positionName = 'Watchman';
    _contextLabel = _positionName;
  }

  Future<void> _hydrateHostelFromApi() async {
    Map<String, dynamic> meRes = {};
    try {
      meRes = await authApi.me();
    } catch (_) {}
    final meData = (meRes['data'] as Map?)?.cast<String, dynamic>() ?? meRes;
    final staff = (meData['staff'] as Map?)?.cast<String, dynamic>() ?? {};
    final school = (meData['school'] as Map?)?.cast<String, dynamic>() ?? {};

    final dashRes = await authApi.hostelDashboard();
    final dashData =
        (dashRes['data'] as Map?)?.cast<String, dynamic>() ?? dashRes;
    final who = (dashData['who'] as Map?)?.cast<String, dynamic>() ?? {};
    final block = (dashData['block'] as Map?)?.cast<String, dynamic>() ?? {};
    final rolesRaw =
        block['my_roles'] ?? staff['hostel_roles'] ?? meData['hostel_roles'];
    final roles = rolesRaw is List
        ? rolesRaw.map((e) => '$e'.trim()).where((e) => e.isNotEmpty).toList()
        : <String>[];

    final name = '${who['name'] ?? staff['full_name'] ?? staff['name'] ?? ''}'
        .trim();
    if (name.isNotEmpty) _userName = name;
    final contact =
        '${staff['phone_number'] ?? staff['phone'] ?? staff['email'] ?? ''}'
            .trim();
    if (contact.isNotEmpty) _email = contact;
    final photo = staff['photo']?.toString().trim();
    if (photo != null && photo.isNotEmpty) _photo = photo;
    final schoolName = '${school['school_name'] ?? school['name'] ?? ''}'
        .trim();
    if (schoolName.isNotEmpty) _schoolName = schoolName;
    _schoolId =
        _asInt(who['schoolID'] ?? school['schoolID'] ?? staff['schoolID']) ??
        _schoolId;
    _positionName = roles.isNotEmpty
        ? roles.join(' / ')
        : (_positionName.isNotEmpty ? _positionName : 'Matron / Patron');
    _contextLabel = _positionName;
  }

  Future<void> _hydrateStaffFromApi() async {
    Map<String, dynamic> meRes = {};
    try {
      meRes = await authApi.me();
    } catch (_) {}
    final meData = (meRes['data'] as Map?)?.cast<String, dynamic>() ?? meRes;
    final staff = (meData['staff'] as Map?)?.cast<String, dynamic>() ?? {};
    final school = (meData['school'] as Map?)?.cast<String, dynamic>() ?? {};
    final caps =
        (meData['capabilities'] as Map?)?.cast<String, dynamic>() ?? meData;
    _applyCapabilities(caps);

    try {
      final capRes = await authApi.staffCapabilities();
      final capData =
          (capRes['data'] as Map?)?.cast<String, dynamic>() ?? capRes;
      _applyCapabilities(capData);
    } catch (_) {}

    final name = '${staff['full_name'] ?? staff['name'] ?? ''}'.trim();
    if (name.isNotEmpty) _userName = name;
    final contact =
        '${staff['phone_number'] ?? staff['phone'] ?? staff['email'] ?? ''}'
            .trim();
    if (contact.isNotEmpty) _email = contact;
    final photo = staff['photo']?.toString().trim();
    if (photo != null && photo.isNotEmpty) _photo = photo;
    final schoolName = '${school['school_name'] ?? school['name'] ?? ''}'
        .trim();
    if (schoolName.isNotEmpty) _schoolName = schoolName;
    _schoolId =
        _asInt(meData['schoolID'] ?? school['schoolID'] ?? staff['schoolID']) ??
        _schoolId;
    if (_positionName.isEmpty) {
      _positionName = _isTransportOfficer
          ? 'Transport Officer'
          : (_isHostelStaffFlag ? 'Matron / Patron' : 'Staff');
      _contextLabel = _positionName;
    }
    if (_isTransportOfficer) {
      try {
        await _hydrateTransportFromApi();
      } catch (_) {}
    } else if (_isHostelStaffFlag) {
      try {
        await _hydrateHostelFromApi();
      } catch (_) {}
    }
  }

  /// Reload assigned functions. Do not cache — admin can change roles anytime.
  Future<void> _hydrateSuperAdminFromApi() async {
    Map<String, dynamic> res = {};
    try {
      res = await authApi.me();
    } catch (_) {}
    final data = (res['data'] as Map?)?.cast<String, dynamic>() ?? res;
    final sa =
        (data['super_admin'] as Map?)?.cast<String, dynamic>() ?? {};
    final caps =
        (data['capabilities'] as Map?)?.cast<String, dynamic>() ?? {};
    _applyCapabilities(caps);
    try {
      final capRes = await authApi.superAdminCapabilities();
      final capData =
          (capRes['data'] as Map?)?.cast<String, dynamic>() ?? capRes;
      _applyCapabilities(capData);
    } catch (_) {}
    final name = '${sa['display_name'] ?? sa['name'] ?? ''}'.trim();
    if (name.isNotEmpty) {
      _userName = name;
      _positionName = name;
      _contextLabel = name;
    }
    final email = '${sa['email'] ?? ''}'.trim();
    if (email.isNotEmpty) _email = email;
    if (_schoolName.isEmpty) _schoolName = 'ShuleXpert';
  }

  Future<void> refreshCapabilities() async {
    if (!_isAuthenticated || isParent || isBoard) return;
    try {
      if (isSuperAdmin) {
        await _hydrateSuperAdminFromApi();
        notifyListeners();
        return;
      }
      if (isTeacher) {
        final res = await authApi.me();
        final data = (res['data'] as Map?)?.cast<String, dynamic>() ?? res;
        final caps =
            (data['capabilities'] as Map?)?.cast<String, dynamic>() ?? data;
        _applyCapabilities(caps);
        notifyListeners();
        return;
      }
      if (isWatchman) return;
      Map<String, dynamic> capData = {};
      try {
        final capRes = await authApi.staffCapabilities();
        capData = (capRes['data'] as Map?)?.cast<String, dynamic>() ?? capRes;
      } catch (_) {
        final me = await authApi.me();
        final data = (me['data'] as Map?)?.cast<String, dynamic>() ?? me;
        capData =
            (data['capabilities'] as Map?)?.cast<String, dynamic>() ?? data;
      }
      _applyCapabilities(capData);
      notifyListeners();
    } on ApiException {
      // ApiClient ends the session when the current token is rejected.
    }
  }

  Future<void> _hydrateTransportFromApi() async {
    Map<String, dynamic> meRes = {};
    try {
      meRes = await authApi.me();
    } catch (_) {}
    final meData = (meRes['data'] as Map?)?.cast<String, dynamic>() ?? meRes;
    final staff = (meData['staff'] as Map?)?.cast<String, dynamic>() ?? {};
    final school = (meData['school'] as Map?)?.cast<String, dynamic>() ?? {};

    // Verify token against transport dashboard.
    await authApi.transportDashboard();

    final name = '${staff['full_name'] ?? staff['name'] ?? ''}'.trim();
    if (name.isNotEmpty) _userName = name;
    final contact =
        '${staff['phone_number'] ?? staff['phone'] ?? staff['email'] ?? ''}'
            .trim();
    if (contact.isNotEmpty) _email = contact;
    final photo = staff['photo']?.toString().trim();
    if (photo != null && photo.isNotEmpty) _photo = photo;
    final schoolName = '${school['school_name'] ?? school['name'] ?? ''}'
        .trim();
    if (schoolName.isNotEmpty) _schoolName = schoolName;
    _schoolId =
        _asInt(school['schoolID'] ?? staff['schoolID']) ?? _schoolId;
    _positionName = 'Transport Officer';
    _contextLabel = _positionName;
  }

  /// Name, school and role label from `/auth/me` (which embeds the teacher
  /// capabilities). The menu flags themselves live in `TeacherProvider`.
  Future<void> _hydrateTeacherFromApi() async {
    final res = await authApi.me();
    final data = (res['data'] as Map?)?.cast<String, dynamic>() ?? res;
    final caps =
        (data['capabilities'] as Map?)?.cast<String, dynamic>() ?? data;
    final teacher =
        (caps['teacher'] as Map?)?.cast<String, dynamic>() ??
        (data['teacher'] as Map?)?.cast<String, dynamic>() ??
        {};
    final school =
        (caps['school'] as Map?)?.cast<String, dynamic>() ??
        (data['school'] as Map?)?.cast<String, dynamic>() ??
        {};
    _userName = '${teacher['full_name'] ?? _userName}';
    _email = '${teacher['employee_number'] ?? _email}';
    _photo = teacher['photo']?.toString() ?? _photo;
    _schoolName = '${school['name'] ?? school['school_name'] ?? _schoolName}';
    _schoolId = _asInt(school['schoolID'] ?? teacher['schoolID']) ?? _schoolId;

    _applyCapabilities(caps);
    final roles = caps['roles'];
    final firstRole = roles is List && roles.isNotEmpty && roles.first is Map
        ? '${(roles.first as Map)['name'] ?? ''}'
        : '';
    _positionName = firstRole.isNotEmpty
        ? firstRole
        : (caps['is_hod'] == true ? 'HOD' : 'Teacher');
    _contextLabel = _positionName;
  }

  /// Called after the teacher sets a new password.
  Future<void> clearForcePasswordChange() async {
    _forcePasswordChange = false;
    await _persistSession();
    notifyListeners();
  }

  /// Keep home avatar in sync after profile photo upload.
  Future<void> updatePhoto(String? url) async {
    final next = url?.trim();
    _photo = (next == null || next.isEmpty) ? null : next;
    await _persistSession();
    await _saveQuickLoginAccount();
    notifyListeners();
  }

  Future<void> _saveQuickLoginAccount() async {
    if (_email.trim().isEmpty) return;
    await _store.save(
      SavedAccount(
        email: _email,
        name: _userName,
        schoolName: _schoolName,
        logoUrl: _photo?.trim() ?? '',
      ),
    );
  }

  Future<void> _hydrateParentFromApi() async {
    Map<String, dynamic> res;
    try {
      res = await authApi.parentProfile();
    } catch (_) {
      res = await authApi.me();
    }
    final data = (res['data'] as Map?)?.cast<String, dynamic>() ?? res;
    final parent = (data['parent'] as Map?)?.cast<String, dynamic>() ?? data;
    final school = (data['school'] as Map?)?.cast<String, dynamic>() ?? {};
    final childrenRaw = data['children'];
    final children = childrenRaw is List
        ? childrenRaw
              .whereType<Map>()
              .map((e) => e.cast<String, dynamic>())
              .toList()
        : <Map<String, dynamic>>[];

    _userName = '${parent['full_name'] ?? parent['name'] ?? _userName}';
    _email = '${parent['phone'] ?? parent['email'] ?? _email}';
    _photo = parent['photo']?.toString() ?? _photo;
    _schoolName = '${school['school_name'] ?? school['name'] ?? _schoolName}';
    _parentId = _asInt(parent['parentID']) ?? _parentId;
    _schoolId = _asInt(school['schoolID'] ?? data['schoolID']) ?? _schoolId;
    _children = children;

    if (children.isNotEmpty) {
      final stillValid = children.any(
        (c) => _asInt(c['studentID']) == _selectedStudentId,
      );
      if (!stillValid) {
        _selectedStudentId = _asInt(children.first['studentID']);
      }
      final selected = children.firstWhere(
        (c) => _asInt(c['studentID']) == _selectedStudentId,
        orElse: () => children.first,
      );
      _contextLabel =
          '${selected['full_name'] ?? selected['first_name'] ?? ''}';
    } else {
      _contextLabel = '';
    }
  }

  Future<void> refreshParentProfile() async {
    if (!_isAuthenticated || _role != UserRole.parent) return;
    try {
      await _hydrateParentFromApi();
      await _persistSession();
      await _saveQuickLoginAccount();
      notifyListeners();
    } on ApiException {
      // ApiClient ends the session when the current token is rejected.
    }
  }

  Future<void> setSelectedChild(Map<String, dynamic> child) async {
    _selectedStudentId = _asInt(child['studentID']);
    _contextLabel = '${child['full_name'] ?? child['first_name'] ?? ''}';
    await _persistSession();
    notifyListeners();
  }

  Future<void> setContextLabel(String label) async {
    final match = _children.cast<Map<String, dynamic>?>().firstWhere(
      (c) => '${c?['full_name']}' == label,
      orElse: () => null,
    );
    if (match != null) {
      await setSelectedChild(match);
      return;
    }
    _contextLabel = label;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('session_context', label);
    notifyListeners();
  }

  Future<void> logout() {
    return _loggingOut ??= AppBusy.run(
      _logout,
    ).whenComplete(() => _loggingOut = null);
  }

  Future<void> _logout() async {
    // API bearer only. Never unregister / delete FCM — pushes must continue
    // while logged out or closed. Only PushNotifications.disableNotifications()
    // (user turns notifications off) may call /device-token/unregister.
    try {
      await authApi.logout();
    } catch (_) {}
    await PushNotifications.instance.preserveTokenAcrossLogout();
    await _clearSession();
    notifyListeners();
  }

  Future<void> _clearSession() async {
    _isAuthenticated = false;
    _isBlocked = false;
    _errorMessage = null;
    _loginProblem = null;
    _role = UserRole.parent;
    _positionName = '';
    _forcePasswordChange = false;
    _modules = const [];
    _managementCategories = const [];
    _isTransportOfficer = false;
    _isHostelStaffFlag = false;
    _children = const [];
    _selectedStudentId = null;
    _parentId = null;
    _schoolId = null;
    _photo = null;
    _userName = '';
    _schoolName = '';
    _email = '';
    _contextLabel = '';
    DutyHomeBannerSession.reset();
    SystemAlerts.instance.clear();
    // Clears the API Bearer token only — leaves SharedPreferences keys
    // `fcm_device_token` / `fcm_app_role` intact for offline pushes.
    await tokenStore.clear();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('session_active', false);
  }

  Future<void> _persistSession() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('session_active', true);
    await prefs.setString('session_name', _userName);
    await prefs.setString('session_school', _schoolName);
    await prefs.setString('session_email', _email);
    await prefs.setString('session_role', _role.storageKey);
    await prefs.setBool('session_force_pw', _forcePasswordChange);
    await prefs.setString('session_context', _contextLabel);
    if (_photo != null) {
      await prefs.setString('session_photo', _photo!);
    } else {
      await prefs.remove('session_photo');
    }
    if (_parentId != null) {
      await prefs.setInt('session_parent_id', _parentId!);
    }
    if (_schoolId != null) {
      await prefs.setInt('session_school_id', _schoolId!);
    }
    if (_selectedStudentId != null) {
      await prefs.setInt('session_student_id', _selectedStudentId!);
    } else {
      await prefs.remove('session_student_id');
    }
  }

  int? _asInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse('$value');
  }
}
