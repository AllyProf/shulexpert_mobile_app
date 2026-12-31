class ApiConfig {
  /// School Laravel app. Parent mobile routes live under `/api/v1`.
  /// Example: https://shulexpert.com/api/v1/parent/dashboard
  /// Override for local testing with `--dart-define=SERVER_ROOT=http://host:port`.
  static const String serverRoot = String.fromEnvironment(
    'SERVER_ROOT',
    defaultValue: 'https://shulexpert.com',
  );

  static const String baseUrl = '$serverRoot/api/v1';

  static const Duration timeout = Duration(seconds: 30);
}
