import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:pdfx/pdfx.dart';
import 'package:provider/provider.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_picker_sheet.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import '../../../core/widgets/app_sheet_field.dart';
import '../../../core/widgets/pressable.dart';
import '../../../core/widgets/skeleton.dart';
import '../../board/presentation/board_widgets.dart';
import '../data/teacher_api.dart';

// ===========================================================================
// Reading arbitrary API data
// ===========================================================================

String humanize(String key) {
  final t = key
      .replaceAll(RegExp(r'[_\-]+'), ' ')
      .replaceAllMapped(RegExp(r'([a-z])([A-Z])'), (m) => '${m[1]} ${m[2]}')
      .trim();
  if (t.isEmpty) return key;
  return t[0].toUpperCase() + t.substring(1);
}

bool _isScalar(dynamic v) => v is String || v is num || v is bool;

bool _looksLikeIsoDate(String text) {
  return RegExp(
        r'^\d{4}-\d{2}-\d{2}([T ].*)?$',
      ).hasMatch(text.trim()) ||
      RegExp(r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}').hasMatch(text.trim());
}

bool _hiddenKey(String k) {
  final key = k.toLowerCase();
  if (k == 'id' || k.endsWith('_id') || k.endsWith('ID') || k.endsWith('Id')) {
    return true;
  }
  if (key.contains('permission') ||
      key.startsWith('can_') ||
      key.endsWith('_actions') ||
      key == 'actions' ||
      key == 'ui_note') {
    return true;
  }
  const hidden = {
    'success',
    'created_at',
    'updated_at',
    'deleted_at',
    'password',
    'remember_token',
    'api_path',
    'web_path',
    'pdf_path',
    'token',
    'page_actions',
    'row_actions',
    'enabled_page_actions',
    'enabled_row_actions',
    'permissions',
    'permission_any',
    'permission_required',
    'permission_category',
    'locked',
    'visible',
    'scope',
    'method',
    'path',
    'key',
    'enabled',
    'ui_note',
  };
  return hidden.contains(key);
}

String formatValue(dynamic v, LocaleProvider l) {
  if (v is bool) return v ? l.t('Ndiyo', 'Yes') : l.t('Hapana', 'No');
  final text = '$v'.trim();
  // Laravel sends local midnight as UTC (e.g. 2026-11-15T21:00:00Z for 16 Nov
  // in Tanzania), so convert zoned timestamps to the device's local time.
  if (RegExp(r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}.*(Z|[+-]\d{2}:?\d{2})$')
      .hasMatch(text)) {
    final dt = DateTime.tryParse(text)?.toLocal();
    if (dt != null) {
      String two(int n) => n.toString().padLeft(2, '0');
      final date = '${dt.year}-${two(dt.month)}-${two(dt.day)}';
      final time = '${two(dt.hour)}:${two(dt.minute)}';
      return time == '00:00' ? date : '$date $time';
    }
  }
  final iso = RegExp(r'^(\d{4}-\d{2}-\d{2})[T ](\d{2}:\d{2})');
  final m = iso.firstMatch(text);
  if (m != null) {
    return m[2] == '00:00' ? m[1]! : '${m[1]} ${m[2]}';
  }
  // Enum-like snake_case → "School wide"
  if (RegExp(r'^[a-z][a-z0-9]*(_[a-z0-9]+)+$').hasMatch(text)) {
    return humanize(text);
  }
  return text;
}

const _titleKeys = [
  'book_title',
  'book_name',
  'borrower_name',
  'student_name',
  'full_name',
  'exam_name',
  'examination_name',
  'subject_name',
  'class_name',
  'subclass_name',
  'fee_name',
  'title',
  'name',
  'subject',
  'topic',
  'main_topic',
  'task_title',
  'goal',
  'reason_description',
  'description',
  'message',
  'label',
];

String titleOf(Map<String, dynamic> m) {
  for (final k in _titleKeys) {
    final v = m[k];
    if (v is Map) {
      final t = titleOf(v.cast<String, dynamic>());
      if (t.isNotEmpty && !_looksLikeIsoDate(t)) return t;
    } else if (v != null && _isScalar(v) && '$v'.trim().isNotEmpty) {
      final t = '$v'.trim();
      if (!_looksLikeIsoDate(t)) return t;
    }
  }
  for (final e in m.entries) {
    if (_hiddenKey(e.key)) continue;
    if (e.value is String && '${e.value}'.trim().isNotEmpty) {
      final t = '${e.value}'.trim();
      if (!_looksLikeIsoDate(t)) return t;
    }
  }
  // Last resort: formatted date title
  for (final k in const [
    'borrow_date',
    'due_date',
    'return_date',
    'date',
    'created_at',
  ]) {
    if (m[k] != null) {
      // format without Locale — use raw short date
      final raw = '${m[k]}'.trim();
      if (raw.isNotEmpty) {
        final dt = DateTime.tryParse(raw)?.toLocal();
        if (dt != null) {
          String two(int n) => n.toString().padLeft(2, '0');
          return '${dt.year}-${two(dt.month)}-${two(dt.day)}';
        }
        return raw;
      }
    }
  }
  return '';
}

