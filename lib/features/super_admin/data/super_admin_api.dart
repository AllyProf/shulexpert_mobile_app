import 'package:http/http.dart' as http;

import '../../../core/api/api_client.dart';

String normalizeSaPath(String raw) {
  var p = raw.trim();
  if (p.isEmpty) return p;
  if (p.startsWith('http://') || p.startsWith('https://')) {
    p = Uri.parse(p).path;
  }
  for (final pre in const ['/api/v1', 'api/v1']) {
    if (p.startsWith(pre)) {
      p = p.substring(pre.length);
      break;
    }
  }
  if (!p.startsWith('/')) p = '/$p';
  return p;
}

class SuperAdminApi {
  static const defaultPasswordSms =
      'HABARI, Account yako ipo tayari. LOGIN KWA username:{username} password:{password} shule:{school}. Login: https://shulexpert.com/login';

  final ApiClient client;

  SuperAdminApi(this.client);

  Future<Map<String, dynamic>> capabilities() =>
      client.get('/super-admin/capabilities');

  Future<Map<String, dynamic>> pushEvents() =>
      client.get('/super-admin/push-events');

  Future<Map<String, dynamic>> dashboard() =>
      client.get('/super-admin/dashboard');

  Future<Map<String, dynamic>> inquiries({
    int page = 1,
    int perPage = 20,
    String period = 'all',
    String status = 'all',
    String search = '',
    String? startDate,
    String? endDate,
  }) {
    return client.get(
      '/super-admin/customer-inquiries',
      query: {
        'page': '$page',
        'per_page': '$perPage',
        'period': period,
        'status': status,
        if (search.trim().isNotEmpty) 'search': search.trim(),
        if (startDate != null && startDate.isNotEmpty) 'start_date': startDate,
        if (endDate != null && endDate.isNotEmpty) 'end_date': endDate,
      },
    );
  }

  Future<Map<String, dynamic>> inquiry(int id) =>
      client.get('/super-admin/customer-inquiries/$id');

  Future<Map<String, dynamic>> markRead(int id) =>
      client.post('/super-admin/customer-inquiries/$id/read');

  Future<Map<String, dynamic>> notifications() =>
      client.get('/super-admin/customer-inquiries/notifications');

  Future<Map<String, dynamic>> registrationRequests({
    int page = 1,
    int perPage = 20,
    String status = 'pending',
    String search = '',
  }) {
    return client.get(
      '/super-admin/registration-requests',
      query: {
        'page': '$page',
        'per_page': '$perPage',
        'status': status,
        if (search.trim().isNotEmpty) 'search': search.trim(),
      },
    );
  }

  Future<Map<String, dynamic>> registrationRequest(int id) =>
      client.get('/super-admin/registration-requests/$id');

  Future<Map<String, dynamic>> verifyRegistration(
    int id, {
    String notes = '',
  }) {
    return client.post(
      '/super-admin/registration-requests/$id/verify',
      body: {if (notes.trim().isNotEmpty) 'admin_notes': notes.trim()},
    );
  }

  Future<Map<String, dynamic>> rejectRegistration(
    int id, {
    String notes = '',
  }) {
    return client.post(
      '/super-admin/registration-requests/$id/reject',
      body: {if (notes.trim().isNotEmpty) 'admin_notes': notes.trim()},
    );
  }

  Future<Map<String, dynamic>> registrationNotifications() =>
      client.get('/super-admin/registration-requests/notifications');

  Future<Map<String, dynamic>> releaseOtpBlock(int id) =>
      client.post('/super-admin/registration-otp-blocks/$id/release');

  Future<Map<String, dynamic>> systemLogs({
    int page = 1,
    int perPage = 20,
    String search = '',
    String? startDate,
    String? endDate,
  }) {
    return client.get(
      '/super-admin/system-logs',
      query: {
        'page': '$page',
        'per_page': '$perPage',
        if (search.trim().isNotEmpty) 'search': search.trim(),
        if (startDate != null && startDate.isNotEmpty) 'start_date': startDate,
        if (endDate != null && endDate.isNotEmpty) 'end_date': endDate,
      },
    );
  }

  Future<Map<String, dynamic>> systemLog(int id, {String? viewPath}) async {
    final custom = viewPath == null ? '' : normalizeSaPath(viewPath);
    if (custom.isNotEmpty) {
      try {
        return await client.get(custom);
      } catch (_) {}
    }
    return client.get('/super-admin/system-logs/$id');
  }

