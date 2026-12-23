import 'package:flutter/material.dart';

import '../../../core/widgets/skeleton.dart';

import '../../../core/api/api_exception.dart';

import 'package:provider/provider.dart';

import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_list_card.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import '../../auth/data/auth_provider.dart';
import '../../parent/data/parent_api.dart';

class StudentsScreen extends StatefulWidget {
  final bool embedded;

  const StudentsScreen({super.key, this.embedded = false});

  @override
  State<StudentsScreen> createState() => _StudentsScreenState();
}

class _StudentsScreenState extends State<StudentsScreen> {
  final _search = TextEditingController();
  String _query = '';
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _children = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await context.read<ParentApi>().children();
      final data = (res['data'] as Map?)?.cast<String, dynamic>() ?? res;
      final list = data['children'] ?? res['children'] ?? data;
      final auth = context.read<AuthProvider>();
      final children = list is List
          ? list.whereType<Map>().map((e) => e.cast<String, dynamic>()).toList()
          : auth.children;
      if (!mounted) return;
      setState(() {
        _children = children;
        _loading = false;
      });
    } catch (e) {
      final fallback = context.read<AuthProvider>().children;
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = friendlyError(e);
        _children = fallback;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleProvider>();
    final auth = context.watch<AuthProvider>();
    final filtered = _children.where((c) {
      final q = _query.toLowerCase();
      if (q.isEmpty) return true;
      return '${c['full_name']}'.toLowerCase().contains(q) ||
          '${c['admission_number']}'.toLowerCase().contains(q) ||
          '${c['class_label']}'.toLowerCase().contains(q);
    }).toList();

    return AppScreenScaffold(
      title: locale.t('Watoto wangu', 'My children'),
      subtitle: locale.t(
        '${filtered.length} waliosajiliwa',
        '${filtered.length} enrolled',
      ),
      showBack: !widget.embedded,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: TextField(
              controller: _search,
              onChanged: (v) => setState(() => _query = v),
              decoration: InputDecoration(
                hintText: locale.t('Tafuta…', 'Search…'),
                prefixIcon: const Icon(Icons.search_rounded),
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          Expanded(
            child: _loading
                ? const SkeletonList()
                : RefreshIndicator(
                    color: AppColors.primary,
                    onRefresh: () async {
                      await auth.refreshParentProfile();
                      await _load();
                    },
                    child: filtered.isEmpty
                        ? ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            children: [
                              SizedBox(
                                height:
                                    MediaQuery.of(context).size.height * 0.55,
                                child: AppEmptyState(
                                  title:
                                      _error ??
                                      locale.t(
                                        'Hakuna watoto',
                                        'No children found',
                                      ),
                                  subtitle: locale.t(
                                    'Watoto waliosajiliwa wataonekana hapa.',
                                    'Linked children will appear here.',
                                  ),
                                ),
                              ),
                            ],
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                            itemCount: filtered.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 10),
                            itemBuilder: (context, i) {
                              final c = filtered[i];
                              final active =
                                  '${c['status'] ?? ''}'.toLowerCase() ==
                                  'active';
                              return AppListCard(
                                icon: Icons.child_care_rounded,
                                iconColor: AppColors.primary,
                                title: '${c['full_name'] ?? ''}',
                                category: '${c['class_label'] ?? ''}',
                                meta: '${c['admission_number'] ?? ''}',
                                status: active
                                    ? locale.t('Hai', 'Active')
                                    : '${c['status'] ?? ''}',
                                statusColor: active
                                    ? AppColors.success
                                    : AppColors.warning,
                                trailing: '${c['gender'] ?? ''}',
                                onTap: () => auth.setSelectedChild(c),
                              );
                            },
                          ),
                  ),
          ),
        ],
      ),
    );
  }
}