String? statusOf(Map<String, dynamic> m) {
  for (final k in const ['status', 'state', 'approval_status']) {
    if (m[k] != null && _isScalar(m[k]) && '${m[k]}'.isNotEmpty) {
      return '${m[k]}';
    }
  }
  return null;
}

/// First value among [keys] that is present, as an int (for URLs).
String? pickId(Map<String, dynamic> m, List<String> keys) {
  for (final k in keys) {
    final v = m[k];
    if (v != null && '$v'.isNotEmpty) return '$v';
  }
  return null;
}

// ===========================================================================
// Files
// ===========================================================================

String _sniffExt(List<int> bytes, String type) {
  if (bytes.length >= 4 &&
      bytes[0] == 0x25 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x44 &&
      bytes[3] == 0x46) {
    return 'pdf';
  }
  // ZIP/OOXML (docx/xlsx)
  if (bytes.length >= 2 && bytes[0] == 0x50 && bytes[1] == 0x4B) {
    if (type.contains('sheet') || type.contains('excel')) return 'xlsx';
    return 'docx';
  }
  if (type.contains('pdf')) return 'pdf';
  if (type.contains('spreadsheet') || type.contains('excel')) return 'xlsx';
  if (type.contains('word') || type.contains('msword')) return 'doc';
  if (type.contains('png')) return 'png';
  if (type.contains('jpeg') || type.contains('jpg')) return 'jpg';
  return 'bin';
}

Future<void> openDownloadedBytes(
  BuildContext context, {
  required http.Response res,
  required String filename,
}) async {
  final l = context.read<LocaleProvider>();
  final bytes = res.bodyBytes;
  if (bytes.isEmpty) {
    showAppToast(context, l.t('Faili ni tupu', 'File is empty'), error: true);
    return;
  }

  final type = (res.headers['content-type'] ?? '').toLowerCase();
  // Server sometimes returns JSON error with HTTP 200.
  final looksJson =
      type.contains('json') ||
      (bytes.isNotEmpty && (bytes[0] == 0x7B || bytes[0] == 0x5B)); // { or [
  if (looksJson &&
      !(bytes.length >= 4 &&
          bytes[0] == 0x25 &&
          bytes[1] == 0x50 &&
          bytes[2] == 0x44 &&
          bytes[3] == 0x46)) {
    try {
      final text = utf8.decode(bytes);
      final decoded = jsonDecode(text);
      if (decoded is Map) {
        final msg = '${decoded['message'] ?? decoded['error'] ?? ''}'.trim();
        showAppToast(
          context,
          msg.isEmpty
              ? l.t(
                  'Haiwezi kuonyesha karatasi (hakuna faili)',
                  'Cannot open paper (no file returned)',
                )
              : msg,
          error: true,
        );
        return;
      }
    } catch (_) {}
  }

  final disp = res.headers['content-disposition'] ?? '';
  var name = RegExp(
    r'filename\*?=(?:UTF-8'
    "''"
    r')?"?([^";]+)',
  ).firstMatch(disp)?[1];
  if (name == null || name.isEmpty) {
    name = '$filename.${_sniffExt(bytes, type)}';
  }
  name = Uri.decodeFull(name).replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
  final file = File(
    '${Directory.systemTemp.path}${Platform.pathSeparator}$name',
  );
  await file.writeAsBytes(bytes, flush: true);
  final result = await OpenFilex.open(file.path);
  if (!context.mounted) return;
  if (result.type != ResultType.done) {
    showAppToast(
      context,
      result.message.isNotEmpty
          ? result.message
          : l.t(
              'Hakuna programu ya kufungua faili hii',
              'No app available to open this file',
            ),
      error: true,
    );
  }
}

Future<void> downloadAndOpen(
  BuildContext context,
  String path, {
  Map<String, Object?> query = const {},
  String filename = 'file',
}) async {
  final api = context.read<TeacherApi>();
  final l = context.read<LocaleProvider>();
  showAppToast(context, l.t('Inapakua faili…', 'Downloading file…'), animate: false);
  try {
    final res = await api.download(path, query: query);
    if (!context.mounted) return;
    await openDownloadedBytes(context, res: res, filename: filename);
  } catch (e) {
    if (!context.mounted) return;
    showAppToast(context, friendlyError(e), error: true);
  }
}

