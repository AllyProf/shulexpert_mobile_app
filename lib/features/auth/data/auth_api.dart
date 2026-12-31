import '../../../core/api/api_client.dart';

class AuthApi {
  final ApiClient client;

  AuthApi(this.client);

  Future<Map<String, dynamic>> login({
    required String username,
    required String password,
    required String deviceName,
  }) {
    return client.post(
      '/auth/login',
      auth: false,
      body: {
        'username': username,
        'password': password,
        'device_name': deviceName,
      },
    );
  }

  Future<Map<String, dynamic>> me() => client.get('/auth/me');

  Future<Map<String, dynamic>> staffCapabilities() =>
      client.get('/staff/capabilities');

  Future<Map<String, dynamic>> superAdminCapabilities() =>
      client.get('/super-admin/capabilities');

  Future<Map<String, dynamic>> boardProfile() => client.get('/board/profile');

  Future<Map<String, dynamic>> parentProfile() => client.get('/parent/profile');

  Future<Map<String, dynamic>> watchmanProfile() =>
      client.get('/watchman/profile');

  Future<Map<String, dynamic>> hostelDashboard() =>
      client.get('/hostel/dashboard');

  Future<Map<String, dynamic>> transportDashboard() =>
      client.get('/transport/dashboard');

  Future<Map<String, dynamic>> changePassword({
    required String currentPassword,
    required String password,
    required String confirmation,
  }) {
    return client.post(
      '/auth/password',
      body: {
        'current_password': currentPassword,
        'password': password,
        'password_confirmation': confirmation,
      },
    );
  }

  /// Step 1 — start identity challenge. No Bearer token.
  Future<Map<String, dynamic>> forgotPassword({required String username}) {
    return client.post(
      '/auth/forgot-password',
      auth: false,
      body: {'username': username.trim()},
    );
  }

  /// Step 1b — optional live check while answering (debounce ~400ms).
  Future<Map<String, dynamic>> forgotPasswordCheckAnswer({
    required String challengeToken,
    required String key,
    required String answer,
  }) {
    return client.post(
      '/auth/forgot-password/check-answer',
      auth: false,
      body: {
        'challenge_token': challengeToken,
        'key': key,
        'answer': answer,
      },
    );
  }

  /// Step 2 — submit both identity answers → OTP SMS.
  Future<Map<String, dynamic>> forgotPasswordVerifyIdentity({
    required String challengeToken,
    required Map<String, String> answers,
  }) {
    return client.post(
      '/auth/forgot-password/verify-identity',
      auth: false,
      body: {
        'challenge_token': challengeToken,
        'answers': answers,
      },
    );
  }

  /// Step 3 — verify SMS OTP.
  Future<Map<String, dynamic>> forgotPasswordVerifyOtp({
    required String otpToken,
    required String otp,
  }) {
    return client.post(
      '/auth/forgot-password/verify-otp',
      auth: false,
      body: {
        'otp_token': otpToken,
        'otp': otp.trim(),
      },
    );
  }

  /// Step 4 — set new password (revokes old mobile tokens).
  Future<Map<String, dynamic>> forgotPasswordSetPassword({
    required String resetToken,
    required String password,
    required String passwordConfirmation,
  }) {
    return client.post(
      '/auth/forgot-password/set-password',
      auth: false,
      body: {
        'reset_token': resetToken,
        'password': password,
        'password_confirmation': passwordConfirmation,
      },
    );
  }

  Future<Map<String, dynamic>> logout() => client.post('/auth/logout');
}
