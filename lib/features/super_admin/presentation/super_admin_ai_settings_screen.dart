import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_list_card.dart';
import '../../../core/widgets/app_picker_sheet.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import '../../../core/widgets/skeleton.dart';
import '../../ai/data/ai_api.dart';
import '../../board/presentation/board_widgets.dart';
import '../data/super_admin_api.dart';
import 'super_admin_widgets.dart';

TextStyle _style(
  BuildContext context,
  double size,
  FontWeight weight, [
  Color? color,
]) => TextStyle(
  fontFamily: 'Century Gothic',
  fontSize: size,
  fontWeight: weight,
  height: 1.4,
  color: color ?? context.palette.text,
);

InputDecoration _field(BuildContext context, {String? hint, String? label}) =>
    InputDecoration(
      hintText: hint,
      labelText: label,
      filled: true,
      fillColor: context.palette.page,
      counterText: '',
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
    );

String _limitText(LocaleProvider l, int? limit) => switch (limit) {
  null => l.t('Hakuna kikomo', 'No limit'),
  0 => l.t('AI imezimwa', 'AI off'),
  _ => '$limit',
};

class SuperAdminAiSettingsScreen extends StatefulWidget {
  const SuperAdminAiSettingsScreen({super.key});

  @override
  State<SuperAdminAiSettingsScreen> createState() =>
      _SuperAdminAiSettingsScreenState();
}

