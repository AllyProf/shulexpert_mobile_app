import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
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
import 'teacher_kit.dart';

TextStyle _tBold(BuildContext context) => TextStyle(
  fontFamily: 'Century Gothic',
  fontSize: 15,
  fontWeight: FontWeight.w800,
  color: context.palette.text,
);

TextStyle _tBody(BuildContext context) => TextStyle(
  fontFamily: 'Century Gothic',
  fontSize: 13,
  fontWeight: FontWeight.w600,
  color: context.palette.text,
  height: 1.35,
);

TextStyle _tMuted(BuildContext context) => TextStyle(
  fontFamily: 'Century Gothic',
  fontSize: 12,
  fontWeight: FontWeight.w600,
  color: AppColors.textSecondary,
);

Widget _hero({
  required String title,
  required String subtitle,
  IconData icon = Icons.menu_book_rounded,
}) {
  return Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    decoration: BoxDecoration(
      color: AppColors.primary,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Row(
      children: [
        Icon(icon, size: 18, color: Colors.white.withValues(alpha: 0.9)),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title.isEmpty ? '—' : title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: 'Century Gothic',
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
              if (subtitle.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Colors.white.withValues(alpha: 0.8),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    ),
  );
}

int? _csId(Map<String, dynamic> m) => asInt(
  m['class_subjectID'] ??
      m['class_subject_id'] ??
      m['classSubjectID'] ??
      m['id'],
);

// ===========================================================================
// Hub
// ===========================================================================

class TeacherLogbookScreen extends StatefulWidget {
  final bool embedded;
  const TeacherLogbookScreen({super.key, this.embedded = false});

  @override
  State<TeacherLogbookScreen> createState() => _TeacherLogbookScreenState();
}

class _TeacherLogbookScreenState extends State<TeacherLogbookScreen> {
  Map<String, dynamic>? _data;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _fetch());
  }

  Future<void> _fetch() async {
    if (_data == null) setState(() => _loading = true);
    try {
      final res = await context.read<TeacherApi>().logbook();
      if (res['success'] == false) {
        throw FormError(
          s(res['message']).isEmpty ? s(res['error']) : s(res['message']),
        );
      }
      if (!mounted) return;
      setState(() {
        _data = asMap(res['data'] ?? res);
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e is FormError ? e.message : friendlyError(e);
      });
    }
  }

  List<Map<String, dynamic>> get _subjects =>
      asMaps(_data?['subjects'] ?? _data?['logbooks'] ?? _data?['items']);

  String _labelOf(Map<String, dynamic> sub) {
    final label = s(sub['label']);
    if (label.isNotEmpty) return label;
    return [
      s(sub['subject_name'] ?? sub['subject']),
      s(sub['class_name'] ?? sub['class']),
      s(sub['subclass_name']),
    ].where((e) => e.isNotEmpty).join(' · ');
  }

  Future<void> _pickSubject() async {
    final l = context.read<LocaleProvider>();
    final subjects = _subjects;
    if (subjects.isEmpty) return;
    final picked = await pickFromSheet(
      context: context,
      title: l.t('Chagua somo', 'Choose subject'),
      options: [
        for (var i = 0; i < subjects.length; i++)
          AppPickerOption(id: '$i', label: _labelOf(subjects[i])),
      ],
    );
    if (picked == null || !mounted) return;
    final sub = subjects[int.parse(picked.id)];
    final id = _csId(sub);
    if (id == null) return;
    context.push(
      '/teacher/logbook/entries',
      extra: {
        ...sub,
        'class_subjectID': id,
        'year': asInt(_data?['current_year']) ?? DateTime.now().year,
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final subjects = _subjects;

    Widget body;
    if (_loading && _data == null) {
      body = const SkeletonList();
    } else if (_data == null) {
      body = AppEmptyState(
        title: _error ?? l.t('Kuna tatizo', 'Something went wrong'),
        actionLabel: l.t('Jaribu tena', 'Try again'),
        onAction: _fetch,
      );
    } else if (subjects.isEmpty) {
      body = AppEmptyState(
        title: l.t('Hakuna masomo', 'No subjects yet'),
        imageHeight: 160,
      );
    } else {
      body = ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
        children: [
          _hero(
            title: l.t('Logbook', 'Logbook'),
            subtitle: l.t('Chagua somo kufungua', 'Choose a subject to open'),
          ),
          const SizedBox(height: 16),
          AppSheetField(
            label: l.t('Somo', 'Subject'),
            value: null,
            placeholder: l.t('Chagua somo', 'Choose subject'),
            onTap: _pickSubject,
          ),
        ],
      );
    }

    return AppScreenScaffold(
      title: l.t('Logbook', 'Logbook'),
      subtitle: l.t('Masomo yangu', 'My subjects'),
      showBack: !widget.embedded,
      body: body,
    );
  }
}

// ===========================================================================
// Entries
// ===========================================================================

class TeacherLogbookEntriesScreen extends StatefulWidget {
  final Map<String, dynamic> subject;
  const TeacherLogbookEntriesScreen({super.key, required this.subject});

  @override
  State<TeacherLogbookEntriesScreen> createState() =>
      _TeacherLogbookEntriesScreenState();
}

class _TeacherLogbookEntriesScreenState
    extends State<TeacherLogbookEntriesScreen> {
  Map<String, dynamic>? _data;
  bool _loading = true;
  String? _error;
  late int _year;

  int get _id => _csId(widget.subject) ?? 0;

  @override
  void initState() {
    super.initState();
    _year = asInt(widget.subject['year']) ?? DateTime.now().year;
    WidgetsBinding.instance.addPostFrameCallback((_) => _fetch());
  }

  Future<void> _fetch() async {
    if (_data == null) setState(() => _loading = true);
    try {
      final res = await context.read<TeacherApi>().logbookEntries(
        _id,
        year: _year,
      );
      if (res['success'] == false) {
        throw FormError(
          s(res['message']).isEmpty ? s(res['error']) : s(res['message']),
        );
      }
      if (!mounted) return;
      setState(() {
        _data = asMap(res['data'] ?? res);
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e is FormError ? e.message : friendlyError(e);
      });
    }
  }

  Future<void> _pickYear() async {
    final l = context.read<LocaleProvider>();
    final now = DateTime.now().year;
    final years = [for (var y = now + 1; y >= now - 4; y--) y];
    final picked = await pickFromSheet(
      context: context,
      title: l.t('Mwaka', 'Year'),
      options: [for (final y in years) AppPickerOption(id: '$y', label: '$y')],
    );
    if (picked == null) return;
    setState(() => _year = int.parse(picked.id));
    await _fetch();
  }

  Future<void> _add() async {
    final l = context.read<LocaleProvider>();
    final api = context.read<TeacherApi>();
    final main = TextEditingController();
    final sub = TextEditingController();
    final content = TextEditingController();
    final comment = TextEditingController();
    String? started;
    String? ended;

    try {
      final msg = await showFormSheet(
        context: context,
        title: l.t('Ingizo jipya', 'New entry'),
        submitLabel: l.t('Hifadhi', 'Save'),
        fields: (ctx, set) => [
          BoardTextField(
            label: l.t('Mada kuu', 'Main topic'),
            controller: main,
          ),
          BoardTextField(
            label: l.t('Mada ndogo', 'Sub topic'),
            controller: sub,
          ),
          BoardTextField(
            label: l.t('Yaliyofundishwa', 'Content covered'),
            controller: content,
            maxLines: 4,
            minLines: 3,
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: AppSheetField(
                  label: l.t('Ilianza', 'Date started'),
                  value: started,
                  placeholder: l.t('Chagua', 'Pick'),
                  icon: Icons.calendar_today_rounded,
                  onTap: () async {
                    final d = await pickDateString(ctx, initial: started);
                    if (d != null) set(() => started = d);
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: AppSheetField(
                  label: l.t('Iliisha', 'Date ended'),
                  value: ended,
                  placeholder: l.t('Chagua', 'Pick'),
                  icon: Icons.calendar_today_rounded,
                  onTap: () async {
                    final d = await pickDateString(ctx, initial: ended);
                    if (d != null) set(() => ended = d);
                  },
                ),
              ),
            ],
          ),
          BoardTextField(
            label: l.t('Maoni ya mwalimu', 'Teacher comment'),
            controller: comment,
            maxLines: 3,
            minLines: 2,
          ),
        ],
        onSubmit: () async {
          if (main.text.trim().isEmpty ||
              sub.text.trim().isEmpty ||
              content.text.trim().isEmpty) {
            throw FormError(
              l.t(
                'Jaza mada kuu, mada ndogo na yaliyofundishwa',
                'Fill main topic, sub topic and content covered',
              ),
            );
          }
          final res = await api.addLogbookEntry({
            'class_subjectID': _id,
            'main_topic': main.text.trim(),
            'sub_topic': sub.text.trim(),
            'content_covered': content.text.trim(),
            if (started != null) 'date_started': started,
            if (ended != null) 'date_ended': ended,
            if (comment.text.trim().isNotEmpty)
              'teacher_comment': comment.text.trim(),
          });
          return resultMessage(res, l.t('Ingizo limehifadhiwa', 'Entry saved'));
        },
      );

      if (msg != null && mounted) {
        showAppToast(context, msg);
        await _fetch();
      }
    } finally {
      // Dispose after the sheet route has fully torn down.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        main.dispose();
        sub.dispose();
        content.dispose();
        comment.dispose();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final d = _data ?? const <String, dynamic>{};
    final subject = s(d['subject_name']).isEmpty
        ? s(widget.subject['subject_name'] ?? widget.subject['subject'])
        : s(d['subject_name']);
    final classLabel = [
      s(d['class_name']).isEmpty
          ? s(widget.subject['class_name'] ?? widget.subject['class'])
          : s(d['class_name']),
      s(d['subclass_name']).isEmpty
          ? s(widget.subject['subclass_name'])
          : s(d['subclass_name']),
    ].where((e) => e.isNotEmpty).join(' ');
    final teacher = s(d['teacher_name']);
    final canAdd =
        d['can_add_entry'] != false && widget.subject['can_add_entry'] != false;
    final canPdf =
        d['can_download_pdf'] != false &&
        widget.subject['can_download_pdf'] != false;
    final entries = asMaps(d['entries'] ?? d['logbook'] ?? d['items']);

    Widget body;
    if (_loading && _data == null) {
      body = const SkeletonList();
    } else if (_data == null) {
      body = AppEmptyState(
        title: _error ?? l.t('Kuna tatizo', 'Something went wrong'),
        actionLabel: l.t('Jaribu tena', 'Try again'),
        onAction: _fetch,
      );
    } else {
      body = RefreshIndicator(
        color: AppColors.primary,
        onRefresh: _fetch,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
          children: [
            _hero(
              title: subject,
              subtitle: [
                classLabel,
                '$_year',
                if (teacher.isNotEmpty) teacher,
              ].where((e) => e.isNotEmpty).join(' · '),
            ),
            const SizedBox(height: 14),
            if (entries.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 28, 8, 8),
                child: Text(
                  l.t('Hakuna ingizo bado', 'No entries yet'),
                  textAlign: TextAlign.center,
                  style: _tMuted(context),
                ),
              )
            else
              for (var i = 0; i < entries.length; i++)
                _EntryCard(index: i, entry: entries[i], l: l),
          ],
        ),
      );
    }

    return AppScreenScaffold(
      title: subject.isEmpty ? l.t('Logbook', 'Logbook') : subject,
      subtitle: classLabel.isEmpty ? null : classLabel,
      actions: [
        IconButton(
          tooltip: l.t('Mwaka', 'Year'),
          icon: const Icon(Icons.calendar_month_rounded, color: Colors.white),
          onPressed: _pickYear,
        ),
        if (canPdf)
          IconButton(
            tooltip: 'PDF',
            icon: const Icon(Icons.picture_as_pdf_rounded, color: Colors.white),
            onPressed: () => downloadAndOpen(
              context,
              '/logbook/$_id/pdf',
              filename: 'Logbook_${subject}_${classLabel}_$_year'.replaceAll(
                RegExp(r'\s+'),
                '_',
              ),
            ),
          ),
      ],
      body: body,
      bottomBar: !canAdd || _data == null
          ? null
          : SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                decoration: BoxDecoration(
                  color: context.palette.card,
                  border: Border(
                    top: BorderSide(color: context.palette.border),
                  ),
                ),
                child: SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: _add,
                    icon: const Icon(Icons.add_rounded),
                    label: Text(l.t('Ongeza ingizo', 'Add entry')),
                  ),
                ),
              ),
            ),
    );
  }
}