/// Fetch a file and show it inside the app (PDF / image). External open only
/// as a fallback for unsupported types.
Future<void> viewFileInApp(
  BuildContext context,
  String path, {
  Map<String, Object?> query = const {},
  String title = 'File',
  String filename = 'file',
}) async {
  final api = context.read<TeacherApi>();
  final l = context.read<LocaleProvider>();
  showAppToast(context, l.t('Inafungua…', 'Opening…'), animate: false);
  try {
    final res = await api.download(path, query: query);
    if (!context.mounted) return;
    final bytes = res.bodyBytes;
    if (bytes.isEmpty) {
      showAppToast(context, l.t('Faili ni tupu', 'File is empty'), error: true);
      return;
    }

    final type = (res.headers['content-type'] ?? '').toLowerCase();
    final looksJson =
        type.contains('json') ||
        (bytes.isNotEmpty && (bytes[0] == 0x7B || bytes[0] == 0x5B));
    final isPdfHeader =
        bytes.length >= 4 &&
        bytes[0] == 0x25 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x44 &&
        bytes[3] == 0x46;
    if (looksJson && !isPdfHeader) {
      try {
        final decoded = jsonDecode(utf8.decode(bytes));
        if (decoded is Map) {
          final msg = '${decoded['message'] ?? decoded['error'] ?? ''}'.trim();
          showAppToast(
            context,
            msg.isEmpty
                ? l.t(
                    'Haiwezi kuonyesha karatasi (hakuna faili)',
                    'Cannot open paper (no file returned)',
                  )
                : msg,
            error: true,
          );
          return;
        }
      } catch (_) {}
    }

    final ext = _sniffExt(bytes, type);
    final kind = (type.contains('pdf') || ext == 'pdf' || isPdfHeader)
        ? _InAppFileKind.pdf
        : (type.startsWith('image/') ||
              ext == 'png' ||
              ext == 'jpg' ||
              ext == 'jpeg' ||
              ext == 'webp' ||
              ext == 'gif')
        ? _InAppFileKind.image
        : _InAppFileKind.other;

    if (kind == _InAppFileKind.other) {
      // Unsupported in-app — fall back to system open.
      await openDownloadedBytes(context, res: res, filename: filename);
      return;
    }

    if (!context.mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _InAppFileViewer(
          title: title,
          bytes: Uint8List.fromList(bytes),
          kind: kind,
          filename: filename,
          downloadPath: path,
          downloadQuery: query,
        ),
      ),
    );
  } catch (e) {
    if (!context.mounted) return;
    showAppToast(context, friendlyError(e), error: true);
  }
}

enum _InAppFileKind { pdf, image, other }

class _InAppFileViewer extends StatefulWidget {
  final String title;
  final Uint8List bytes;
  final _InAppFileKind kind;
  final String filename;
  final String downloadPath;
  final Map<String, Object?> downloadQuery;

  const _InAppFileViewer({
    required this.title,
    required this.bytes,
    required this.kind,
    required this.filename,
    required this.downloadPath,
    required this.downloadQuery,
  });

  @override
  State<_InAppFileViewer> createState() => _InAppFileViewerState();
}

class _InAppFileViewerState extends State<_InAppFileViewer> {
  PdfControllerPinch? _pdf;

  @override
  void initState() {
    super.initState();
    if (widget.kind == _InAppFileKind.pdf) {
      _pdf = PdfControllerPinch(
        document: PdfDocument.openData(widget.bytes),
      );
    }
  }

  @override
  void dispose() {
    _pdf?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    return AppScreenScaffold(
      title: widget.title.isEmpty ? l.t('Angalia', 'View') : widget.title,
      actions: [
        IconButton(
          tooltip: l.t('Pakua', 'Download'),
          onPressed: () => downloadAndOpen(
            context,
            widget.downloadPath,
            query: widget.downloadQuery,
            filename: widget.filename,
          ),
          icon: const Icon(Icons.download_rounded, color: Colors.white),
        ),
      ],
      body: switch (widget.kind) {
        _InAppFileKind.pdf =>
          _pdf == null
              ? const Center(child: CircularProgressIndicator())
              : PdfViewPinch(controller: _pdf!),
        _InAppFileKind.image => InteractiveViewer(
            minScale: 0.8,
            maxScale: 5,
            child: Center(
              child: Image.memory(widget.bytes, fit: BoxFit.contain),
            ),
          ),
        _InAppFileKind.other => Center(
            child: Text(l.t('Haiwezi kuonyesha', 'Cannot preview')),
          ),
      },
    );
  }
}

Future<void> downloadPostAndOpen(
  BuildContext context,
  String path, {
  Map<String, dynamic>? body,
  String filename = 'file',
}) async {
  final api = context.read<TeacherApi>();
  final l = context.read<LocaleProvider>();
  showAppToast(context, l.t('Inapakua faili…', 'Downloading file…'), animate: false);
  try {
    final res = await api.downloadPost(path, body);
    if (!context.mounted) return;
    await openDownloadedBytes(context, res: res, filename: filename);
  } catch (e) {
    if (!context.mounted) return;
    showAppToast(context, friendlyError(e), error: true);
  }
}

/// Throws when the server answered 200 but reported a failure.
String resultMessage(Map<String, dynamic> res, String fallback) {
  final msg = s(res['message']);
  if (res['success'] == false) {
    throw FormError(msg.isEmpty ? s(res['error']) : msg);
  }
  return msg.isEmpty ? fallback : msg;
}

// ===========================================================================
// Item actions (buttons inside the detail sheet)
// ===========================================================================

class TeacherItemAction {
  final String label;
  final IconData icon;
  final Color? color;
  final bool Function(Map<String, dynamic> item)? visible;
  final Future<String?> Function(
    BuildContext context,
    Map<String, dynamic> item,
  )
  run;

