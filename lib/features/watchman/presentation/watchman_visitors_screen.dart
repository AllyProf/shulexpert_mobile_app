import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import '../../../core/widgets/skeleton.dart';
import '../../board/presentation/board_widgets.dart';
import '../data/watchman_api.dart';
import 'watchman_visitor_tile.dart';

/// Dedicated Today visitors list — filters + sign in/out.
class WatchmanVisitorsScreen extends StatefulWidget {
  final bool embedded;
  final VoidCallback? onBack;
  final VoidCallback? onRegister;

  const WatchmanVisitorsScreen({
    super.key,
    this.embedded = false,
    this.onBack,
    this.onRegister,
  });

  @override
  State<WatchmanVisitorsScreen> createState() => WatchmanVisitorsScreenState();
}

class WatchmanVisitorsScreenState extends State<WatchmanVisitorsScreen> {
  List<Map<String, dynamic>> _visitors = const [];
  String? _date;
  bool _loading = true;
  String? _error;
  String _filter = 'all';

  Future<void> reload() => _load(soft: true);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load({bool soft = false}) async {
    if (!soft || _visitors.isEmpty) setState(() => _loading = true);
    try {
      final api = context.read<WatchmanApi>();
      final today = await api.visitorsToday();
      if (!mounted) return;
      var list = asMaps(today['data'] ?? today['visitors'] ?? today);
      String? date;
      if (list.isEmpty) {
        final hub = await api.visitorsHub();
        if (!mounted) return;
        final data = asMap(hub['data'] ?? hub);
        list = asMaps(data['visitors']);
        date = s(data['date']);
      } else if (list.isNotEmpty) {
        date = s(list.first['visitDate']);
      }
      setState(() {
        _visitors = list;
        _date = date;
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

  List<Map<String, dynamic>> get _filtered {
    if (_filter == 'all') return _visitors;
    return _visitors.where((v) {
      final inAt = s(v['signedInAt']).isNotEmpty;
      final outAt = s(v['signedOutAt']).isNotEmpty;
      if (_filter == 'on_site') return inAt && !outAt;
      if (_filter == 'done') return inAt && outAt;
      return true;
    }).toList();
  }

  Future<void> _signIn(Map<String, dynamic> v) async {
    if (!await confirmAction(
      context,
      sw: 'Mruhusu mgeni huyu kuingia?',
      en: 'Sign this visitor in?',
    )) {
      return;
    }
    if (!mounted) return;
    final id = asInt(v['visitorID']);
    if (id == null) return;
    final api = context.read<WatchmanApi>();
    final l = context.read<LocaleProvider>();
    try {
      final res = await api.signIn(
        visitorId: id,
        officeVisited: s(v['officeVisited']),
      );
      if (!mounted) return;
      showAppToast(
        context,
        s(res['message']).isEmpty
            ? l.t('Ameingia', 'Signed in')
            : s(res['message']),
      );
      await _load(soft: true);
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, friendlyError(e), error: true);
    }
  }

  Future<void> _signOut(Map<String, dynamic> v) async {
    if (!await confirmAction(
      context,
      sw: 'Mtoe mgeni huyu?',
      en: 'Sign this visitor out?',
    )) {
      return;
    }
    if (!mounted) return;
    final id = asInt(v['visitorID']);
    if (id == null) return;
    final api = context.read<WatchmanApi>();
    final l = context.read<LocaleProvider>();
    try {
      final res = await api.signOut(visitorId: id);
      if (!mounted) return;
      showAppToast(
        context,
        s(res['message']).isEmpty
            ? l.t('Ametoka', 'Signed out')
            : s(res['message']),
      );
      await _load(soft: true);
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, friendlyError(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final list = _filtered;
    final subtitle = [
      l.t('Orodha ya leo', "Today's list"),
      if ((_date ?? '').isNotEmpty) _date!,
    ].join(' · ');

    return AppScreenScaffold(
      title: l.t('Wageni leo', 'Visitors today'),
      subtitle: subtitle,
      showBack: !widget.embedded || widget.onBack != null,
      onBack: widget.onBack,
      floatingActionButton: widget.onRegister == null
          ? null
          : boardFab(context, l.t('Sajili', 'Register'), widget.onRegister!),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: WatchmanFilterChips(
              value: _filter,
              onChanged: (v) => setState(() => _filter = v),
            ),
          ),
          Expanded(
            child: _loading && _visitors.isEmpty
                ? const SkeletonList()
                : _error != null && _visitors.isEmpty
                ? AppEmptyState(
                    title: _error!,
                    actionLabel: l.t('Jaribu tena', 'Try again'),
                    onAction: _load,
                  )
                : RefreshIndicator(
                    color: AppColors.primary,
                    onRefresh: () => _load(soft: true),
                    child: list.isEmpty
                        ? ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            children: [
                              AppEmptyState(
                                title: l.t('Hakuna wageni', 'No visitors'),
                                subtitle: l.t(
                                  'Bonyeza Sajili kuongeza mgeni.',
                                  'Tap Register to add a guest.',
                                ),
                                imageHeight: 180,
                                actionLabel: widget.onRegister == null
                                    ? null
                                    : l.t('Sajili', 'Register'),
                                onAction: widget.onRegister,
                              ),
                            ],
                          )
                        : ListView.separated(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 110),
                            itemCount: list.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 8),
                            itemBuilder: (_, i) => WatchmanVisitorTile(
                              visitor: list[i],
                              onSignIn: () => _signIn(list[i]),
                              onSignOut: () => _signOut(list[i]),
                            ),
                          ),
                  ),
          ),
        ],
      ),
    );
  }
}
