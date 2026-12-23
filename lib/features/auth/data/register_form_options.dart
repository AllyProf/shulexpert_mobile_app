class SchoolTypeOption {
  final String key;
  final String label;
  final String icon;

  const SchoolTypeOption({
    required this.key,
    required this.label,
    required this.icon,
  });
}

class RegisterFormOptions {
  final bool registrationOpen;
  final List<String> regions;
  final Map<String, List<String>> districtsByRegion;
  final List<SchoolTypeOption> schoolTypes;

  const RegisterFormOptions({
    required this.registrationOpen,
    required this.regions,
    required this.districtsByRegion,
    required this.schoolTypes,
  });

  List<String> districtsFor(String? region) {
    if (region == null) return const [];
    return districtsByRegion[region] ?? const [];
  }

  factory RegisterFormOptions.demo() {
    return const RegisterFormOptions(
      registrationOpen: true,
      regions: ['Dar es Salaam', 'Arusha', 'Mwanza', 'Dodoma', 'Mbeya'],
      districtsByRegion: {
        'Dar es Salaam': [
          'Ilala',
          'Kinondoni',
          'Temeke',
          'Kigamboni',
          'Ubungo',
        ],
        'Arusha': ['Arusha City', 'Arumeru', 'Monduli', 'Karatu'],
        'Mwanza': ['Nyamagana', 'Ilemela', 'Magu', 'Misungwi'],
        'Dodoma': ['Dodoma City', 'Bahi', 'Chamwino', 'Kondoa'],
        'Mbeya': ['Mbeya City', 'Chunya', 'Mbarali', 'Rungwe'],
      },
      schoolTypes: [
        SchoolTypeOption(
          key: 'primary',
          label: 'Primary School',
          icon: 'school',
        ),
        SchoolTypeOption(
          key: 'secondary',
          label: 'Secondary School',
          icon: 'school',
        ),
        SchoolTypeOption(
          key: 'nursery',
          label: 'Nursery / Pre-school',
          icon: 'child_care',
        ),
        SchoolTypeOption(
          key: 'college',
          label: 'College / Institute',
          icon: 'account_balance',
        ),
      ],
    );
  }
}