  const TeacherItemAction({
    required this.label,
    required this.icon,
    required this.run,
    this.color,
    this.visible,
  });
}

Future<bool> confirmDialog(
  BuildContext context,
  String message, {
  String? title,
  String? cancelLabel,
  String? confirmLabel,
}) async {
  final l = context.read<LocaleProvider>();
  final ok = await showCupertinoDialog<bool>(
    context: context,
    builder: (ctx) => CupertinoAlertDialog(
      title: title == null ? null : Text(title),
      content: Text(message),
      actions: [
        CupertinoDialogAction(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(cancelLabel ?? l.t('Hapana', 'No')),
        ),
        CupertinoDialogAction(
          isDefaultAction: true,
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(confirmLabel ?? l.t('Ndiyo', 'Yes')),
        ),
      ],
    ),
  );
  return ok == true;
}

/// Opens another endpoint as a read-only drill-down page.
TeacherItemAction openAction({
  required String label,
  required String? Function(Map<String, dynamic> item) pathOf,
  IconData icon = Icons.open_in_new_rounded,
  String? title,
  String? profile,
  bool Function(Map<String, dynamic>)? visible,
}) => TeacherItemAction(
  label: label,
  icon: icon,
  visible: visible ?? (m) => pathOf(m) != null,
  run: (context, item) async {
    final p = pathOf(item);
    if (p == null) return null;
    context.push(
      '/teacher/view',
      extra: {'title': title ?? label, 'path': p, 'profile': ?profile},
    );
    return null;
  },
);

TeacherItemAction downloadAction({
  required String label,
  required String? Function(Map<String, dynamic> item) pathOf,
  IconData icon = Icons.picture_as_pdf_rounded,
  String filename = 'file',
  bool Function(Map<String, dynamic>)? visible,
}) => TeacherItemAction(
  label: label,
  icon: icon,
  visible: visible ?? (m) => pathOf(m) != null,
  run: (context, item) async {
    final p = pathOf(item);
    if (p != null) await downloadAndOpen(context, p, filename: filename);
    return null;
  },
);

TeacherItemAction postAction({
  required String label,
  required String? Function(Map<String, dynamic> item) pathOf,
  Map<String, dynamic> Function(Map<String, dynamic> item)? bodyOf,
  IconData icon = Icons.check_circle_outline_rounded,
  Color? color,
  String? confirm,
  String? done,
  bool Function(Map<String, dynamic>)? visible,
}) => TeacherItemAction(
  label: label,
  icon: icon,
  color: color,
  visible: visible ?? (m) => pathOf(m) != null,
  run: (context, item) async {
    final p = pathOf(item);
    if (p == null) return null;
    final l = context.read<LocaleProvider>();
    if (confirm != null && !await confirmDialog(context, confirm)) return null;
    if (!context.mounted) return null;
    final res = await context.read<TeacherApi>().send(
      p,
      bodyOf?.call(item) ?? <String, dynamic>{},
    );
    return resultMessage(res, done ?? l.t('Imehifadhiwa', 'Saved'));
  },
);

TeacherItemAction deleteAction({
  required String? Function(Map<String, dynamic> item) pathOf,
  String? label,
  bool Function(Map<String, dynamic>)? visible,
}) => TeacherItemAction(
  label: label ?? 'Delete',
  icon: Icons.delete_outline_rounded,
  color: AppColors.error,
  visible: visible ?? (m) => pathOf(m) != null,
  run: (context, item) async {
    final p = pathOf(item);
    if (p == null) return null;
    final l = context.read<LocaleProvider>();
    if (!await confirmDialog(
      context,
      l.t('Una uhakika unataka kufuta?', 'Are you sure you want to delete?'),
    )) {
      return null;
    }
    if (!context.mounted) return null;
    final res = await context.read<TeacherApi>().remove(p);
    return resultMessage(res, l.t('Imefutwa', 'Deleted'));
  },
);

/// Action that first collects fields (e.g. a rejection reason), then POSTs.
TeacherItemAction formAction({
  required String label,
  required IconData icon,
  required List<FSpec> Function(BuildContext context, Map<String, dynamic> item)
  fields,
  required String? Function(Map<String, dynamic> item) pathOf,
  Map<String, dynamic> Function(Map<String, dynamic> item)? extraBody,
  Color? color,
  bool multipart = false,
  Map<String, List<String>> alias = const {},
  bool Function(Map<String, dynamic>)? visible,
}) => TeacherItemAction(
  label: label,
  icon: icon,
  color: color,
  visible: visible ?? (m) => pathOf(m) != null,
  run: (context, item) async {
    final p = pathOf(item);
    if (p == null) return null;
    final api = context.read<TeacherApi>();
    final l = context.read<LocaleProvider>();
    return showSpecForm(
      context,
      title: label,
      submit: label,
      fields: fields(context, item),
      onSubmit: (values, files) async {
        final body = <String, dynamic>{...values, ...?extraBody?.call(item)};
        alias.forEach((k, names) {
          if (body[k] != null) {
            for (final n in names) {
              body[n] = body[k];
            }
          }
        });
        final res = multipart || files.isNotEmpty
            ? await api.upload(
                p,
                fields: body,
                files: [
                  for (final e in files.entries)
                    await http.MultipartFile.fromPath(e.key, e.value.path!),
                ],
              )
            : await api.send(p, body);
        return resultMessage(res, l.t('Imehifadhiwa', 'Saved'));
      },
    );
  },
);