class _SuperAdminAiSettingsScreenState
    extends State<SuperAdminAiSettingsScreen> {
  static const _switches = [
    'enabled',
    'records_enabled',
    'drafts_enabled',
    'suggestions_enabled',
  ];
  static const _groups = ['parent', 'teacher', 'other'];

  final _on = <String, bool>{};
  final _daily = {for (final g in _groups) g: TextEditingController()};
  final _minute = TextEditingController();
  final _noticeEn = TextEditingController();
  final _noticeSw = TextEditingController();
  Map<String, dynamic> _stats = {};
  Map<String, dynamic> _status = {};
  bool _loaded = false;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    for (final c in [..._daily.values, _minute, _noticeEn, _noticeSw]) {
      c.dispose();
    }
    super.dispose();
  }

  /// [numbersOnly] keeps what is being edited and only updates the counts.
  Future<void> _load({bool numbersOnly = false}) async {
    try {
      final res = await context.read<SuperAdminApi>().aiSettings();
      if (!mounted) return;
      final data = extractSaData(res);
      setState(() {
        _error = null;
        _stats = asMap(data['stats']);
        _status = asMap(data['status']);
        if (numbersOnly && _loaded) return;
        final settings = asMap(data['settings']);
        final daily = asMap(settings['daily_limits']);
        for (final key in _switches) {
          _on[key] = settings[key] == true;
        }
        for (final g in _groups) {
          _daily[g]!.text = daily[g] == null ? '' : '${daily[g]}';
        }
        _minute.text = '${settings['minute_limit'] ?? ''}';
        _noticeEn.text = s(settings['notice_en']);
        _noticeSw.text = s(settings['notice_sw']);
        _loaded = true;
      });
    } catch (e) {
      if (mounted && !_loaded) setState(() => _error = friendlyError(e));
    }
  }

  Future<void> _save() async {
    final l = context.read<LocaleProvider>();
    FocusScope.of(context).unfocus();
    setState(() => _saving = true);
    try {
      await context.read<SuperAdminApi>().saveAiSettings({
        ..._on,
        'minute_limit': int.tryParse(_minute.text.trim()),
        'daily_limits': {
          for (final g in _groups) g: int.tryParse(_daily[g]!.text.trim()),
        },
        'notice_en': _noticeEn.text.trim(),
        'notice_sw': _noticeSw.text.trim(),
      });
      if (!mounted) return;
      // Shows or hides the AI button on this phone right away.
      unawaited(context.read<AiApi>().checkEnabled());
      showAppToast(
        context,
        l.t('Mipangilio ya AI imehifadhiwa', 'AI settings saved'),
      );
    } catch (e) {
      if (mounted) showAppToast(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _open(Widget page) async {
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => page));
    if (mounted) _load(numbersOnly: true);
  }

  Widget _card(List<Widget> children) => Material(
    color: context.palette.card,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
      side: BorderSide(color: context.palette.border),
    ),
    clipBehavior: Clip.antiAlias,
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  );

  Widget _heading(String text) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 8),
    child: Text(text, style: _style(context, 14, FontWeight.w800)),
  );

  Widget _switch(String key, String title, String hint) => SwitchListTile(
    contentPadding: EdgeInsets.zero,
    activeTrackColor: AppColors.primary,
    value: _on[key] ?? false,
    onChanged: (v) => setState(() => _on[key] = v),
    title: Text(title, style: _style(context, 14, FontWeight.w700)),
    subtitle: Text(
      hint,
      style: _style(context, 12, FontWeight.w500, context.palette.muted),
    ),
  );

  Widget _number(TextEditingController c, String label, String hint) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(
      children: [
        Expanded(
          child: Text(label, style: _style(context, 13.5, FontWeight.w700)),
        ),
        const SizedBox(width: 12),
        SizedBox(
          width: 130,
          child: TextField(
            controller: c,
            keyboardType: TextInputType.number,
            textAlign: TextAlign.center,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(4),
            ],
            decoration: _field(context, hint: hint),
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;
    final wait = asInt(_status['credits_reset_in']) ?? 0;
    final toCheck = asInt(_stats['to_check']) ?? 0;

    final Widget body;
    if (!_loaded) {
      body = _error == null
          ? const SkeletonList()
          : AppEmptyState(
              title: _error!,
              actionLabel: l.t('Jaribu tena', 'Try again'),
              onAction: _load,
            );
    } else {
      body = RefreshIndicator(
        onRefresh: () => _load(numbersOnly: true),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
          children: [
            saTable(context, l.t('Matumizi', 'Usage'), [
              (
                l.t('Hali', 'Status'),
                _status['configured'] != true
                    ? l.t('Hakuna ufunguo wa API', 'No API key')
                    : wait > 0
                    ? l.t('Matumizi yameisha', 'Credits used up')
                    : l.t('Inafanya kazi', 'Working'),
              ),
              (
                l.t('Ujumbe leo', 'Messages today'),
                '${_stats['messages_today'] ?? 0}',
              ),
              (
                l.t('Watu leo', 'People today'),
                '${_stats['people_today'] ?? 0}',
              ),
              (
                l.t('Majibu mazuri', 'Good answers'),
                l.t(
                  '${_stats['thumbs_up'] ?? 0} (siku 30)',
                  '${_stats['thumbs_up'] ?? 0} (30 days)',
                ),
              ),
              (
                l.t('Yasiyo sahihi', 'Wrong answers'),
                l.t(
                  '${_stats['thumbs_down'] ?? 0} (siku 30)',
                  '${_stats['thumbs_down'] ?? 0} (30 days)',
                ),
              ),
            ]),
            const SizedBox(height: 12),
            AppListCard(
              compact: true,
              icon: Icons.people_alt_rounded,
              iconColor: AppColors.primary,
              title: l.t('Kikomo cha mtu mmoja', 'Limit for one person'),
              category: l.t('Waliotumia AI leo', 'Who used the AI today'),
              onTap: () => _open(const _AiUsersScreen()),
            ),
            const SizedBox(height: 8),
            AppListCard(
              compact: true,
              icon: Icons.fact_check_rounded,
              iconColor: toCheck > 0 ? AppColors.warning : AppColors.success,
              title: l.t('Majibu yaliyopimwa', 'Rated answers'),
              category: l.t('$toCheck ya kukagua', '$toCheck to check'),
              onTap: () => _open(const _AiRatingsScreen()),
            ),
            _heading(l.t('AI inaweza kufanya nini', 'What the AI can do')),
            _card([
              _switch(
                'enabled',
                l.t('Msaidizi wa AI', 'AI assistant'),
                l.t(
                  'Ukizima, kitufe cha AI kinafichwa kwa watu wote.',
                  'When off, the AI button is hidden for everyone.',
                ),
              ),
              _switch(
                'records_enabled',
                l.t(
                  'Majibu kutoka kumbukumbu za shule',
                  'Answers from school records',
                ),
                l.t(
                  'Ada, mahudhurio na matokeo ambayo mtu anaruhusiwa kuona. Hutumwa kwa Google Gemini.',
                  'Fees, attendance and results the person may see. These are sent to Google Gemini.',
                ),
              ),
              _switch(
                'drafts_enabled',
                l.t(
                  'Msaada wa kuandika kwa walimu',
                  'Writing help for teachers',
                ),
                l.t(
                  'Majaribio, maandalio, maoni na ujumbe.',
                  'Quizzes, lesson plans, comments and messages.',
                ),
              ),
              _switch(
                'suggestions_enabled',
                l.t('Mapendekezo ya maswali', 'Suggested next questions'),
                l.t('Baada ya kila jibu.', 'After each answer.'),
              ),
            ]),
            _heading(
              l.t(
                'Ujumbe kwa kila mtu kwa siku',
                'Messages per person per day',
              ),
            ),
            _card([
              for (final (key, label) in [
                ('parent', l.t('Kila mzazi', 'Each parent')),
                ('teacher', l.t('Kila mwalimu', 'Each teacher')),
                ('other', l.t('Wengine wote', 'Everyone else')),
              ])
                _number(_daily[key]!, label, l.t('Hakuna', 'No limit')),
              Text(
                l.t(
                  'Acha wazi kama hakuna kikomo. 0 huzima AI kwa kundi hilo.',
                  'Leave empty for no limit. 0 turns the AI off for that group.',
                ),
                style: _style(context, 12, FontWeight.w500, palette.muted),
              ),
              const SizedBox(height: 14),
              _number(
                _minute,
                l.t('Ujumbe kwa dakika', 'Messages per minute'),
                '1–60',
              ),
            ]),
            _heading(
              l.t('Tahadhari chini ya mazungumzo', 'Notice under the chat'),
            ),
            _card([
              TextField(
                controller: _noticeEn,
                maxLength: 160,
                minLines: 1,
                maxLines: 3,
                decoration: _field(
                  context,
                  label: l.t('Kiingereza', 'English'),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _noticeSw,
                maxLength: 160,
                minLines: 1,
                maxLines: 3,
                decoration: _field(context, label: 'Kiswahili'),
              ),
            ]),
          ],
        ),
      );
    }

    return AppScreenScaffold(
      title: l.t('Mipangilio ya AI', 'AI Settings'),
      subtitle: l.t('Vikomo na ubora wa majibu', 'Limits and answer quality'),
      bottomBar: !_loaded
          ? null
          : Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              decoration: BoxDecoration(
                color: palette.card,
                border: Border(top: BorderSide(color: palette.border)),
              ),
              child: SafeArea(
                top: false,
                child: FilledButton(
                  onPressed: _saving ? null : _save,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(50),
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: Text(l.t('Hifadhi', 'Save')),
                ),
              ),
            ),
      body: body,
    );
  }
}

