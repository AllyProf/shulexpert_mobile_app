/// Lets the HTTP layer tell the app about session-level problems without
/// depending on the auth provider (which depends on the HTTP layer).
class SessionEvents {
  /// A request with a valid-looking token was rejected with 401.
  static void Function()? onUnauthorized;

  /// The server answered 403 `password_change_required`.
  static void Function()? onPasswordChangeRequired;
}