// ===========================================================================
// Generic form
// ===========================================================================

enum FType { text, multiline, number, phone, date, time, choice, file, info }

class FSpec {
  final String key;
  final String label;
  final FType type;
  final bool required;
  final int minLength;
  final List<AppPickerOption> options;
  final String? initial;
  final String? hint;

  const FSpec(
    this.key,
    this.label, {
    this.type = FType.text,
    this.required = true,
    this.minLength = 0,
    this.options = const [],
    this.initial,
    this.hint,
  });
}

Future<String?> showSpecForm(
  BuildContext context, {
  required String title,
  required String submit,
  required List<FSpec> fields,
  required Future<String> Function(
    Map<String, String> values,
    Map<String, PlatformFile> files,
  )
  onSubmit,
}) {
  final l = context.read<LocaleProvider>();
  final ctrls = <String, TextEditingController>{
    for (final f in fields)
      if (f.type == FType.text ||
          f.type == FType.multiline ||
          f.type == FType.number ||
          f.type == FType.phone)
        f.key: TextEditingController(text: f.initial ?? ''),
  };
  final values = <String, String>{
    for (final f in fields)
      if (f.initial != null &&
          (f.type == FType.date ||
              f.type == FType.time ||
              f.type == FType.choice))
        f.key: f.initial!,
  };
  final files = <String, PlatformFile>{};

  String labelOf(FSpec f) {
    final v = values[f.key];
    if (v == null) return '';
    if (f.type == FType.choice) {
      return f.options
          .firstWhere(
            (o) => o.id == v,
            orElse: () => AppPickerOption(id: v, label: v),
          )
          .label;
    }
    return v;
  }

  return showFormSheet(
    context: context,
    title: title,
    submitLabel: submit,
    fields: (ctx, set) => [
      for (final f in fields)
        switch (f.type) {
          FType.text ||
          FType.multiline ||
          FType.number ||
          FType.phone => BoardTextField(
            label: f.label,
            controller: ctrls[f.key]!,
            hint: f.hint,
            errorKey: f.key,
            maxLines: f.type == FType.multiline ? 4 : 1,
            keyboardType: switch (f.type) {
              FType.number => const TextInputType.numberWithOptions(
                decimal: true,
              ),
              // Also shows the mobile network of the number.
              FType.phone => TextInputType.phone,
              _ => null,
            },
          ),
          FType.date => AppSheetField(
            label: f.label,
            value: values[f.key],
            error: FormSheetScope.errorFor(ctx, f.key),
            placeholder: l.t('Chagua tarehe', 'Pick date'),
            onTap: () async {
              final d = await pickDateString(ctx, initial: values[f.key]);
              if (d != null) set(() => values[f.key] = d);
            },
          ),
          FType.time => AppSheetField(
            label: f.label,
            value: values[f.key],
            error: FormSheetScope.errorFor(ctx, f.key),
            placeholder: l.t('Chagua saa', 'Pick time'),
            onTap: () async {
              final t = await pickTimeString(ctx);
              if (t != null) set(() => values[f.key] = t);
            },
          ),
          FType.choice => AppSheetField(
            label: f.label,
            value: values[f.key] == null ? null : labelOf(f),
            error: FormSheetScope.errorFor(ctx, f.key),
            placeholder: l.t('Chagua', 'Choose'),
            onTap: () async {
              final p = await pickFromSheet(
                context: ctx,
                title: f.label,
                options: f.options,
              );
              if (p != null) set(() => values[f.key] = p.id);
            },
          ),
          FType.file => AppSheetField(
            label: f.label,
            value: files[f.key]?.name,
            error: FormSheetScope.errorFor(ctx, f.key),
            placeholder: l.t('Chagua faili', 'Choose file'),
            onTap: () async {
              final r = await FilePicker.platform.pickFiles();
              final file = r?.files.single;
              if (file?.path != null) set(() => files[f.key] = file!);
            },
          ),
          FType.info => AppSheetField(
            label: f.label,
            value: f.initial ?? f.hint,
            placeholder: '—',
            enabled: false,
            onTap: null,
          ),
        },
    ],
    onSubmit: () async {
      final out = <String, String>{};
      for (final f in fields) {
        if (f.type == FType.info) continue;
        final v = switch (f.type) {
          FType.text ||
          FType.multiline ||
          FType.number ||
          FType.phone => ctrls[f.key]!.text.trim(),
          FType.file => files[f.key]?.name ?? '',
          _ => values[f.key] ?? '',
        };
        if (f.required && v.isEmpty) {
          throw FormError(
            l.t('Jaza: ${f.label}', 'Please fill in: ${f.label}'),
            field: f.key,
          );
        }
        if (f.minLength > 0 && v.isNotEmpty && v.length < f.minLength) {
          throw FormError(
            l.t(
              '${f.label}: herufi ${f.minLength} au zaidi',
              '${f.label}: at least ${f.minLength} characters',
            ),
            field: f.key,
          );
        }
        if (f.type != FType.file && v.isNotEmpty) out[f.key] = v;
      }
      return onSubmit(out, files);
    },
  );
}