class _AiUsersScreen extends StatefulWidget {
  const _AiUsersScreen();

  @override
  State<_AiUsersScreen> createState() => _AiUsersScreenState();
}

class _AiUsersScreenState extends State<_AiUsersScreen> {
  final _search = TextEditingController();
  Timer? _typing;
  List<Map<String, dynamic>>? _rows;
  String? _error;
  int _lookup = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _typing?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final mine = ++_lookup;
    try {
      final res = await context.read<SuperAdminApi>().aiUsers(
        search: _search.text,
      );
      if (!mounted || mine != _lookup) return;
      setState(() {
        _rows = asMaps(res['data']);
        _error = null;
      });
    } catch (e) {
      if (mounted && mine == _lookup) setState(() => _error = friendlyError(e));
    }
  }

  static const _choices = [5, 10, 20, 30, 50, 100];

  Future<void> _edit(Map<String, dynamic> row) async {
    final l = context.read<LocaleProvider>();
    final api = context.read<SuperAdminApi>();
    final id = asInt(row['user_id'])!;
    final own = asInt(row['own_limit']);
    final group = _limitText(l, asInt(row['group_limit']));
    final other = own != null && own != 0 && !_choices.contains(own);

    final picked = await showAppPickerSheet(
      context: context,
      title: s(row['name']),
      searchHint: l.t('Tafuta kikomo…', 'Search limit…'),
      options: [
        AppPickerOption(
          id: 'group',
          label: l.t('Kikomo cha kundi', 'Group limit'),
          subtitle: l.t('Sasa: $group', 'Now: $group'),
          selected: own == null,
        ),
        for (final n in _choices)
          AppPickerOption(
            id: '$n',
            label: l.t('Ujumbe $n kwa siku', '$n messages per day'),
            selected: own == n,
          ),
        AppPickerOption(
          id: 'other',
          label: l.t('Namba nyingine', 'Other number'),
          subtitle: other ? l.t('Sasa: $own', 'Now: $own') : null,
          selected: other,
        ),
        AppPickerOption(
          id: '0',
          label: l.t('Zima AI', 'Turn AI off'),
          subtitle: l.t('Kwa mtu huyu tu', 'Only for this person'),
          selected: own == 0,
        ),
      ],
    );
    if (picked == null || !mounted) return;

    final saved = l.t('Kikomo kimehifadhiwa', 'Limit saved');
    try {
      if (picked.id == 'other') {
        final value = TextEditingController(text: other ? '$own' : '');
        final msg = await showFormSheet(
          context: context,
          title: s(row['name']),
          submitLabel: l.t('Hifadhi', 'Save'),
          fields: (_, _) => [
            BoardTextField(
              label: l.t('Ujumbe kwa siku', 'Messages per day'),
              controller: value,
              hint: l.t('Mfano: 15', 'Example: 15'),
              keyboardType: TextInputType.number,
              errorKey: 'daily_limit',
            ),
          ],
          onSubmit: () async {
            final n = int.tryParse(value.text.trim());
            if (n == null || n < 0 || n > 9999) {
              throw FormError(
                l.t(
                  'Andika namba kati ya 0 na 9999',
                  'Enter a number from 0 to 9999',
                ),
                field: 'daily_limit',
              );
            }
            await api.saveAiUserLimit(id, n);
            return saved;
          },
        );
        if (msg == null || !mounted) return;
      } else {
        await api.saveAiUserLimit(id, int.tryParse(picked.id));
        if (!mounted) return;
      }
      showAppToast(context, saved);
      await _load();
    } catch (e) {
      if (mounted) showAppToast(context, friendlyError(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final rows = _rows;

    final Widget list;
    if (_error != null) {
      list = AppEmptyState(
        title: _error!,
        actionLabel: l.t('Jaribu tena', 'Try again'),
        onAction: _load,
      );
    } else if (rows == null) {
      list = const SkeletonList();
    } else if (rows.isEmpty) {
      list = AppEmptyState(
        title: _search.text.trim().isEmpty
            ? l.t(
                'Hakuna aliyetumia AI leo. Tafuta mtu kwa jina.',
                'Nobody used the AI today. Search for a person.',
              )
            : l.t('Hakuna aliyepatikana', 'No people found'),
      );
    } else {
      list = ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        itemCount: rows.length,
        separatorBuilder: (_, _) => const SizedBox(height: 8),
        itemBuilder: (_, i) {
          final row = rows[i];
          final own = asInt(row['own_limit']);
          final limit = own ?? asInt(row['group_limit']);
          return AppListCard(
            compact: true,
            icon: Icons.person_rounded,
            iconColor: AppColors.primary,
            title: s(row['name']),
            category: [
              s(row['user_type']),
              s(row['school']),
            ].where((e) => e.isNotEmpty).join(' · '),
            status: l.t(
              'Leo: ${row['used_today'] ?? 0}',
              'Today: ${row['used_today'] ?? 0}',
            ),
            statusColor: limit == 0 ? AppColors.error : AppColors.success,
            statusMeta: own == null
                ? l.t(
                    'Kikomo: ${_limitText(l, limit)}',
                    'Limit: ${_limitText(l, limit)}',
                  )
                : l.t(
                    'Kikomo chake: ${_limitText(l, limit)}',
                    'Own limit: ${_limitText(l, limit)}',
                  ),
            onTap: () => _edit(row),
          );
        },
      );
    }

    return AppScreenScaffold(
      title: l.t('Kikomo cha mtu', 'Limit for one person'),
      subtitle: l.t('Bofya mtu kubadilisha', 'Tap a person to change it'),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: TextField(
              controller: _search,
              onChanged: (_) {
                _typing?.cancel();
                _typing = Timer(const Duration(milliseconds: 400), _load);
              },
              decoration:
                  _field(
                    context,
                    hint: l.t(
                      'Jina, simu au namba ya mfanyakazi',
                      'Name, phone or staff number',
                    ),
                  ).copyWith(
                    fillColor: context.palette.card,
                    prefixIcon: const Icon(Icons.search_rounded),
                  ),
            ),
          ),
          Expanded(child: list),
        ],
      ),
    );
  }
}

