enum UserRole {
  teacher,
  parent,
  academic,
  board,
  watchman,
  hostel,
  transport,
  staff,
  superAdmin,
}

extension UserRoleX on UserRole {
  String get storageKey => name;

  String labelSw() {
    switch (this) {
      case UserRole.teacher:
        return 'Mwalimu';
      case UserRole.parent:
        return 'Mzazi';
      case UserRole.academic:
        return 'Academic';
      case UserRole.board:
        return 'Mjumbe wa Bodi';
      case UserRole.watchman:
        return 'Watchman';
      case UserRole.hostel:
        return 'Matron / Patron';
      case UserRole.transport:
        return 'Afisa Usafiri';
      case UserRole.staff:
        return 'Mfanyakazi';
      case UserRole.superAdmin:
        return 'Msimamizi mkuu';
    }
  }

  String labelEn() {
    switch (this) {
      case UserRole.teacher:
        return 'Teacher';
      case UserRole.parent:
        return 'Parent';
      case UserRole.academic:
        return 'Academic';
      case UserRole.board:
        return 'Board member';
      case UserRole.watchman:
        return 'Watchman';
      case UserRole.hostel:
        return 'Matron / Patron';
      case UserRole.transport:
        return 'Transport Officer';
      case UserRole.staff:
        return 'Staff';
      case UserRole.superAdmin:
        return 'Super Administrator';
    }
  }

  static UserRole fromStorage(String? raw) {
    return UserRole.values.firstWhere(
      (r) => r.name == raw,
      orElse: () => UserRole.parent,
    );
  }
}