// ===========================================================================
// Rendering
// ===========================================================================

class SectionStyle {
  final IconData icon;
  final Color color;
  final List<TeacherItemAction> actions;
  final Future<void> Function()? onChanged;

  const SectionStyle({
    this.icon = Icons.description_outlined,
    this.color = AppColors.primary,
    this.actions = const [],
    this.onChanged,
  });
}

class _InfoCard extends StatelessWidget {
  final List<MapEntry<String, String>> rows;
  const _InfoCard(this.rows);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      decoration: BoxDecoration(
        color: context.palette.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: context.palette.border, width: 0.8),
      ),
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) const AppDivider(),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 4,
                    child: Text(
                      humanize(rows[i].key),
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 12,
                        color: context.palette.muted,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 6,
                    child: Text(
                      rows[i].value,
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: context.palette.text,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

Widget _header(BuildContext context, String text) => Padding(
  padding: const EdgeInsets.only(top: 6, bottom: 2),
  child: Text(
    text,
    style: TextStyle(
      fontFamily: 'Century Gothic',
      fontSize: 14,
      fontWeight: FontWeight.w800,
      color: context.palette.text,
    ),
  ),
);

/// Compact horizontal-scroll table for list payloads (search / borrow / etc.).
class _InteractiveDataTable extends StatefulWidget {
  final List<Map<String, dynamic>> items;
  final LocaleProvider locale;
  final Color accent;
  final void Function(Map<String, dynamic> item)? onRowTap;

  const _InteractiveDataTable({
    required this.items,
    required this.locale,
    required this.accent,
    this.onRowTap,
  });

  @override
  State<_InteractiveDataTable> createState() => _InteractiveDataTableState();
}

class _InteractiveDataTableState extends State<_InteractiveDataTable> {
  int? _selected;

  static const _preferred = [
    'book_title',
    'book_name',
    'exam_name',
    'student_name',
    'borrower_name',
    'full_name',
    'class_name',
    'subclass_name',
    'subject_name',
    'name',
    'title',
    'admission_number',
    'exam_category',
    'term',
    'year',
    'borrow_date',
    'due_date',
    'return_date',
    'amount',
    'status',
  ];

  List<String> _columns() {
    final keys = <String>{};
    for (final item in widget.items.take(20)) {
      for (final e in item.entries) {
        if (_hiddenKey(e.key) || !_isScalar(e.value)) continue;
        keys.add(e.key);
      }
    }
    final ordered = <String>[
      for (final k in _preferred)
        if (keys.contains(k)) k,
      for (final k in keys)
        if (!_preferred.contains(k)) k,
    ];
    return ordered.take(6).toList();
  }

  @override
  Widget build(BuildContext context) {
    final cols = _columns();
    if (cols.isEmpty) return const SizedBox.shrink();
    final l = widget.locale;

    return Container(
      decoration: BoxDecoration(
        color: context.palette.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: context.palette.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minWidth: MediaQuery.of(context).size.width - 32,
          ),
          child: DataTable(
            headingRowHeight: 36,
            dataRowMinHeight: 40,
            dataRowMaxHeight: 52,
            columnSpacing: 16,
            horizontalMargin: 12,
            headingRowColor: WidgetStateProperty.all(context.palette.chip),
            headingTextStyle: TextStyle(
              fontFamily: 'Century Gothic',
              fontWeight: FontWeight.w800,
              fontSize: 11,
              color: context.palette.muted,
            ),
            dataTextStyle: TextStyle(
              fontFamily: 'Century Gothic',
              fontWeight: FontWeight.w600,
              fontSize: 12,
              color: context.palette.text,
            ),
            columns: [
              for (final c in cols) DataColumn(label: Text(humanize(c))),
            ],
            rows: [
              for (var i = 0; i < widget.items.length; i++)
                () {
                  final item = widget.items[i];
                  final selected = _selected == i;
                  final stripe = i.isEven
                      ? context.palette.card
                      : context.palette.chip;
                  return DataRow(
                    selected: selected,
                    color: WidgetStateProperty.resolveWith((states) {
                      if (states.contains(WidgetState.selected)) {
                        return widget.accent.withValues(alpha: 0.08);
                      }
                      return stripe;
                    }),
                    onSelectChanged: (_) {
                      setState(() => _selected = selected ? null : i);
                      widget.onRowTap?.call(item);
                    },
                    cells: [
                      for (final c in cols)
                        DataCell(
                          Builder(
                            builder: (_) {
                              final raw = item[c];
                              final text = formatValue(raw, l);
                              final isStatus = c.toLowerCase() == 'status';
                              return Text(
                                text.isEmpty ? '—' : text,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: 'Century Gothic',
                                  fontWeight: isStatus
                                      ? FontWeight.w800
                                      : FontWeight.w600,
                                  fontSize: 12,
                                  color: isStatus && text.isNotEmpty
                                      ? boardStatusColor(text)
                                      : context.palette.text,
                                ),
                              );
                            },
                          ),
                        ),
                    ],
                  );
                }(),
            ],
          ),
        ),
      ),
    );
  }
}

