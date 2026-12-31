import '../../../core/api/api_exception.dart';

enum LoginProblemKind {
  wrongDetails,
  tooManyTries,
  noAccess,
  inactive,
  suspended,
  notLinked,
  other,
}

/// Why a sign-in was refused, in words the user can act on.
class LoginProblem {
  final LoginProblemKind kind;
  final String title;
  final String message;

  const LoginProblem(this.kind, this.title, this.message);

  /// The details were right but this account may not use the app. These need
  /// the school's help, so they are explained in a dialog, not a short toast.
  bool get isAccessDenied => switch (kind) {
    LoginProblemKind.noAccess ||
    LoginProblemKind.inactive ||
    LoginProblemKind.suspended ||
    LoginProblemKind.notLinked => true,
    _ => false,
  };

  factory LoginProblem.noAccess([String userType = '']) {
    final title = _t('Huna ruhusa ya kuingia', 'No access for your role');
    if (userType.trim().toLowerCase() == 'admin') {
      return LoginProblem(
        LoginProblemKind.noAccess,
        title,
        _t(
          'Akaunti ya msimamizi wa shule haitumiki kwenye app hii. Tafadhali ingia kupitia tovuti ya ShuleXpert.',
          'School admin accounts can’t be used in this app. Please sign in on the ShuleXpert website.',
        ),
      );
    }
    return LoginProblem(
      LoginProblemKind.noAccess,
      title,
      _t(
        'Wadhifa wako hauna ruhusa ya kutumia app hii. Wasiliana na uongozi wa shule yako.',
        'Your role does not have access to this app. Please contact your school administrator.',
      ),
    );
  }

  factory LoginProblem.from(Object error) {
    if (error is! ApiException || error.statusCode == null) {
      return _other(friendlyError(error));
    }
    final text = error.message.trim();
    final lower = text.toLowerCase();
    switch (error.statusCode) {
      case 429:
        final seconds = RegExp(r'\d+').firstMatch(text)?.group(0);
        return LoginProblem(
          LoginProblemKind.tooManyTries,
          _t('Umejaribu mara nyingi', 'Too many attempts'),
          seconds == null
              ? _t(
                  'Umejaribu mara nyingi. Subiri kidogo kisha ujaribu tena.',
                  'Too many attempts. Please wait a moment and try again.',
                )
              : _t(
                  'Umejaribu mara nyingi. Jaribu tena baada ya sekunde $seconds.',
                  'Too many attempts. Try again in $seconds seconds.',
                ),
        );
      case 403:
        if (lower.contains('imesitishwa') || lower.contains('suspend')) {
          return _suspended(text);
        }
        if (lower.contains('not active') || lower.contains('inactive')) {
          return LoginProblem(
            LoginProblemKind.inactive,
            _t('Akaunti haijawashwa', 'Account not active'),
            _t(
              'Akaunti yako haitumiki kwa sasa. Wasiliana na uongozi wa shule yako ili iwashwe.',
              'Your account is not active right now. Please ask your school administrator to activate it.',
            ),
          );
        }
        if (RegExp('access|permission|allowed|role').hasMatch(lower)) {
          return LoginProblem.noAccess();
        }
      case 404:
        return LoginProblem(
          LoginProblemKind.notLinked,
          _t('Akaunti haijaunganishwa', 'Account not linked'),
          _t(
            'Akaunti yako haijaunganishwa na taarifa za shule. Wasiliana na uongozi wa shule yako.',
            'Your account is not linked to a school record. Please contact your school administrator.',
          ),
        );
      case 400:
        if (lower.contains('user type')) return LoginProblem.noAccess();
      case 401:
        if (lower.contains('incorrect')) {
          return LoginProblem(
            LoginProblemKind.wrongDetails,
            _t('Taarifa si sahihi', 'Wrong details'),
            _t(
              'Jina la mtumiaji au nenosiri si sahihi.',
              'Incorrect username or password.',
            ),
          );
        }
    }
    return _other(text.isEmpty ? friendlyError(error) : text);
  }

  static LoginProblem _other(String message) => LoginProblem(
    LoginProblemKind.other,
    _t('Imeshindwa kuingia', 'Could not sign in'),
    message,
  );

  static LoginProblem _suspended(String text) {
    final at = text.indexOf(':');
    var reason = at < 0 ? '' : text.substring(at + 1).trim();
    if (reason.toLowerCase().startsWith('no reason provided')) reason = '';
    final base = _t(
      'Huduma ya shule yako imesitishwa kwa sasa. Wasiliana na uongozi wa shule.',
      'Your school’s service is suspended for now. Please contact the school.',
    );
    return LoginProblem(
      LoginProblemKind.suspended,
      _t('Huduma imesitishwa', 'Service suspended'),
      reason.isEmpty ? base : '$base\n\n${_t('Sababu', 'Reason')}: $reason',
    );
  }
}

String _t(String sw, String en) => errorLangResolver() == 'sw' ? sw : en;
