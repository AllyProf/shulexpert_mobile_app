import 'package:flutter/material.dart';

import '../../../core/widgets/skeleton.dart';

import 'package:provider/provider.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_picker_sheet.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import '../../../core/widgets/countdown.dart';
import '../../../core/widgets/paginated_list.dart';
import '../../../core/widgets/phone_network_badge.dart';

Map<String, dynamic> asMap(dynamic v) =>
    v is Map ? v.cast<String, dynamic>() : <String, dynamic>{};

List<Map<String, dynamic>> asMaps(dynamic v) => v is List
    ? v.whereType<Map>().map((e) => e.cast<String, dynamic>()).toList()
    : <Map<String, dynamic>>[];

int? asInt(dynamic v) {
  if (v == null) return null;
  if (v is int) return v;
  if (v is num) return v.toInt();
  return int.tryParse('$v');
}

String s(dynamic v) => v == null ? '' : '$v'.trim();

/// Error shown to the user as-is (validation) without leaving the form.
class FormError implements Exception {
  final String message;
  final String? field;
  final Map<String, String> fields;
  const FormError(
    this.message, {
    this.field,
    this.fields = const {},
  });
}

Map<String, String> formFieldErrors(Object error) {
  if (error is FormError) {
    return {
      if (error.field != null && error.field!.trim().isNotEmpty)
        error.field!: error.message,
      ...error.fields,
    };
  }
  if (error is ApiException) {
    final bag = error.errors;
    if (bag == null || bag.isEmpty) return {};
    final out = <String, String>{};
    for (final e in bag.entries) {
      if (e.key == 'hint' || e.key == 'restart' || e.key == 'attempts_left') {
        continue;
      }
      final raw = e.value;
      final text = raw is List && raw.isNotEmpty ? '${raw.first}' : '$raw';
      if (text.trim().isNotEmpty) out[e.key] = text.trim();
    }
    return out;
  }
  return {};
}

class FormSheetScope extends InheritedWidget {
  final Map<String, String> errors;
  const FormSheetScope({
    super.key,
    required this.errors,
    required super.child,
  });

  static String? errorFor(BuildContext context, String? key) {
    if (key == null || key.isEmpty) return null;
    final scope = context.dependOnInheritedWidgetOfExactType<FormSheetScope>();
    if (scope == null || scope.errors.isEmpty) return null;
    final want = key.toLowerCase();
    for (final e in scope.errors.entries) {
      final k = e.key.toLowerCase();
      if (k == want ||
          k.replaceAll('_', '') == want.replaceAll('_', '')) {
        return e.value;
      }
    }
    return null;
  }

  @override
  bool updateShouldNotify(FormSheetScope oldWidget) =>
      oldWidget.errors != errors;
}

typedef DataBuilder = Widget Function(
  BuildContext context,
  Map<String, dynamic> data,
  Future<void> Function() reload,
);

/// Loads `data` from [loader] and renders it with loading / error / refresh
/// handling, plus an optional floating action button.
class BoardDataScreen extends StatefulWidget {
  final String title;
  final String? subtitle;
  final Future<Map<String, dynamic>> Function() loader;
  final DataBuilder builder;
  final Widget? Function(
    BuildContext context,
    Map<String, dynamic> data,
    Future<void> Function() reload,
  )?
  fabBuilder;
  final List<Widget> Function(
    BuildContext context,
    Map<String, dynamic> data,
    Future<void> Function() reload,
  )?
  actionsBuilder;
  final bool showBack;
  final VoidCallback? onBack;
  final void Function(Map<String, dynamic> data)? onLoaded;

  const BoardDataScreen({
    super.key,
    required this.title,
    required this.loader,
    required this.builder,
    this.subtitle,
    this.fabBuilder,
    this.actionsBuilder,
    this.showBack = true,
    this.onBack,
    this.onLoaded,
  });

  @override
  State<BoardDataScreen> createState() => _BoardDataScreenState();
}