  Future<Map<String, dynamic>> loginLogs({
    int page = 1,
    int perPage = 20,
    String search = '',
    String? startDate,
    String? endDate,
  }) {
    return client.get(
      '/super-admin/login-logs',
      query: {
        'page': '$page',
        'per_page': '$perPage',
        if (search.trim().isNotEmpty) 'search': search.trim(),
        if (startDate != null && startDate.isNotEmpty) 'start_date': startDate,
        if (endDate != null && endDate.isNotEmpty) 'end_date': endDate,
      },
    );
  }

  Future<Map<String, dynamic>> visitors({
    int page = 1,
    int perPage = 20,
    String search = '',
  }) {
    return client.get(
      '/super-admin/system-logs/visitors',
      query: {
        'page': '$page',
        'per_page': '$perPage',
        if (search.trim().isNotEmpty) 'search': search.trim(),
      },
    );
  }

  Future<Map<String, dynamic>> visitorDetails(String ip) => client.get(
        '/super-admin/system-logs/visitors/details',
        query: {'ip_address': ip},
      );

  Future<Map<String, dynamic>> blockIp(String ip, {String reason = ''}) {
    return client.post(
      '/super-admin/system-logs/block-ip',
      body: {
        'ip_address': ip,
        if (reason.trim().isNotEmpty) 'reason': reason.trim(),
      },
    );
  }

  Future<Map<String, dynamic>> unblockIp(String ip) {
    return client.post(
      '/super-admin/system-logs/unblock-ip',
      body: {'ip_address': ip},
    );
  }

  Future<Map<String, dynamic>> setLoginPhotoCapture(bool enabled) {
    return client.post(
      '/super-admin/system-logs/login-photo-capture',
      body: {'enabled': enabled},
    );
  }

  Future<Map<String, dynamic>> userPasswordBootstrap() =>
      client.get('/super-admin/user-password');

  Future<Map<String, dynamic>> userPasswordUsers({
    required int schoolId,
    String userType = 'All',
  }) {
    return client.get(
      '/super-admin/user-password/users',
      query: {
        'schoolID': '$schoolId',
        'user_type': userType,
      },
    );
  }

  Future<Map<String, dynamic>> sendUserPasswordSms({
    required int schoolId,
    required String userType,
    required String username,
    required String phone,
    String message = '',
    String from = '',
  }) {
    return client.post(
      '/super-admin/user-password/send-sms',
      body: {
        'schoolID': schoolId,
        'user_type': userType,
        'username': username,
        'phone': phone,
        'message': message.trim().isEmpty
            ? defaultPasswordSms
            : message.trim(),
        if (from.trim().isNotEmpty) 'from': from.trim(),
      },
    );
  }

  Future<Map<String, dynamic>> alertsBootstrap() =>
      client.get('/super-admin/system-alerts');

  Future<Map<String, dynamic>> alertsMine() =>
      client.get('/super-admin/system-alerts/mine');

  Future<Map<String, dynamic>> alertOptions({
    required int schoolId,
    required String userType,
  }) {
    return client.get(
      '/super-admin/system-alerts/options',
      query: {
        'schoolID': '$schoolId',
        'user_type': userType,
      },
    );
  }

  Future<Map<String, dynamic>> alertsList({
    int? schoolId,
    String userType = '',
  }) {
    return client.get(
      '/super-admin/system-alerts/list',
      query: {
        if (schoolId != null) 'schoolID': '$schoolId',
        if (userType.trim().isNotEmpty && userType.trim() != 'All')
          'user_type': userType.trim(),
      },
    );
  }

  /// Spec: POST `/super-admin/system-alerts` JSON (no file) or multipart
  /// (banner). Omit `schoolID` when `all_schools` is true.
  String? _alertDateTime(String? raw, {bool endOfDay = false}) {
    final t = raw?.trim() ?? '';
    if (t.isEmpty) return null;
    if (t.contains('T')) return t;
    return endOfDay ? '${t}T23:59' : '${t}T00:00';
  }