class _AiRatingsScreen extends StatefulWidget {
  const _AiRatingsScreen();

  @override
  State<_AiRatingsScreen> createState() => _AiRatingsScreenState();
}

class _AiRatingsScreenState extends State<_AiRatingsScreen> {
  bool _good = false;
  List<Map<String, dynamic>>? _rows;
  int _page = 1;
  bool _more = false;
  bool _loadingMore = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load({bool more = false}) async {
    final good = _good;
    final page = more ? _page + 1 : 1;
    if (more) setState(() => _loadingMore = true);
    try {
      final res = await context.read<SuperAdminApi>().aiRatings(
        good: good,
        page: page,
      );
      if (!mounted || good != _good) return;
      setState(() {
        _rows = [if (more) ...?_rows, ...asMaps(res['data'])];
        _page = page;
        _more = page < (asInt(asMap(res['meta'])['last_page']) ?? 1);
        _error = null;
      });
    } catch (e) {
      if (!mounted || good != _good) return;
      if (more) {
        showAppToast(context, friendlyError(e), error: true);
      } else {
        setState(() => _error = friendlyError(e));
      }
    } finally {
      if (mounted && more) setState(() => _loadingMore = false);
    }
  }

  Future<void> _checked(Map<String, dynamic> row) async {
    try {
      await context.read<SuperAdminApi>().markAiRatingChecked(
        asInt(row['id'])!,
      );
      if (mounted) setState(() => _rows?.remove(row));
    } catch (e) {
      if (mounted) showAppToast(context, friendlyError(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final palette = context.palette;
    final rows = _rows;

    final Widget list;
    if (_error != null) {
      list = AppEmptyState(
        title: _error!,
        actionLabel: l.t('Jaribu tena', 'Try again'),
        onAction: _load,
      );
    } else if (rows == null) {
      list = const SkeletonList();
    } else if (rows.isEmpty) {
      list = AppEmptyState(title: l.t('Hakuna majibu hapa', 'No answers here'));
    } else {
      list = ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        itemCount: rows.length + (_more ? 1 : 0),
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (_, i) {
          if (i == rows.length) {
            return TextButton(
              onPressed: _loadingMore ? null : () => _load(more: true),
              child: Text(l.t('Zaidi', 'Load more')),
            );
          }
          final row = rows[i];
          return Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: palette.card,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: palette.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  [
                    s(row['user_type']),
                    s(row['school']),
                    s(row['created_at']).split(' ').first,
                  ].where((e) => e.isNotEmpty).join(' · '),
                  style: _style(context, 11.5, FontWeight.w600, palette.muted),
                ),
                const SizedBox(height: 6),
                Text(
                  s(row['question']),
                  style: _style(context, 14, FontWeight.w800),
                ),
                const SizedBox(height: 6),
                Text(
                  s(row['answer']),
                  style: _style(context, 13, FontWeight.w500),
                ),
                if (!_good)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: () => _checked(row),
                      icon: const Icon(Icons.check_rounded, size: 18),
                      label: Text(l.t('Nimekagua', 'Mark as checked')),
                    ),
                  ),
              ],
            ),
          );
        },
      );
    }

    return AppScreenScaffold(
      title: l.t('Majibu yaliyopimwa', 'Rated answers'),
      subtitle: l.t(
        'Fundisha jibu sahihi kwenye tovuti: Mafunzo ya AI',
        'Teach the right answer on the website: AI Training',
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(
                  value: false,
                  label: Text(l.t('Ya kukagua', 'To check')),
                ),
                ButtonSegment(value: true, label: Text(l.t('Mazuri', 'Good'))),
              ],
              selected: {_good},
              onSelectionChanged: (v) {
                setState(() {
                  _good = v.first;
                  _rows = null;
                  _error = null;
                });
                _load();
              },
            ),
          ),
          Expanded(child: list),
        ],
      ),
    );
  }
}