/// Turns any decoded JSON into cards and info rows.
List<Widget> buildSections(
  BuildContext context,
  dynamic data, {
  required SectionStyle style,
  void Function(Map<String, dynamic> item)? onItemTap,
  int depth = 0,
}) {
  final l = context.read<LocaleProvider>();
  final scalars = <MapEntry<String, String>>[];
  final lists = <MapEntry<String, List<Map<String, dynamic>>>>[];
  final maps = <MapEntry<String, Map<String, dynamic>>>[];

  if (data is List) {
    final items = asMaps(data);
    if (items.isNotEmpty) lists.add(MapEntry('', items));
  } else if (data is Map) {
    for (final e in data.entries) {
      final key = '${e.key}';
      final v = e.value;
      if (_hiddenKey(key) || v == null) continue;
      if (_isScalar(v)) {
        final text = formatValue(v, l);
        if (text.isNotEmpty) scalars.add(MapEntry(key, text));
      } else if (v is List) {
        final items = asMaps(v);
        if (items.isNotEmpty) {
          lists.add(MapEntry(key, items));
        } else if (v.isNotEmpty && v.every(_isScalar)) {
          scalars.add(
            MapEntry(key, v.map((x) => formatValue(x, l)).join(', ')),
          );
        }
      } else if (v is Map && v.isNotEmpty) {
        maps.add(MapEntry(key, v.cast<String, dynamic>()));
      }
    }
  }

  final out = <Widget>[];
  if (scalars.isNotEmpty) out.add(_InfoCard(scalars));
  for (final m in maps) {
    out.add(_header(context, humanize(m.key)));
    if (depth >= 2) {
      final rows = [
        for (final e in m.value.entries)
          if (!_hiddenKey(e.key) && _isScalar(e.value))
            MapEntry(e.key, formatValue(e.value, l)),
      ];
      if (rows.isNotEmpty) out.add(_InfoCard(rows));
    } else {
      out.addAll(
        buildSections(
          context,
          m.value,
          style: style,
          onItemTap: onItemTap,
          depth: depth + 1,
        ),
      );
    }
  }
  final showHeaders = lists.length > 1 || scalars.isNotEmpty || maps.isNotEmpty;
  for (final list in lists) {
    if (showHeaders && list.key.isNotEmpty && list.key != 'data') {
      out.add(_header(context, humanize(list.key)));
    }
    // Prefer interactive table for list payloads (search / view / borrow…).
    if (list.value.isNotEmpty) {
      out.add(
        _InteractiveDataTable(
          items: list.value,
          locale: l,
          accent: style.color,
          onRowTap: onItemTap,
        ),
      );
    }
  }
  // Interleave spacing.
  return [
    for (var i = 0; i < out.length; i++) ...[
      if (i > 0) const SizedBox(height: 10),
      out[i],
    ],
  ];
}

Future<void> showItemDetail(
  BuildContext context, {
  required String title,
  required Map<String, dynamic> item,
  required SectionStyle style,
}) async {
  final actions = [
    for (final a in style.actions)
      if (a.visible?.call(item) ?? true) a,
  ];
  final chosen = await showModalBottomSheet<TeacherItemAction>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(ctx).size.height * 0.88,
      ),
      decoration: BoxDecoration(
        color: ctx.palette.page,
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
              color: AppColors.divider,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 12, 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: 'Century Gothic',
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(ctx),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
          ),
          Flexible(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              shrinkWrap: true,
              children: buildSections(
                ctx,
                item,
                style: SectionStyle(icon: style.icon, color: style.color),
              ),
            ),
          ),
          if (actions.isNotEmpty)
            Container(
              width: double.infinity,
              padding: EdgeInsets.fromLTRB(
                16,
                10,
                16,
                10 + MediaQuery.of(ctx).padding.bottom,
              ),
              decoration: BoxDecoration(
                color: context.palette.card,
                border: Border(top: BorderSide(color: Color(0xFFE9EAEE))),
              ),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final a in actions)
                    OutlinedButton.icon(
                      onPressed: () => Navigator.pop(ctx, a),
                      icon: Icon(a.icon, size: 18, color: a.color),
                      label: Text(
                        a.label,
                        style: TextStyle(
                          fontFamily: 'Century Gothic',
                          fontWeight: FontWeight.w700,
                          color: a.color ?? AppColors.primary,
                        ),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    ),
  );
  if (chosen == null || !context.mounted) return;
  try {
    final msg = await chosen.run(context, item);
    if (!context.mounted) return;
    if (msg != null && msg.isNotEmpty) {
      showAppToast(context, msg);
      await style.onChanged?.call();
    }
  } catch (e) {
    if (!context.mounted) return;
    showAppToast(
      context,
      e is FormError ? e.message : friendlyError(e),
      error: true,
    );
  }
}