  Map<String, dynamic> alertBody({
    int? schoolId,
    bool allSchools = false,
    List<int> excludeSchoolIds = const [],
    required String targetUserType,
    required bool appliesToAll,
    int? targetRoleId,
    int? targetProfessionId,
    required String alertType,
    required String message,
    bool isMarquee = false,
    bool isActive = true,
    bool isBold = false,
    bool showOnPublicSite = false,
    String? startsAt,
    String? endsAt,
  }) {
    final type = targetUserType.trim();
    final forcedAll = type == 'All' ||
        type == 'Admin' ||
        type == 'parent' ||
        allSchools;
    final all = forcedAll || appliesToAll;
    final start = _alertDateTime(startsAt);
    final end = _alertDateTime(endsAt, endOfDay: true);
    return {
      if (allSchools) 'all_schools': true,
      if (allSchools && excludeSchoolIds.isNotEmpty)
        'exclude_school_ids': excludeSchoolIds,
      if (!allSchools) 'schoolID': schoolId,
      'target_user_type': type,
      'alert_type': alertType,
      'message': message.trim(),
      'applies_to_all': all,
      if (!all && type == 'Teacher' && targetRoleId != null)
        'target_role_id': targetRoleId,
      if (!all &&
          type == 'Staff' &&
          (targetProfessionId ?? targetRoleId) != null)
        'target_profession_id': targetProfessionId ?? targetRoleId,
      'is_active': isActive,
      'is_marquee': isMarquee,
      'is_bold': isBold,
      'show_on_public_site': showOnPublicSite,
      if (start != null) 'starts_at': start,
      if (end != null) 'ends_at': end,
    };
  }

  Map<String, String> _alertFields(Map<String, dynamic> body) {
    final out = <String, String>{};
    for (final e in body.entries) {
      if (e.value == null) continue;
      if (e.value is List) {
        final list = e.value as List;
        for (var i = 0; i < list.length; i++) {
          final key = e.key == 'exclude_school_ids'
              ? 'exclude_school_ids[$i]'
              : '${e.key}[$i]';
          out[key] = '${list[i]}';
        }
        continue;
      }
      if (e.value is bool) {
        out[e.key] = e.value == true ? '1' : '0';
      } else {
        out[e.key] = '${e.value}';
      }
    }
    return out;
  }

  Future<Map<String, dynamic>> saveAlert({
    int? id,
    required Map<String, dynamic> body,
    String? bannerPath,
    String? mobileBannerPath,
    bool removeBanner = false,
    bool removeMobileBanner = false,
  }) async {
    final path = id == null
        ? '/super-admin/system-alerts'
        : '/super-admin/system-alerts/$id';
    final useMultipart = bannerPath != null ||
        mobileBannerPath != null ||
        (id != null && (removeBanner || removeMobileBanner));
    if (useMultipart) {
      final fields = _alertFields(body);
      if (removeBanner && bannerPath == null) {
        fields['remove_banner_image'] = '1';
      }
      if (removeMobileBanner && mobileBannerPath == null) {
        fields['remove_mobile_banner_image'] = '1';
      }
      return client.postMultipart(
        path,
        fields: fields,
        files: [
          if (bannerPath != null)
            await http.MultipartFile.fromPath(
              'banner_image',
              bannerPath,
              filename: bannerPath.split(RegExp(r'[/\\]')).last,
            ),
          if (mobileBannerPath != null)
            await http.MultipartFile.fromPath(
              'mobile_banner_image',
              mobileBannerPath,
              filename: mobileBannerPath.split(RegExp(r'[/\\]')).last,
            ),
        ],
      );
    }
    if (id == null) return client.post(path, body: body);
    return client.put(path, body: body);
  }

  Future<Map<String, dynamic>> createAlert(Map<String, dynamic> body) =>
      saveAlert(body: body);

  Future<Map<String, dynamic>> updateAlert(
    int id,
    Map<String, dynamic> body,
  ) =>
      saveAlert(id: id, body: body);

  Future<Map<String, dynamic>> toggleAlert(int id, {bool? isActive}) {
    return client.post(
      '/super-admin/system-alerts/$id/toggle',
      body: {
        if (isActive != null) 'is_active': isActive,
      },
    );
  }

  Future<Map<String, dynamic>> deleteAlert(int id) =>
      client.delete('/super-admin/system-alerts/$id');

  Future<Map<String, dynamic>> supportTickets({
    int page = 1,
    int perPage = 25,
    String status = '',
    String priority = '',
    String category = '',
    int? schoolId,
    String search = '',
  }) {
    return client.get(
      '/super-admin/support-tickets',
      query: {
        'page': '$page',
        'per_page': '$perPage',
        if (status.trim().isNotEmpty) 'status': status.trim(),
        if (priority.trim().isNotEmpty) 'priority': priority.trim(),
        if (category.trim().isNotEmpty) 'category': category.trim(),
        if (schoolId != null) 'schoolID': '$schoolId',
        if (search.trim().isNotEmpty) 'search': search.trim(),
      },
    );
  }