class _EntryCard extends StatelessWidget {
  final int index;
  final Map<String, dynamic> entry;
  final LocaleProvider l;
  const _EntryCard({required this.index, required this.entry, required this.l});

  static const _labelW = 118.0;

  String _first(List<dynamic> keys) {
    for (final k in keys) {
      final v = s(entry[k]).trim();
      if (v.isNotEmpty) return v;
    }
    return '';
  }

  Widget _cell(
    BuildContext context,
    String label,
    String value, {
    bool last = false,
    Widget? valueChild,
  }) {
    final v = value.trim();
    final grid = context.palette.border;
    return Container(
      decoration: BoxDecoration(
        border: Border(
          bottom: last
              ? BorderSide.none
              : BorderSide(color: grid, width: 0.8),
        ),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: _labelW,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              decoration: BoxDecoration(
                color: context.palette.chip,
                border: Border(right: BorderSide(color: grid, width: 0.8)),
              ),
              child: Text(
                label,
                style: _tMuted(context).copyWith(fontSize: 11, height: 1.3),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 10,
                ),
                child:
                    valueChild ??
                    Text(
                      v.isEmpty ? '—' : v,
                      style: _tBody(context).copyWith(
                        color: v.isEmpty ? AppColors.textHint : context.palette.text,
                      ),
                    ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _signedComment(BuildContext context, String text) {
    final v = text.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          v.isEmpty ? '—' : v,
          style: _tBody(context).copyWith(
            color: v.isEmpty ? AppColors.textHint : context.palette.text,
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            const Icon(
              Icons.verified_rounded,
              size: 15,
              color: AppColors.success,
            ),
            const SizedBox(width: 4),
            Text(
              l.t('Imesainiwa', 'Signed'),
              style: const TextStyle(
                fontFamily: 'Century Gothic',
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: AppColors.success,
              ),
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final teacherComment = _first([
      'teacher_comment',
      'teacher_comments',
      'comment',
    ]);
    final hod = _first(['hod_comment', 'hod_comments', 'department_comment']);
    final hm = _first([
      'hm_comment',
      'hm_comments',
      'headmaster_comment',
      'head_master_comment',
      'headteacher_comment',
      'head_teacher_comment',
    ]);
    final started = _first(['date_started', 'started_at', 'start_date']);
    final ended = _first(['date_ended', 'ended_at', 'end_date']);

    return Pressable(
      delay: Duration(milliseconds: 15 * index),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: context.palette.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: context.palette.border, width: 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              decoration: BoxDecoration(
                color: context.palette.chip,
                border: Border(
                  bottom: BorderSide(color: context.palette.border, width: 0.8),
                ),
              ),
              child: Row(
                children: [
                  Text(
                    '#${index + 1}',
                    style: _tBold(context).copyWith(
                      fontSize: 13,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      s(entry['main_topic']).isEmpty
                          ? l.t('Ingizo', 'Entry')
                          : s(entry['main_topic']),
                      style: _tBold(context).copyWith(fontSize: 14),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
            _cell(context, l.t('Mada kuu', 'Main topic'), s(entry['main_topic'])),
            _cell(context, l.t('Mada ndogo', 'Sub topic'), s(entry['sub_topic'])),
            _cell(
              context,
              l.t('Yaliyofundishwa', 'Content covered'),
              s(entry['content_covered']),
            ),
            _cell(context, l.t('Ilianza', 'Date started'), started),
            _cell(context, l.t('Iliisha', 'Date ended'), ended),
            _cell(
              context,
              l.t('Maoni ya mwalimu', 'Teacher comment'),
              teacherComment,
              valueChild: _signedComment(context, teacherComment),
            ),
            _cell(
              context,
              l.t('Maoni ya HOD', 'HOD comment'),
              hod,
              valueChild: Text(
                hod.isEmpty ? l.t('Inasubiri…', 'Pending awaiting') : hod,
                style: _tBody(context).copyWith(
                  color: hod.isEmpty ? AppColors.warning : context.palette.text,
                  fontStyle: hod.isEmpty ? FontStyle.italic : FontStyle.normal,
                ),
              ),
            ),
            _cell(
              context,
              l.t('Maoni ya H/M', 'H/M comment'),
              hm,
              last: true,
              valueChild: Text(
                hm.isEmpty ? l.t('Inasubiri…', 'Pending awaiting') : hm,
                style: _tBody(context).copyWith(
                  color: hm.isEmpty ? AppColors.warning : context.palette.text,
                  fontStyle: hm.isEmpty ? FontStyle.italic : FontStyle.normal,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
