import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:provider/provider.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_picker_sheet.dart';
import '../../../core/widgets/app_sheet_field.dart';
import '../../board/presentation/board_widgets.dart';
import '../data/transport_api.dart';

const transportGreen = Color(0xFF2E7D32);
const transportRed = Color(0xFFC62828);
const transportBlue = Color(0xFF1565C0);
const transportOrange = Color(0xFFEF6C00);
const transportTeal = Color(0xFF00897B);

int? transportInt(dynamic v) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  return int.tryParse('${v ?? ''}');
}

double? transportDouble(dynamic v) {
  if (v is double) return v;
  if (v is num) return v.toDouble();
  return double.tryParse('${v ?? ''}');
}

String transportTodayIso() {
  final n = DateTime.now();
  return '${n.year.toString().padLeft(4, '0')}-'
      '${n.month.toString().padLeft(2, '0')}-'
      '${n.day.toString().padLeft(2, '0')}';
}

Color transportStatusColor(String status) {
  final t = status.trim().toLowerCase();
  if (t.contains('active') ||
      t.contains('approv') ||
      t.contains('board') ||
      t.contains('open') ||
      t.contains('live') ||
      t.contains('complet') ||
      t.contains('on_bus') ||
      t.contains('on bus')) {
    return transportGreen;
  }
  if (t.contains('revok') ||
      t.contains('cancel') ||
      t.contains('inactiv') ||
      t.contains('suspend') ||
      t.contains('fail') ||
      t.contains('miss')) {
    return transportRed;
  }
  if (t.contains('alight') || t.contains('drop') || t.contains('return')) {
    return transportTeal;
  }
  if (t.contains('pend') || t.contains('wait') || t.contains('draft')) {
    return transportOrange;
  }
  return transportBlue;
}

IconData transportStatusIcon(String status) {
  final t = status.trim().toLowerCase();
  if (t.contains('active') ||
      t.contains('board') ||
      t.contains('complet') ||
      t.contains('open') ||
      t.contains('on_bus') ||
      t.contains('on bus')) {
    return Icons.check_circle_rounded;
  }
  if (t.contains('revok') ||
      t.contains('cancel') ||
      t.contains('inactiv') ||
      t.contains('suspend')) {
    return Icons.cancel_rounded;
  }
  if (t.contains('alight') || t.contains('drop')) {
    return Icons.logout_rounded;
  }
  return Icons.schedule_rounded;
}

String vehicleLabel(Map<String, dynamic> v) {
  final plate = s(v['plate_number'] ?? v['registration_number'] ?? v['plate']);
  final name = s(v['name'] ?? v['vehicle_name'] ?? v['label'] ?? v['model']);
  if (name.isNotEmpty && plate.isNotEmpty && !name.contains(plate)) {
    return '$name ($plate)';
  }
  return name.isNotEmpty ? name : (plate.isNotEmpty ? plate : 'Vehicle');
}

String routeLabel(Map<String, dynamic> r) {
  final name = s(r['name'] ?? r['route_name'] ?? r['title']);
  final code = s(r['code'] ?? r['route_code']);
  if (name.isNotEmpty && code.isNotEmpty && !name.contains(code)) {
    return '$name ($code)';
  }
  return name.isNotEmpty ? name : (code.isNotEmpty ? code : 'Route');
}

Future<String?> pickTransportDate(BuildContext context, String currentIso) async {
  final parsed = DateTime.tryParse(currentIso) ?? DateTime.now();
  final picked = await showDatePicker(
    context: context,
    initialDate: parsed,
    firstDate: DateTime(2020),
    lastDate: DateTime(2035),
  );
  if (picked == null) return null;
  return '${picked.year.toString().padLeft(4, '0')}-'
      '${picked.month.toString().padLeft(2, '0')}-'
      '${picked.day.toString().padLeft(2, '0')}';
}

/// Unified clean list card matching the ShuleXpert mobile standard:
/// 52x52 soft-tinted icon box | bold 1-line title, muted subtitle, colored status row | 3-dot action.
class TransportListCard extends StatelessWidget {
  final IconData leadingIcon;
  final Color leadingColor;
  final String title;
  final String subtitle;
  final String statusText;
  final Color statusColor;
  final IconData statusIcon;
  final VoidCallback onTap;