  Future<Map<String, dynamic>> supportTicketNotifications() =>
      client.get('/super-admin/support-tickets/notifications');

  Future<Map<String, dynamic>> supportTicket(int id, {String? viewPath}) async {
    final custom = viewPath == null ? '' : normalizeSaPath(viewPath);
    if (custom.isNotEmpty) {
      try {
        return await client.get(custom);
      } catch (_) {}
    }
    return client.get('/super-admin/support-tickets/$id');
  }

  Future<Map<String, dynamic>> replySupportTicket(
    int id, {
    required String message,
    String status = '',
    bool isInternal = false,
  }) {
    return client.post(
      '/super-admin/support-tickets/$id/reply',
      body: {
        'message': message.trim(),
        if (status.trim().isNotEmpty) 'status': status.trim(),
        'is_internal': isInternal,
      },
    );
  }

  Future<Map<String, dynamic>> setSupportTicketStatus(
    int id, {
    required String status,
  }) {
    return client.post(
      '/super-admin/support-tickets/$id/status',
      body: {'status': status},
    );
  }

  Future<Map<String, dynamic>> aiSettings() =>
      client.get('/super-admin/ai-settings');

  Future<Map<String, dynamic>> saveAiSettings(Map<String, dynamic> settings) =>
      client.post('/super-admin/ai-settings', body: settings);

  Future<Map<String, dynamic>> aiUsers({String search = ''}) => client.get(
    '/super-admin/ai-settings/users',
    query: {if (search.trim().isNotEmpty) 'search': search.trim()},
  );

  /// A null [dailyLimit] goes back to the limit of the person's group.
  Future<Map<String, dynamic>> saveAiUserLimit(int userId, int? dailyLimit) =>
      client.post(
        '/super-admin/ai-settings/users/$userId',
        body: {'daily_limit': dailyLimit},
      );

  Future<Map<String, dynamic>> aiRatings({
    required bool good,
    int page = 1,
  }) => client.get(
    '/super-admin/ai-settings/ratings',
    query: {'rating': good ? 'up' : 'down', 'page': '$page'},
  );

  Future<Map<String, dynamic>> markAiRatingChecked(int id) =>
      client.post('/super-admin/ai-settings/ratings/$id/checked');

  Future<Map<String, dynamic>> smsConfig({
    int page = 1,
    int perPage = 50,
    String month = '',
    String search = '',
    String smsEnabled = '',
    String environment = '',
  }) {
    return client.get(
      '/super-admin/sms-config',
      query: {
        'page': '$page',
        'per_page': '$perPage',
        if (month.trim().isNotEmpty) 'month': month.trim(),
        if (search.trim().isNotEmpty) 'search': search.trim(),
        if (smsEnabled.trim().isNotEmpty) 'sms_enabled': smsEnabled.trim(),
        if (environment.trim().isNotEmpty) 'environment': environment.trim(),
      },
    );
  }

  Future<Map<String, dynamic>> smsConfigSchool(
    int schoolId, {
    String month = '',
  }) {
    return client.get(
      '/super-admin/sms-config/$schoolId',
      query: {
        if (month.trim().isNotEmpty) 'month': month.trim(),
      },
    );
  }

  Future<Map<String, dynamic>> saveSmsConfig({
    required int schoolId,
    String senderId = '',
    required bool smsEnabled,
    int? yearlyQuota,
    bool unlimited = false,
  }) {
    return client.post(
      '/super-admin/sms-config',
      body: {
        'schoolID': schoolId,
        'senderID': senderId,
        'sms_enabled': smsEnabled,
        'unlimited': unlimited,
        if (!unlimited && yearlyQuota != null) 'sms_yearly_quota': yearlyQuota,
      },
    );
  }

  Future<Map<String, dynamic>> smsConfigHistory(
    int schoolId, {
    int? year,
  }) {
    return client.get(
      '/super-admin/sms-config/$schoolId/history',
      query: {
        if (year != null) 'year': '$year',
      },
    );
  }