class _BoardDataScreenState extends State<BoardDataScreen> {
  Map<String, dynamic>? _data;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    if (_data == null) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final res = await widget.loader();
      if (!mounted) return;
      final data = asMap(res['data'] ?? res);
      widget.onLoaded?.call(data);
      setState(() {
        _data = data;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = friendlyError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleProvider>();
    final data = _data;
    Widget body;
    if (_loading && data == null) {
      body = const SkeletonList();
    } else if (data == null) {
      body = AppEmptyState(
        title: _error ?? locale.t('Kuna tatizo', 'Something went wrong'),
        imageHeight: 200,
        actionLabel: locale.t('Jaribu tena', 'Try again'),
        onAction: _load,
      );
    } else {
      final fab = widget.fabBuilder?.call(context, data, _load);
      body = Stack(
        children: [
          Positioned.fill(child: widget.builder(context, data, _load)),
          if (fab != null)
            Positioned(
              right: 16,
              bottom: 16 + MediaQuery.of(context).padding.bottom,
              child: fab,
            ),
        ],
      );
    }
    return AppScreenScaffold(
      title: widget.title,
      subtitle: widget.subtitle,
      showBack: widget.showBack || widget.onBack != null,
      onBack: widget.onBack,
      actions: data == null
          ? null
          : widget.actionsBuilder?.call(context, data, _load),
      body: body,
    );
  }
}

/// Pull-to-refresh list with the wonder empty state.
Widget boardListView({
  required BuildContext context,
  required int count,
  required IndexedWidgetBuilder itemBuilder,
  required Future<void> Function() reload,
  String? emptyTitle,
  String? emptySubtitle,
  double bottomPadding = 96,
}) {
  final locale = context.read<LocaleProvider>();
  return PaginatedListView(
    itemCount: count,
    itemBuilder: itemBuilder,
    onRefresh: reload,
    pageSize: 40,
    padding: EdgeInsets.fromLTRB(16, 12, 16, bottomPadding),
    empty: SizedBox(
      height: MediaQuery.of(context).size.height * 0.55,
      child: AppEmptyState(
        title: emptyTitle ?? locale.t('Hakuna data', 'Nothing here yet'),
        subtitle: emptySubtitle,
      ),
    ),
  );
}

Widget boardFab(BuildContext context, String label, VoidCallback onTap) {
  return FloatingActionButton.extended(
    onPressed: onTap,
    backgroundColor: AppColors.primary,
    foregroundColor: Colors.white,
    icon: const Icon(Icons.add_rounded),
    label: Text(
      label,
      style: const TextStyle(
        fontFamily: 'Century Gothic',
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

/// Bottom-sheet form. Field values live in the caller; [fields] rebuilds with
/// the provided `setState`. [onSubmit] returns a success message, or throws
/// [FormError] / any error to stay open.
Future<String?> showFormSheet({
  required BuildContext context,
  required String title,
  required String submitLabel,
  required List<Widget> Function(BuildContext ctx, StateSetter set) fields,
  required Future<String> Function() onSubmit,
}) {
  return showModalBottomSheet<String>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _FormSheet(
      title: title,
      submitLabel: submitLabel,
      fields: fields,
      onSubmit: onSubmit,
    ),
  );
}

class _FormSheet extends StatefulWidget {
  final String title;
  final String submitLabel;
  final List<Widget> Function(BuildContext ctx, StateSetter set) fields;
  final Future<String> Function() onSubmit;

  const _FormSheet({
    required this.title,
    required this.submitLabel,
    required this.fields,
    required this.onSubmit,
  });

  @override
  State<_FormSheet> createState() => _FormSheetState();
}

class _FormSheetState extends State<_FormSheet> {
  bool _submitting = false;
  String? _headerError;
  Map<String, String> _fieldErrors = const {};

  Future<void> _submit() async {
    final l = context.read<LocaleProvider>();
    final ok = await showAppConfirm(
      context,
      title: widget.title,
      message: l.t(
        'Una uhakika unataka kuendelea?',
        'Are you sure you want to continue?',
      ),
      confirmLabel: widget.submitLabel,
    );
    if (!ok || !mounted) return;
    setState(() {
      _submitting = true;
      _headerError = null;
      _fieldErrors = const {};
    });
    try {
      final msg = await widget.onSubmit();
      if (!mounted) return;
      Navigator.pop(context, msg);
    } catch (e) {
      if (!mounted) return;
      final fields = formFieldErrors(e);
      setState(() {
        _submitting = false;
        _fieldErrors = fields;
        _headerError = fields.isEmpty
            ? (e is FormError ? e.message : friendlyError(e))
            : null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final palette = context.palette;
    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: Container(
        constraints: BoxConstraints(maxHeight: media.size.height * 0.92),
        decoration: BoxDecoration(
          color: palette.sheet,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: palette.divider,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 12, 4),
              child: Row(
                children: [
                  const SizedBox(width: 40),
                  Expanded(
                    child: Text(
                      widget.title,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: palette.text,
                      ),
                    ),
                  ),
                  Material(
                    color: palette.chip,
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => Navigator.pop(context),
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Icon(
                          Icons.close_rounded,
                          size: 20,
                          color: palette.muted,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (_headerError != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF7F1D1D).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: const Color(0xFF7F1D1D).withValues(alpha: 0.35),
                    ),
                  ),
                  child: Text(
                    _headerError!,
                    style: const TextStyle(
                      fontFamily: 'Century Gothic',
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF7F1D1D),
                    ),
                  ),
                ),
              ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: StatefulBuilder(
                  builder: (ctx, set) => FormSheetScope(
                    errors: _fieldErrors,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final w in widget.fields(ctx, set)) ...[
                          w,
                          const SizedBox(height: 14),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Container(
              width: double.infinity,
              padding: EdgeInsets.fromLTRB(
                16,
                10,
                16,
                10 + (media.viewInsets.bottom > 0 ? 0 : media.padding.bottom),
              ),
              decoration: BoxDecoration(
                color: palette.sheet,
                border: Border(top: BorderSide(color: palette.border)),
              ),
              child: SizedBox(
                height: 52,
                child: ElevatedButton(
                  onPressed: _submitting ? null : _submit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: _submitting
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          widget.submitLabel,
                          style: const TextStyle(
                            fontFamily: 'Century Gothic',
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                          ),
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Labelled text input matching the Add-expense form style.
class BoardTextField extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  final String? hint;
  final int maxLines;
  final int? minLines;
  final TextInputType? keyboardType;
  final bool compact;
  final String? error;
  final String? errorKey;

  const BoardTextField({
    super.key,
    required this.label,
    required this.controller,
    this.hint,
    this.maxLines = 1,
    this.minLines,
    this.keyboardType,
    this.compact = false,
    this.error,
    this.errorKey,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final multi = maxLines > 1;
    // Never let minLines exceed maxLines (TextField assertion).
    final rawMin = minLines ?? (multi ? (maxLines >= 3 ? 3 : maxLines) : 1);
    final min = rawMin.clamp(1, maxLines);
    final err = error ?? FormSheetScope.errorFor(context, errorKey);
    final hasError = err != null && err.isNotEmpty;
    Widget field(BuildContext context, Widget? suffix) => TextField(
      controller: controller,
      maxLines: maxLines,
      minLines: min,
      keyboardType: keyboardType,
      style: TextStyle(
        fontFamily: 'Century Gothic',
        fontSize: 14,
        fontWeight: FontWeight.w600,
        color: palette.text,
      ),
      cursorColor: AppColors.primary,
      decoration: InputDecoration(
        filled: true,
        fillColor: palette.card,
        hintText: hint,
        hintStyle: TextStyle(
          fontFamily: 'Century Gothic',
          color: palette.muted,
          fontWeight: FontWeight.w500,
        ),
        suffixIcon: suffix,
        suffixIconConstraints: kPhoneNetworkSuffixConstraints,
        isDense: compact || !multi,
        contentPadding: EdgeInsets.symmetric(
          horizontal: 14,
          vertical: multi ? 14 : (compact ? 12 : 13),
        ),
        errorText: hasError ? err : null,
        errorStyle: const TextStyle(
          fontFamily: 'Century Gothic',
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: AppColors.error,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
            color: hasError ? AppColors.error : palette.border,
          ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
            color: hasError ? AppColors.error : palette.border,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
            color: hasError ? AppColors.error : AppColors.primary,
            width: 1.5,
          ),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.error, width: 1.5),
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontFamily: 'Century Gothic',
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: palette.muted,
          ),
        ),
        const SizedBox(height: 6),
        if (keyboardType == TextInputType.phone)
          PhoneNetworkField(controller: controller, builder: field)
        else
          field(context, null),
      ],
    );
  }
}

Future<String?> pickDateString(BuildContext context, {String? initial}) async {
  final now = DateTime.now();
  final init = DateTime.tryParse(initial ?? '') ?? now;
  final d = await showDatePicker(
    context: context,
    initialDate: init,
    firstDate: DateTime(now.year - 5),
    lastDate: DateTime(now.year + 5),
  );
  if (d == null) return null;
  return '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

Future<String?> pickTimeString(BuildContext context) async {
  final t = await showTimePicker(
    context: context,
    initialTime: const TimeOfDay(hour: 9, minute: 0),
  );
  if (t == null) return null;
  return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
}

/// Multi-select bottom sheet. Returns the chosen ids, or null if dismissed.
Future<Set<String>?> pickMulti({
  required BuildContext context,
  required String title,
  required String doneLabel,
  required List<AppPickerOption> options,
  required Set<String> selected,
}) {
  return showModalBottomSheet<Set<String>>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      final chosen = {...selected};
      final palette = AppPalette.of(ctx);
      return StatefulBuilder(
        builder: (ctx, set) => Container(
          height: MediaQuery.of(ctx).size.height * 0.75,
          decoration: BoxDecoration(
            color: palette.sheet,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            children: [
              const SizedBox(height: 12),
              Text(
                title,
                style: TextStyle(
                  fontFamily: 'Century Gothic',
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: palette.text,
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: ListView.separated(
                  itemCount: options.length,
                  separatorBuilder: (_, _) => Divider(
                    height: 1,
                    indent: 16,
                    endIndent: 16,
                    color: palette.divider,
                  ),
                  itemBuilder: (_, i) {
                    final o = options[i];
                    return CheckboxListTile(
                      value: chosen.contains(o.id),
                      activeColor: AppColors.primary,
                      title: Text(o.label),
                      subtitle: o.subtitle == null ? null : Text(o.subtitle!),
                      onChanged: (v) => set(() {
                        if (v == true) {
                          chosen.add(o.id);
                        } else {
                          chosen.remove(o.id);
                        }
                      }),
                    );
                  },
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  16,
                  8,
                  16,
                  12 + MediaQuery.of(ctx).padding.bottom,
                ),
                child: SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(ctx, chosen),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                    ),
                    child: Text('$doneLabel (${chosen.length})'),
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

List<AppPickerOption> memberOptions(List<Map<String, dynamic>> members) => [
  for (final m in members)
    AppPickerOption(
      id: '${m['memberID']}',
      label: s(m['full_name']),
      subtitle: s(m['position_name']),
    ),
];

String statusLabelColorKey(String status) => status.toLowerCase();

Color boardStatusColor(String status) {
  final v = status.toLowerCase();
  if (v.contains('complete') ||
      v.contains('approved') ||
      v.contains('adopted') ||
      v.contains('implemented') ||
      v.contains('active') ||
      v.contains('available') ||
      v.contains('returned') ||
      v.contains('present') ||
      v.contains('publish') ||
      v.contains('sent') ||
      v.contains('success') ||
      v == 'ok' ||
      v == 'done') {
    return AppColors.success;
  }
  if (v.contains('cancel') ||
      v.contains('reject') ||
      v.contains('overdue') ||
      v.contains('lost') ||
      v.contains('inactive') ||
      v.contains('absent')) {
    return AppColors.error;
  }
  if (v.contains('ongoing') || v.contains('progress')) {
    return const Color(0xFF1565C0);
  }
  // borrowed / pending / draft → amber
  return AppColors.warning;
}

/// Live countdown chip for a meeting map, or null when it is over/cancelled.
Widget? meetingCountdown(Map<String, dynamic> m) {
  final status = s(m['status']).toLowerCase();
  if (status.contains('cancel') || status.contains('complete')) return null;
  final start = parseEventTime(m['meeting_date'], m['start_time']);
  if (start == null) return null;
  final end = m['end_time'] == null
      ? null
      : parseEventTime(m['meeting_date'], m['end_time']);
  return Align(
    alignment: Alignment.centerLeft,
    child: CountdownChip(start: start, end: end),
  );
}