  const TransportListCard({
    super.key,
    required this.leadingIcon,
    this.leadingColor = AppColors.primary,
    required this.title,
    required this.subtitle,
    required this.statusText,
    required this.statusColor,
    required this.statusIcon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: palette.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: palette.border, width: 0.8),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 13, 6, 13),
            child: Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: leadingColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(leadingIcon, color: leadingColor, size: 24),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title.isEmpty ? '—' : title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Century Gothic',
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                          color: palette.text,
                          height: 1.2,
                        ),
                      ),
                      if (subtitle.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Century Gothic',
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            color: palette.muted,
                            height: 1.2,
                          ),
                        ),
                      ],
                      if (statusText.isNotEmpty) ...[
                        const SizedBox(height: 5),
                        Row(
                          children: [
                            Icon(statusIcon, size: 15, color: statusColor),
                            const SizedBox(width: 5),
                            Expanded(
                              child: Text(
                                statusText,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: 'Century Gothic',
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: statusColor,
                                  height: 1.2,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                IconButton(
                  onPressed: onTap,
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    Icons.more_vert_rounded,
                    color: palette.muted,
                    size: 20,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Clean structured detail bottom sheet (key-value card + optional action buttons).
Future<void> showTransportDetailSheet(
  BuildContext context, {
  required String sheetTitle,
  required String heading,
  required List<(String, String, Color?)> rows,
  List<Widget> actions = const [],
}) {
  final palette = context.palette;
  final visible = rows.where((r) => r.$2.trim().isNotEmpty).toList();

  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      final pad = MediaQuery.paddingOf(ctx).bottom;
      return Material(
        color: palette.sheet,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(ctx).height * 0.85,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 10),
              Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: palette.divider,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 10, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        sheetTitle,
                        style: TextStyle(
                          fontFamily: 'Century Gothic',
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: palette.text,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(ctx),
                      visualDensity: VisualDensity.compact,
                      icon: Icon(Icons.close_rounded, color: palette.muted),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(20, 6, 20, 20 + pad),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (heading.trim().isNotEmpty) ...[
                        Text(
                          heading,
                          style: TextStyle(
                            fontFamily: 'Century Gothic',
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: palette.text,
                            height: 1.35,
                          ),
                        ),
                        const SizedBox(height: 14),
                      ],
                      if (visible.isNotEmpty)
                        Container(
                          decoration: BoxDecoration(
                            color: palette.card,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: palette.border,
                              width: 0.8,
                            ),
                          ),
                          child: Column(
                            children: [
                              for (var i = 0; i < visible.length; i++) ...[
                                if (i > 0)
                                  Divider(
                                    height: 1,
                                    indent: 14,
                                    endIndent: 14,
                                    color: palette.border,
                                  ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 11,
                                  ),
                                  child: Row(
                                    children: [
                                      Text(
                                        visible[i].$1,
                                        style: TextStyle(
                                          fontFamily: 'Century Gothic',
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600,
                                          color: palette.muted,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Text(
                                          visible[i].$2,
                                          textAlign: TextAlign.end,
                                          style: TextStyle(
                                            fontFamily: 'Century Gothic',
                                            fontSize: 13,
                                            fontWeight: FontWeight.w800,
                                            color:
                                                visible[i].$3 ?? palette.text,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      if (actions.isNotEmpty) ...[
                        const SizedBox(height: 18),
                        ...actions,
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// Quick Boarding Sheet — supports BOTH QR Pass Code Scan (`POST /boarding/scan`)
/// and Student Search Manual Boarding (`GET /boarding/search` + `POST /boarding`).
Future<String?> showTransportBoardSheet(
  BuildContext context, {
  List<Map<String, dynamic>> vehicles = const [],
  int? initialVehicleId,
  int? tripId,
  String? initialDirection,
  String? title,
  String? submitLabel,
  bool simpleMode = false,
  bool confirmBeforeSubmit = false,
}) async {
  final api = context.read<TransportApi>();
  final l = context.read<LocaleProvider>();

  var vehicleList = vehicles;
  if (vehicleList.isEmpty) {
    try {
      final res = await api.vehicles();
      final data = asMap(res['data'] ?? res);
      vehicleList = asMaps(data['vehicles'] ?? data['items'] ?? res['data']);
    } catch (_) {}
  }
  if (!context.mounted) return null;

  var mode = 0; // 0 = QR Pass Code, 1 = Search Student
  int? vehicleId =
      initialVehicleId ??
      (vehicleList.isNotEmpty
          ? transportInt(
              vehicleList.first['vehicleID'] ??
                  vehicleList.first['transport_vehicle_id'] ??
                  vehicleList.first['id'],
            )
          : null);
  String? vehicleName = vehicleList.isNotEmpty
      ? vehicleLabel(
          vehicleList.firstWhere(
            (v) =>
                transportInt(
                  v['vehicleID'] ?? v['transport_vehicle_id'] ?? v['id'],
                ) ==
                vehicleId,
            orElse: () => vehicleList.first,
          ),
        )
      : null;

  var direction =
      (initialDirection != null &&
          (initialDirection == 'morning' ||
              initialDirection == 'evening' ||
              initialDirection == 'other'))
      ? initialDirection
      : (DateTime.now().hour < 12 ? 'morning' : 'evening');
  var eventType = 'board';
  final codeCtrl = TextEditingController();
  final notesCtrl = TextEditingController();
  String? rawQrPayload;
  bool verifyingPass = false;
  bool hasVerifiedPass = false;
  bool passValid = false;
  String? passErrorReason;
  Map<String, dynamic>? verifiedStudent;
  int? selectedRegistrationId;
  int? selectedStudentId;
  int? selectedTransportStudentId;
  String? selectedPassCode;
  String? selectedStudentName;
  var lastSearch = <Map<String, dynamic>>[];

  // Eligible students ("All" tab when tripId != null)
  bool eligibleLoading = false;
  bool eligibleLoaded = false;
  String? eligibleError;
  var eligibleList = <Map<String, dynamic>>[];
  final selectedEligibleIds = <int>{};

  Future<void> loadEligibleStudents(StateSetter set) async {
    if (tripId == null) return;
    set(() {
      eligibleLoading = true;
      eligibleError = null;
    });
    try {
      final res = await api.eligibleStudents(tripId, filter: 'paid');
      final d = asMap(res['data'] ?? res);
      final list = asMaps(d['students']);
      final validIds = <int>{
        for (final st in list)
          if (st['can_board'] == true &&
              transportInt(st['registration_id']) != null)
            transportInt(st['registration_id'])!,
      };
      set(() {
        eligibleList = list;
        selectedEligibleIds.removeWhere((id) => !validIds.contains(id));
        eligibleLoading = false;
        eligibleLoaded = true;
      });
    } catch (e) {
      set(() {
        eligibleLoading = false;
        eligibleLoaded = true;
        eligibleError = e.toString().replaceFirst('ApiException: ', '').trim();
      });
    }
  }

  String extractPassCode(String raw) {
    final trimmed = raw.trim();
    if (trimmed.startsWith('{') && trimmed.endsWith('}')) {
      try {
        final decoded = jsonDecode(trimmed);
        if (decoded is Map) {
          final pc = s(
            decoded['pass_code'] ?? decoded['code'] ?? decoded['qr_payload'],
          );
          if (pc.isNotEmpty) return pc;
        }
      } catch (_) {}
    }
    return trimmed;
  }

  Future<void> verifyPassCode(String raw, StateSetter set) async {
    final cleanCode = extractPassCode(raw);
    if (cleanCode.isEmpty) return;
    set(() {
      verifyingPass = true;
      hasVerifiedPass = false;
      passErrorReason = null;
      verifiedStudent = null;
    });
    try {
      final res = await api.verifyPass(
        passCode: cleanCode,
        tripId: tripId,
      );
      final data = asMap(res['data']);
      if (data.isEmpty) {
        set(() {
          verifyingPass = false;
          hasVerifiedPass = true;
          passValid = false;
          verifiedStudent = null;
          passErrorReason = s(res['message']).isNotEmpty
              ? s(res['message'])
              : l.t('Pass haijapatikana au si halali', 'Pass not found or invalid');
        });
        return;
      }
      final isActive = data['is_pass_active'] == true;
      final canAccept = data['can_accept'] == true;
      final alreadyBoarded = data['already_boarded'] == true;
      final reason = s(data['reason']);
      final returnedCode = s(data['pass_code']);
      if (returnedCode.isNotEmpty) {
        codeCtrl.text = returnedCode;
      }
      set(() {
        verifyingPass = false;
        hasVerifiedPass = true;
        passValid = isActive && canAccept;
        verifiedStudent = data;
        passErrorReason = (isActive && canAccept)
            ? null
            : (reason.isNotEmpty
                ? reason
                : alreadyBoarded
                    ? l.t(
                        'Mwanafunzi tayari amepanda safari hii',
                        'Student is already boarded on this trip',
                      )
                    : !isActive
                        ? l.t(
                            'Pass ya usafiri haifanyi kazi',
                            'Transport pass is inactive',
                          )
                        : s(res['message']).isNotEmpty
                            ? s(res['message'])
                            : l.t('Pass si halali', 'Pass is invalid'));
      });
    } catch (e) {
      final isNotFound = e is ApiException && e.statusCode == 404;
      final rawMsg = e.toString().replaceFirst('ApiException: ', '').trim();
      set(() {
        verifyingPass = false;
        hasVerifiedPass = true;
        passValid = false;
        verifiedStudent = null;
        passErrorReason = isNotFound
            ? l.t(
                'Pass haijapatikana au si halali',
                'Pass not found or invalid',
              )
            : (rawMsg.isNotEmpty
                ? rawMsg
                : l.t(
                    'Imeshindwa kuthibitisha pass',
                    'Could not verify pass',
                  ));
      });
    }
  }

  try {
    return await showFormSheet(
      context: context,
      title: title ?? l.t('Kupanda / Kushuka Basi', 'Log Boarding'),
      submitLabel: submitLabel ?? l.t('Hifadhi', 'Record'),
      fields: (ctx, set) {
        final palette = ctx.palette;
        Widget segChoice(
          String label,
          bool on,
          VoidCallback onTap, {
          Color active = AppColors.primary,
        }) {
          return Expanded(
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(10),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 9),
                decoration: BoxDecoration(
                  color: on ? active : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: on ? Colors.white : palette.muted,
                  ),
                ),
              ),
            ),
          );
        }

        return [
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: palette.chip,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                segChoice(
                  l.t('Kadi / QR Code', 'Pass / QR Code'),
                  mode == 0,
                  () => set(() => mode = 0),
                ),
                segChoice(
                  l.t('Tafuta Mwanafunzi', 'Search Student'),
                  mode == 1,
                  () => set(() => mode = 1),
                ),
                if (tripId != null)
                  segChoice(
                    l.t('Wote', 'All'),
                    mode == 2,
                    () {
                      set(() => mode = 2);
                      if (!eligibleLoaded && !eligibleLoading) {
                        loadEligibleStudents(set);
                      }
                    },
                  ),
              ],
            ),
          ),
          if (!simpleMode && vehicleList.isNotEmpty)
            AppSheetField(
              label: l.t('Gari / Basi', 'Vehicle'),
              value: vehicleName,
              placeholder: l.t('Chagua gari', 'Select vehicle'),
              icon: Icons.directions_bus_rounded,
              onTap: () async {
                final p = await showAppPickerSheet(
                  context: ctx,
                  title: l.t('Chagua Gari', 'Select Vehicle'),
                  options: [
                    for (final v in vehicleList)
                      AppPickerOption(
                        id: '${transportInt(v['vehicleID'] ?? v['transport_vehicle_id'] ?? v['id']) ?? ''}',
                        label: vehicleLabel(v),
                        subtitle: s(v['route_name'] ?? v['driver_name']),
                        icon: Icons.directions_bus_rounded,
                      ),
                  ],
                );
                if (p == null) return;
                set(() {
                  vehicleId = int.tryParse(p.id);
                  vehicleName = p.label;
                });
              },
            ),
          if (!simpleMode)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l.t('Mwelekeo', 'Direction'),
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: palette.muted,
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: palette.chip,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      segChoice(
                        l.t('Asubuhi', 'Morning'),
                        direction == 'morning',
                        () => set(() => direction = 'morning'),
                        active: transportBlue,
                      ),
                      segChoice(
                        l.t('Jioni', 'Evening'),
                        direction == 'evening',
                        () => set(() => direction = 'evening'),
                        active: transportBlue,
                      ),
                      segChoice(
                        l.t('Nyingine', 'Other'),
                        direction == 'other',
                        () => set(() => direction = 'other'),
                        active: transportBlue,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          if (!simpleMode)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l.t('Kitendo', 'Event'),
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: palette.muted,
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: palette.chip,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      segChoice(
                        l.t('Amepanda', 'Board'),
                        eventType == 'board',
                        () => set(() => eventType = 'board'),
                        active: transportGreen,
                      ),
                      segChoice(
                        l.t('Ameshuka', 'Alight'),
                        eventType == 'alight',
                        () => set(() => eventType = 'alight'),
                        active: transportOrange,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          if (mode == 0)
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '${l.t('Namba ya Pass / QR', 'Pass / QR Code')} *',
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: palette.muted,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: codeCtrl,
                        textInputAction: TextInputAction.search,
                        onSubmitted: (val) {
                          rawQrPayload = null;
                          verifyPassCode(val, set);
                        },
                        style: TextStyle(
                          fontFamily: 'Century Gothic',
                          fontSize: 14,
                          color: palette.text,
                        ),
                        decoration: InputDecoration(
                          hintText: l.t(
                            'Andika au skani pass',
                            'Enter or scan pass',
                          ),
                          hintStyle: TextStyle(
                            fontFamily: 'Century Gothic',
                            color: palette.muted,
                            fontSize: 13,
                          ),
                          filled: true,
                          fillColor: palette.chip,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 13,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(color: palette.border),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(color: palette.border),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(
                              color: AppColors.primary,
                              width: 1.4,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      height: 48,
                      child: FilledButton.icon(
                        onPressed: () async {
                          final scanned = await Navigator.of(ctx).push<String>(
                            MaterialPageRoute<String>(
                              builder: (_) => const _QrPassScannerPage(),
                            ),
                          );
                          if (scanned != null && scanned.trim().isNotEmpty) {
                            final raw = scanned.trim();
                            final clean = extractPassCode(raw);
                            rawQrPayload = raw;
                            set(() => codeCtrl.text = clean);
                            await verifyPassCode(raw, set);
                          }
                        },
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        icon: const Icon(
                          Icons.qr_code_scanner_rounded,
                          size: 18,
                        ),
                        label: Text(
                          l.t('Skani', 'Scan'),
                          style: const TextStyle(
                            fontFamily: 'Century Gothic',
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                if (verifyingPass) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: palette.chip,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: palette.border, width: 0.8),
                    ),
                    child: Row(
                      children: [
                        const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppColors.primary,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          l.t('Inathibitisha pass…', 'Verifying pass…'),
                          style: TextStyle(
                            fontFamily: 'Century Gothic',
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: palette.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ] else if (hasVerifiedPass) ...[
                  const SizedBox(height: 10),
                  _PassVerificationCard(
                    valid: passValid,
                    student: verifiedStudent,
                    errorReason: passErrorReason,
                  ),
                ],
              ],
            )
          else if (mode == 1)
            AppSheetField(
              label: '${l.t('Mwanafunzi', 'Student')} *',
              value: selectedStudentName,
              placeholder: l.t('Tafuta jina la mwanafunzi…', 'Search student name…'),
              icon: Icons.person_search_rounded,
              onTap: () async {
                final p = await showAsyncSearchPickerSheet(
                  context: ctx,
                  title: l.t('Tafuta Mwanafunzi', 'Search Student'),
                  searchHint: l.t('Jina au namba ya pass', 'Name or pass code'),
                  emptyHint: l.t(
                    'Andika angalau herufi 2',
                    'Type at least 2 characters',
                  ),
                  minChars: 2,
                  onSearch: (q) async {
                    final res = await api.searchStudents(q);
                    final d = asMap(res['data'] ?? res);
                    lastSearch = asMaps(
                      d['students'] ?? d['items'] ?? res['data'],
                    );
                    return [
                      for (var i = 0; i < lastSearch.length; i++)
                        AppPickerOption(
                          id: '$i',
                          label: s(
                            asMap(lastSearch[i]['student'])['name'] ??
                                lastSearch[i]['student_name'] ??
                                lastSearch[i]['full_name'] ??
                                lastSearch[i]['name'],
                          ),
                          subtitle: [
                            s(
                              lastSearch[i]['route_name'] ??
                                  asMap(lastSearch[i]['route'])['name'],
                            ),
                            s(lastSearch[i]['pickup_point_name']),
                            s(lastSearch[i]['pass_code']),
                          ].where((e) => e.isNotEmpty).join(' · '),
                          icon: Icons.person_outline_rounded,
                        ),
                    ];
                  },
                );
                if (p == null) return;
                final i = int.tryParse(p.id) ?? -1;
                if (i < 0 || i >= lastSearch.length) return;
                final st = lastSearch[i];
                set(() {
                  selectedStudentName = p.label;
                  selectedRegistrationId = transportInt(
                    st['registration_id'] ??
                        st['transport_student_id'] ??
                        st['id'],
                  );
                  selectedStudentId = transportInt(
                    st['studentID'] ?? st['student_id'],
                  );
                  selectedTransportStudentId = transportInt(
                    st['transport_student_id'] ?? st['registration_id'] ?? st['id'],
                  );
                  selectedPassCode = s(st['pass_code']).isEmpty
                      ? null
                      : s(st['pass_code']);
                });
              },
            )
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (eligibleLoading)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Center(
                      child: CircularProgressIndicator(
                        color: AppColors.primary,
                      ),
                    ),
                  )
                else if (eligibleError != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Column(
                      children: [
                        Text(
                          eligibleError!,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: 'Century Gothic',
                            fontSize: 12.5,
                            color: palette.muted,
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: () => loadEligibleStudents(set),
                          child: Text(l.t('Jaribu Tena', 'Retry')),
                        ),
                      ],
                    ),
                  )
                else if (eligibleList.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: Text(
                      l.t(
                        'Hakuna wanafunzi waliolipa kwenye njia hii.',
                        'No paid students found for this trip.',
                      ),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 12.5,
                        color: palette.muted,
                      ),
                    ),
                  )
                else ...[
                  Builder(
                    builder: (_) {
                      final boardableIds = <int>[
                        for (final st in eligibleList)
                          if (st['can_board'] == true &&
                              transportInt(st['registration_id']) != null)
                            transportInt(st['registration_id'])!,
                      ];
                      final allSelected =
                          boardableIds.isNotEmpty &&
                          boardableIds.every(selectedEligibleIds.contains);
                      return Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${boardableIds.length} ${l.t('tayari kupanda', 'ready to board')}',
                              style: TextStyle(
                                fontFamily: 'Century Gothic',
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: palette.muted,
                              ),
                            ),
                          ),
                          if (boardableIds.isNotEmpty)
                            TextButton(
                              onPressed: () => set(() {
                                if (allSelected) {
                                  selectedEligibleIds.clear();
                                } else {
                                  selectedEligibleIds
                                    ..clear()
                                    ..addAll(boardableIds);
                                }
                              }),
                              style: TextButton.styleFrom(
                                foregroundColor: AppColors.primary,
                                visualDensity: VisualDensity.compact,
                              ),
                              child: Text(
                                allSelected
                                    ? l.t('Ondoa Wote', 'Clear All')
                                    : l.t('Chagua Wote', 'Select All'),
                                style: const TextStyle(
                                  fontFamily: 'Century Gothic',
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 6),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 280),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: eligibleList.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 6),
                      itemBuilder: (_, i) {
                        final st = eligibleList[i];
                        final regId = transportInt(st['registration_id']);
                        final nested = asMap(st['student']);
                        final name = s(nested['name']).isNotEmpty
                            ? s(nested['name'])
                            : l.t('Mwanafunzi', 'Student');
                        final point = s(st['pickup_point']);
                        final alreadyBoarded = st['already_boarded'] == true;
                        final canBoard =
                            st['can_board'] == true && regId != null;
                        final checked =
                            regId != null &&
                            selectedEligibleIds.contains(regId);

                        return Material(
                          color: palette.chip,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: BorderSide(
                              color: alreadyBoarded
                                  ? transportGreen.withValues(alpha: 0.35)
                                  : checked
                                  ? AppColors.primary.withValues(alpha: 0.55)
                                  : palette.border,
                              width: checked ? 1.2 : 0.8,
                            ),
                          ),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: canBoard
                                ? () => set(() {
                                      if (checked) {
                                        selectedEligibleIds.remove(regId);
                                      } else {
                                        selectedEligibleIds.add(regId);
                                      }
                                    })
                                : null,
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(8, 8, 12, 8),
                              child: Row(
                                children: [
                                  if (canBoard)
                                    Checkbox(
                                      value: checked,
                                      activeColor: AppColors.primary,
                                      visualDensity: VisualDensity.compact,
                                      onChanged: (v) => set(() {
                                        if (v == true) {
                                          selectedEligibleIds.add(regId);
                                        } else {
                                          selectedEligibleIds.remove(regId);
                                        }
                                      }),
                                    )
                                  else
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                      ),
                                      child: Icon(
                                        Icons.check_circle_rounded,
                                        size: 20,
                                        color: transportGreen,
                                      ),
                                    ),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontFamily: 'Century Gothic',
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w800,
                                            color: palette.text,
                                          ),
                                        ),
                                        if (point.isNotEmpty) ...[
                                          const SizedBox(height: 2),
                                          Text(
                                            point,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontFamily: 'Century Gothic',
                                              fontSize: 11.5,
                                              color: palette.muted,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                  if (alreadyBoarded)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 9,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: transportGreen.withValues(
                                          alpha: 0.14,
                                        ),
                                        borderRadius: BorderRadius.circular(
                                          999,
                                        ),
                                      ),
                                      child: Text(
                                        l.t('Kwenye basi', 'On bus'),
                                        style: const TextStyle(
                                          fontFamily: 'Century Gothic',
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w800,
                                          color: transportGreen,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ],
            ),
          if (!simpleMode)
            BoardTextField(
              label: l.t('Maelezo (hiari)', 'Notes (optional)'),
              controller: notesCtrl,
              hint: l.t('Mfano: Amepokelewa kituoni', 'e.g. Accepted at pickup'),
            ),
        ];
      },
      onSubmit: () async {
        final notes = notesCtrl.text.trim();
        if (mode == 0) {
          final code = codeCtrl.text.trim();
          if (code.isEmpty) {
            throw FormError(
              l.t('Weka msimbo wa kadi', 'Please enter pass / QR code'),
            );
          }
          if (hasVerifiedPass && !passValid) {
            throw FormError(
              passErrorReason ??
                  l.t(
                    'Pass si halali au haiwezi kupokelewa',
                    'Pass is invalid or cannot be accepted',
                  ),
            );
          }
          final verifiedName = verifiedStudent != null
              ? s(
                  asMap(verifiedStudent!['student'])['name'] ??
                      verifiedStudent!['student_name'] ??
                      verifiedStudent!['full_name'] ??
                      verifiedStudent!['name'],
                )
              : '';
          if (confirmBeforeSubmit && context.mounted) {
            final label = verifiedName.isNotEmpty ? '$verifiedName ($code)' : code;
            final ok = await _confirmTransportAction(
              context,
              title: l.t('Thibitisha Kupokea', 'Confirm Accept Student'),
              message: l.t(
                'Pokea mwanafunzi $label kwenye basi?',
                'Accept student $label onto the bus?',
              ),
              confirmLabel: l.t('Ndiyo, Pokea', 'Yes, Accept'),
            );
            if (!ok) {
              throw FormError(l.t('Imeghairiwa', 'Cancelled'));
            }
          }
          final verifiedRegId = verifiedStudent != null
              ? transportInt(verifiedStudent!['registration_id'])
              : null;
          final Map<String, dynamic> res;
          if (verifiedRegId != null && tripId != null) {
            res = await api.logBoarding({
              'transport_trip_id': tripId,
              'registration_id': verifiedRegId,
              'event_type': eventType,
              'source': 'qr',
              'transport_vehicle_id': ?vehicleId,
              'direction': direction,
              if (notes.isNotEmpty) 'notes': notes,
            });
          } else {
            res = await api.scanBoarding(
              code: rawQrPayload ?? code,
              vehicleId: vehicleId,
              direction: direction,
              eventType: eventType,
              tripId: tripId,
              notes: notes.isEmpty ? null : notes,
            );
          }
          if (res['success'] == false) {
            throw FormError(
              s(res['message']).isEmpty ? s(res['error']) : s(res['message']),
            );
          }
          return s(res['message']).isEmpty
              ? l.t('Imerekodiwa', 'Student accepted')
              : s(res['message']);
        } else if (mode == 1) {
          if (selectedRegistrationId == null &&
              selectedStudentId == null &&
              selectedTransportStudentId == null &&
              selectedPassCode == null) {
            throw FormError(
              l.t('Chagua mwanafunzi', 'Please select a student'),
            );
          }
          if (confirmBeforeSubmit && context.mounted) {
            final label = selectedStudentName ?? selectedPassCode ?? '';
            final ok = await _confirmTransportAction(
              context,
              title: l.t('Thibitisha Kupokea', 'Confirm Accept Student'),
              message: l.t(
                'Thibitisha kumpokea $label kwenye basi?',
                'Confirm accepting $label onto the bus?',
              ),
              confirmLabel: l.t('Ndiyo, Pokea', 'Yes, Accept'),
            );
            if (!ok) {
              throw FormError(l.t('Imeghairiwa', 'Cancelled'));
            }
          }
          final res = await api.logBoarding({
            'registration_id': ?selectedRegistrationId,
            'pass_code': ?selectedPassCode,
            'studentID': ?selectedStudentId,
            'student_id': ?selectedStudentId,
            'transport_student_id': ?selectedTransportStudentId,
            'transport_vehicle_id': ?vehicleId,
            'vehicle_id': ?vehicleId,
            'transport_trip_id': ?tripId,
            'trip_id': ?tripId,
            'direction': direction,
            'event_type': eventType,
            'source': 'manual',
            if (notes.isNotEmpty) 'notes': notes,
          });
          if (res['success'] == false) {
            throw FormError(
              s(res['message']).isEmpty ? s(res['error']) : s(res['message']),
            );
          }
          return s(res['message']).isEmpty
              ? l.t('Imerekodiwa', 'Student accepted')
              : s(res['message']);
        } else {
          if (tripId == null) {
            throw FormError(l.t('Safari haijapatikana', 'Trip not found'));
          }
          final boardableCount = eligibleList
              .where((st) => st['can_board'] == true)
              .length;
          if (boardableCount == 0) {
            throw FormError(
              l.t(
                'Wanafunzi wote waliolipa tayari wamepanda',
                'All paid students are already on the bus',
              ),
            );
          }
          final useSelected = selectedEligibleIds.isNotEmpty;
          final count = useSelected ? selectedEligibleIds.length : boardableCount;
          if (confirmBeforeSubmit && context.mounted) {
            final ok = await _confirmTransportAction(
              context,
              title: useSelected
                  ? l.t('Pokea Waliochaguliwa', 'Accept Selected Students')
                  : l.t('Pokea Wote Waliolipa', 'Accept All Paid Students'),
              message: useSelected
                  ? l.t(
                      'Pokea wanafunzi $count waliochaguliwa kwenye basi?',
                      'Accept $count selected student(s) onto the bus?',
                    )
                  : l.t(
                      'Pokea wanafunzi wote $count waliolipa kwenye basi?',
                      'Accept all $count paid student(s) onto the bus?',
                    ),
              confirmLabel: l.t('Ndiyo, Pokea ($count)', 'Yes, Accept ($count)'),
            );
            if (!ok) {
              throw FormError(l.t('Imeghairiwa', 'Cancelled'));
            }
          }
          final res = await api.boardBulk(
            tripId,
            registrationIds: useSelected ? selectedEligibleIds.toList() : null,
            allPaid: !useSelected,
          );
          if (res['success'] == false) {
            throw FormError(
              s(res['message']).isEmpty ? s(res['error']) : s(res['message']),
            );
          }
          return s(res['message']).isEmpty
              ? l.t(
                  'Wanafunzi $count wamepokelewa',
                  '$count student(s) accepted onto the bus',
                )
              : s(res['message']);
        }
      },
    );
  } finally {
    // Wait for modal pop animation before disposing controllers.
    Future<void>.delayed(const Duration(milliseconds: 450), () {
      codeCtrl.dispose();
      notesCtrl.dispose();
    });
  }
}

/// Clean iOS-style centered confirmation dialog with hairline dividers and
/// equal-width side-by-side Cancel / Confirm actions.
Future<bool> showTransportConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  String? cancelLabel,
  Color confirmColor = AppColors.primary,
}) async {
  final l = context.read<LocaleProvider>();
  final res = await showDialog<bool>(
    context: context,
    useRootNavigator: true,
    builder: (ctx) {
      final palette = ctx.palette;
      final dividerColor = palette.border;
      return Dialog(
        backgroundColor: palette.sheet,
        elevation: 8,
        insetPadding: const EdgeInsets.symmetric(horizontal: 40),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: 'Century Gothic',
                      fontSize: 16.5,
                      fontWeight: FontWeight.w800,
                      color: palette.text,
                      height: 1.25,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    message,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: 'Century Gothic',
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                      color: palette.text.withValues(alpha: 0.85),
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
            Divider(height: 0.8, thickness: 0.8, color: dividerColor),
            SizedBox(
              height: 46,
              child: Row(
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: () => Navigator.of(ctx).pop(false),
                      child: Center(
                        child: Text(
                          cancelLabel ?? l.t('Ghairi', 'Cancel'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Century Gothic',
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                            color: palette.muted,
                          ),
                        ),
                      ),
                    ),
                  ),
                  VerticalDivider(
                    width: 0.8,
                    thickness: 0.8,
                    color: dividerColor,
                  ),
                  Expanded(
                    child: InkWell(
                      onTap: () => Navigator.of(ctx).pop(true),
                      child: Center(
                        child: Text(
                          confirmLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Century Gothic',
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: confirmColor,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
  return res == true;
}

Future<bool> _confirmTransportAction(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
}) => showTransportConfirmDialog(
  context,
  title: title,
  message: message,
  confirmLabel: confirmLabel,
);

class _PassVerificationCard extends StatelessWidget {
  final bool valid;
  final Map<String, dynamic>? student;
  final String? errorReason;

  const _PassVerificationCard({
    required this.valid,
    required this.student,
    required this.errorReason,
  });

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;
    final tone = valid ? transportGreen : transportRed;

    final st = student ?? const {};
    final nested = asMap(st['student']);
    final name = s(
      nested['name'] ??
          st['student_name'] ??
          st['full_name'] ??
          st['name'],
    );
    final adm = s(nested['admission_number'] ?? st['admission_number']);
    final routeMap = asMap(st['route']);
    final routeName = s(routeMap['name'] ?? st['route_name']);
    final routeCode = s(routeMap['code']);
    final route = routeName.isNotEmpty && routeCode.isNotEmpty
        ? '$routeName ($routeCode)'
        : (routeName.isNotEmpty ? routeName : routeCode);
    final pickup = s(
      asMap(st['pickup_point'])['name'] ?? st['pickup_point_name'],
    );
    final passStatus = s(st['pass_status'] ?? st['status']);
    final paymentStatus = s(
      st['payment_status'] ?? st['registration_status'],
    );

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: tone.withValues(alpha: palette.isDark ? 0.16 : 0.08),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: tone.withValues(alpha: 0.45), width: 1.1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                valid ? Icons.verified_rounded : Icons.cancel_rounded,
                color: tone,
                size: 19,
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  valid
                      ? l.t('PASS HALALI', 'VALID PASS')
                      : l.t('PASS SI HALALI', 'INVALID PASS'),
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 12.5,
                    fontWeight: FontWeight.w900,
                    color: tone,
                  ),
                ),
              ),
              if (passStatus.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: tone.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    passStatus,
                    style: TextStyle(
                      fontFamily: 'Century Gothic',
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      color: tone,
                    ),
                  ),
                ),
            ],
          ),
          if (name.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              name,
              style: TextStyle(
                fontFamily: 'Century Gothic',
                fontSize: 14.5,
                fontWeight: FontWeight.w800,
                color: palette.text,
              ),
            ),
          ],
          if (adm.isNotEmpty || route.isNotEmpty || pickup.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(
              [
                if (adm.isNotEmpty) adm,
                if (route.isNotEmpty) route,
                if (pickup.isNotEmpty) pickup,
                if (paymentStatus.isNotEmpty) paymentStatus,
              ].join(' · '),
              style: TextStyle(
                fontFamily: 'Century Gothic',
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: palette.muted,
              ),
            ),
          ],
          if (errorReason != null && errorReason!.isNotEmpty) ...[
            const SizedBox(height: 5),
            Text(
              errorReason!,
              style: TextStyle(
                fontFamily: 'Century Gothic',
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: tone,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Full-screen live camera QR scanner for transport student passes.
class _QrPassScannerPage extends StatefulWidget {
  const _QrPassScannerPage();

  @override
  State<_QrPassScannerPage> createState() => _QrPassScannerPageState();
}

class _QrPassScannerPageState extends State<_QrPassScannerPage> {
  final MobileScannerController _controller = MobileScannerController(
    detectionSpeed: DetectionSpeed.noDuplicates,
  );
  bool _captured = false;
  bool _torchOn = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_captured) return;
    for (final barcode in capture.barcodes) {
      final raw = barcode.rawValue?.trim();
      if (raw != null && raw.isNotEmpty) {
        _captured = true;
        Navigator.of(context).pop(raw);
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(
          l.t('Skani Kadi ya QR', 'Scan QR Pass'),
          style: const TextStyle(
            fontFamily: 'Century Gothic',
            fontWeight: FontWeight.w800,
            fontSize: 17,
            color: Colors.white,
          ),
        ),
        actions: [
          IconButton(
            tooltip: l.t('Tochi', 'Flash'),
            onPressed: () async {
              await _controller.toggleTorch();
              if (mounted) setState(() => _torchOn = !_torchOn);
            },
            icon: Icon(
              _torchOn ? Icons.flash_on_rounded : Icons.flash_off_rounded,
              color: Colors.white,
            ),
          ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          MobileScanner(
            controller: _controller,
            onDetect: _onDetect,
          ),
          IgnorePointer(
            child: Center(
              child: Container(
                width: 240,
                height: 240,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Colors.white, width: 3),
                ),
              ),
            ),
          ),
          Positioned(
            left: 24,
            right: 24,
            bottom: 42,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                l.t(
                  'Elekeza kamera kwenye msimbo wa QR wa mwanafunzi',
                  'Point the camera at the student QR pass',
                ),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: 'Century Gothic',
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