  Future<Map<String, dynamic>> schools({
    int page = 1,
    int perPage = 20,
    String search = '',
    String environment = '',
    String status = '',
    String schoolType = '',
    String ownership = '',
    String smsEnabled = '',
    String blocked = '',
  }) {
    return client.get(
      '/super-admin/schools',
      query: {
        'page': '$page',
        'per_page': '$perPage',
        if (search.trim().isNotEmpty) 'search': search.trim(),
        if (environment.trim().isNotEmpty) 'environment': environment.trim(),
        if (status.trim().isNotEmpty) 'status': status.trim(),
        if (schoolType.trim().isNotEmpty) 'school_type': schoolType.trim(),
        if (ownership.trim().isNotEmpty) 'ownership': ownership.trim(),
        if (smsEnabled.trim().isNotEmpty) 'sms_enabled': smsEnabled.trim(),
        if (blocked.trim().isNotEmpty) 'blocked': blocked.trim(),
      },
    );
  }

  Future<Map<String, dynamic>> schoolForm() =>
      client.get('/super-admin/schools/form');

  Future<Map<String, dynamic>> school(int id) =>
      client.get('/super-admin/schools/$id');

  Map<String, String> _stringFields(Map<String, dynamic> body) {
    final out = <String, String>{};
    for (final e in body.entries) {
      if (e.value == null) continue;
      if (e.value is bool) {
        out[e.key] = e.value == true ? '1' : '0';
      } else if (e.value is List) {
        final list = e.value as List;
        for (var i = 0; i < list.length; i++) {
          final item = list[i];
          if (item is Map) {
            item.forEach((k, v) {
              if (v != null) out['${e.key}[$i][$k]'] = '$v';
            });
          } else {
            out['${e.key}[$i]'] = '$item';
          }
        }
      } else {
        out[e.key] = '${e.value}';
      }
    }
    return out;
  }

  Future<Map<String, dynamic>> saveSchool({
    int? id,
    required Map<String, dynamic> body,
    String? logoPath,
    String? stampPath,
    String? signaturePath,
    String? orgLogoPath,
  }) async {
    final path =
        id == null ? '/super-admin/schools' : '/super-admin/schools/$id';
    final files = <http.MultipartFile>[];
    Future<void> add(String field, String? filePath) async {
      if (filePath == null || filePath.isEmpty) return;
      files.add(
        await http.MultipartFile.fromPath(
          field,
          filePath,
          filename: filePath.split(RegExp(r'[/\\]')).last,
        ),
      );
    }

    await add('school_logo', logoPath);
    await add('school_stamp', stampPath);
    await add('school_signature', signaturePath);
    await add('organization_logo', orgLogoPath);
    if (files.isNotEmpty) {
      return client.postMultipart(
        path,
        fields: _stringFields(body),
        files: files,
      );
    }
    return client.post(path, body: body);
  }

  Future<Map<String, dynamic>> schoolFeatures(int id) =>
      client.get('/super-admin/schools/$id/features');

  Future<Map<String, dynamic>> saveSchoolFeatures(
    int id,
    Map<String, bool> features,
  ) {
    return client.post(
      '/super-admin/schools/$id/features',
      body: {'features': features},
    );
  }

  Future<Map<String, dynamic>> blockSchool(
    int id, {
    required String reason,
  }) {
    return client.post(
      '/super-admin/schools/$id/block',
      body: {'suspension_reason': reason.trim()},
    );
  }

  Future<Map<String, dynamic>> unblockSchool(int id) =>
      client.post('/super-admin/schools/$id/unblock');

  Future<Map<String, dynamic>> deleteSchool(int id) =>
      client.delete('/super-admin/schools/$id');

  Future<Map<String, dynamic>> uploadSchoolFile({
    required int id,
    required String kind,
    required String filePath,
  }) async {
    final field = kind == 'stamp'
        ? 'school_stamp'
        : kind == 'signature'
            ? 'school_signature'
            : 'school_logo';
    return client.postMultipart(
      '/super-admin/schools/$id/$kind',
      fields: const {},
      files: [
        await http.MultipartFile.fromPath(
          field,
          filePath,
          filename: filePath.split(RegExp(r'[/\\]')).last,
        ),
      ],
    );
  }

  Future<Map<String, dynamic>> bulkSchoolSms({required bool enabled}) {
    return client.post(
      '/super-admin/schools/bulk-sms',
      body: {'sms_enabled': enabled},
    );
  }
}