// ===========================================================================
// Page
// ===========================================================================

class TeacherDownload {
  final String label;
  final String path;
  final Map<String, Object?> query;
  final String filename;

  const TeacherDownload(
    this.label,
    this.path, {
    this.query = const {},
    this.filename = 'file',
  });
}

/// Loads one `/teacher/*` GET endpoint and renders it with the app's cards.
class TeacherPage extends StatefulWidget {
  final String title;
  final String? subtitle;
  final String path;
  final Map<String, Object?> query;
  final IconData icon;
  final Color color;
  final List<TeacherItemAction> itemActions;
  final List<TeacherDownload> downloads;
  final String? fabLabel;
  final Future<String?> Function(BuildContext context)? onFab;
  final bool showBack;
  final String? emptyText;
  final String? dataKey;
  final Widget Function(BuildContext context, Future<void> Function() reload)?
  header;

  const TeacherPage({
    super.key,
    required this.title,
    required this.path,
    this.subtitle,
    this.query = const {},
    this.icon = Icons.description_outlined,
    this.color = AppColors.primary,
    this.itemActions = const [],
    this.downloads = const [],
    this.fabLabel,
    this.onFab,
    this.showBack = true,
    this.emptyText,
    this.dataKey,
    this.header,
  });

  @override
  State<TeacherPage> createState() => _TeacherPageState();
}

class _TeacherPageState extends State<TeacherPage> {
  dynamic _data;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void didUpdateWidget(covariant TeacherPage old) {
    super.didUpdateWidget(old);
    if (old.path != widget.path || '${old.query}' != '${widget.query}') {
      _data = null;
      _load();
    }
  }

  Future<void> _load() async {
    if (_data == null) setState(() => _loading = true);
    try {
      final res = await context.read<TeacherApi>().page(
        widget.path,
        query: widget.query,
      );
      if (!mounted) return;
      if (res['success'] == false) {
        throw FormError(
          s(res['message']).isEmpty ? s(res['error']) : s(res['message']),
        );
      }
      dynamic d = res.containsKey('data') ? res['data'] : res;
      if (widget.dataKey != null && d is Map && d[widget.dataKey] != null) {
        d = d[widget.dataKey];
      }
      setState(() {
        _data = d;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e is FormError && e.message.isNotEmpty
            ? e.message
            : friendlyError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final style = SectionStyle(
      icon: widget.icon,
      color: widget.color,
      actions: widget.itemActions,
      onChanged: _load,
    );

    Widget body;
    if (_loading && _data == null) {
      body = const SkeletonList();
    } else if (_data == null) {
      body = AppEmptyState(
        title: _error ?? l.t('Kuna tatizo', 'Something went wrong'),
        imageHeight: 200,
        actionLabel: l.t('Jaribu tena', 'Try again'),
        onAction: _load,
      );
    } else {
      final sections = buildSections(
        context,
        _data,
        style: style,
        onItemTap: (item) {
          final t = titleOf(item);
          showItemDetail(
            context,
            title: t.isEmpty ? widget.title : t,
            item: item,
            style: style,
          );
        },
      );
      final empty = sections.isEmpty;
      body = Stack(
        children: [
          Positioned.fill(
            child: RefreshIndicator(
              color: AppColors.primary,
              onRefresh: _load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 100),
                children: [
                  if (widget.header != null) ...[
                    widget.header!(context, _load),
                    const SizedBox(height: 10),
                  ],
                  if (empty)
                    SizedBox(
                      height: MediaQuery.of(context).size.height * 0.5,
                      child: AppEmptyState(
                        title:
                            widget.emptyText ??
                            l.t('Hakuna data', 'Nothing here yet'),
                      ),
                    )
                  else
                    ...sections,
                ],
              ),
            ),
          ),
          if (widget.onFab != null)
            Positioned(
              right: 16,
              bottom: 16 + MediaQuery.of(context).padding.bottom,
              child: boardFab(
                context,
                widget.fabLabel ?? l.t('Ongeza', 'Add'),
                () async {
                  try {
                    final msg = await widget.onFab!(context);
                    if (msg != null && msg.isNotEmpty && context.mounted) {
                      showAppToast(context, msg);
                      _load();
                    }
                  } catch (e) {
                    if (context.mounted) {
                      showAppToast(
                        context,
                        e is FormError ? e.message : friendlyError(e),
                        error: true,
                      );
                    }
                  }
                },
              ),
            ),
        ],
      );
    }

    return AppScreenScaffold(
      title: widget.title,
      subtitle: widget.subtitle,
      showBack: widget.showBack,
      actions: [
        if (widget.downloads.isNotEmpty)
          PopupMenuButton<TeacherDownload>(
            icon: const Icon(Icons.download_rounded, color: Colors.white),
            onSelected: (d) => downloadAndOpen(
              context,
              d.path,
              query: d.query,
              filename: d.filename,
            ),
            itemBuilder: (_) => [
              for (final d in widget.downloads)
                PopupMenuItem(value: d, child: Text(d.label)),
            ],
          ),
      ],
      body: body,
    );
  }
}
