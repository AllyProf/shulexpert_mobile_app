class ApiConfig {
  /// School Laravel app. Parent mobile routes live under `/api/v1`.
  /// Example: https://test.shulexpert.com/api/v1/parent/dashboard
  static const String serverRoot = 'https://test.shulexpert.com';

  static const String baseUrl = '$serverRoot/api/v1';

  static const Duration timeout = Duration(seconds: 30);
}
