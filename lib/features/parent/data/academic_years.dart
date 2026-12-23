import 'parent_api.dart';

/// Parse `data.options[]` exactly as the website year cards — no invented years.
List<Map<String, dynamic>> parseAcademicYears(Map<String, dynamic> res) {
  final data = (res['data'] as Map?)?.cast<String, dynamic>() ?? res;
  final raw = data['options'] ?? res['options'];
  if (raw is! List) return const [];
  final years = raw
      .whereType<Map>()
      .map((e) => e.cast<String, dynamic>())
      .toList();
  return dedupeAcademicYears(years);
}

/// Drop duplicate year cards (same id / calendar / label).
List<Map<String, dynamic>> dedupeAcademicYears(
  List<Map<String, dynamic>> years,
) {
  final seen = <String>{};
  final out = <Map<String, dynamic>>[];
  for (final y in years) {
    final key = [
      academicYearId(y) ?? '',
      academicYearCalendar(y),
      academicYearLabel(y),
    ].join('|');
    if (seen.add(key)) out.add(y);
  }
  return out;
}

/// Text shown on the year card (e.g. `2026` or `2025/2026`).
String academicYearLabel(Map<String, dynamic> year) {
  final label = '${year['label'] ?? ''}'.trim();
  if (label.isNotEmpty) return label;
  final short = '${year['short_label'] ?? ''}'.trim();
  if (short.isNotEmpty) return short;
  return academicYearCalendar(year);
}

/// `calendar_year` used by website / payments / results `year` query.
String academicYearCalendar(Map<String, dynamic> year) {
  final calendar = '${year['calendar_year'] ?? ''}'.trim();
  if (calendar.isNotEmpty && calendar != 'null') return calendar;
  final label = '${year['label'] ?? ''}'.trim();
  if (label.isNotEmpty) return label;
  return '';
}

String? academicYearId(Map<String, dynamic> year) {
  final id = '${year['academic_yearID'] ?? ''}'.trim();
  if (id.isEmpty || id == 'null') return null;
  return id;
}

/// Prefer calendar year for payment/fee filters (API examples use `2026`).
String academicYearQueryValue(Map<String, dynamic> year) {
  final calendar = academicYearCalendar(year);
  if (calendar.isNotEmpty) return calendar;
  return academicYearLabel(year);
}

Map<String, dynamic>? selectedAcademicYear(List<Map<String, dynamic>> years) {
  for (final y in years) {
    if (y['is_selected'] == true || y['selected'] == true) return y;
  }
  return years.isNotEmpty ? years.first : null;
}

Future<List<Map<String, dynamic>>> loadAcademicYears(
  ParentApi api, {
  int? studentId,
}) async {
  final res = await api.academicYears(studentId: studentId);
  return parseAcademicYears(res);
}
