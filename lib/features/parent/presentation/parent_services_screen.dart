import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import '../../../core/widgets/pressable.dart';
import '../../auth/data/auth_provider.dart';
import '../data/parent_provider.dart';

class ParentServicesScreen extends StatefulWidget {
  final bool embedded;
  final VoidCallback? onBack;

  const ParentServicesScreen({super.key, this.embedded = false, this.onBack});

  @override
  State<ParentServicesScreen> createState() => _ParentServicesScreenState();
}

class _ParentServicesScreenState extends State<ParentServicesScreen> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<ParentProvider>().refreshPocketMoneyFlag();
    });
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleProvider>();
    final auth = context.watch<AuthProvider>();
    final parent = context.watch<ParentProvider>();
    final childLabel = auth.contextLabel.isEmpty
        ? locale.t('Watoto', 'Children')
        : auth.contextLabel;

    final items = [
      _ParentItem(
        id: 'results',
        icon: Icons.assignment_turned_in_rounded,
        color: const Color(0xFF1565C0),
        title: locale.t('Matokeo ya mitihani', 'Exam results'),
        badge: parent.unreadResults,
        onTap: () => context.push('/parent-results'),
      ),
      _ParentItem(
        id: 'report',
        icon: Icons.description_rounded,
        color: const Color(0xFF6A1B9A),
        title: locale.t('Ripoti ya mwanafunzi', 'Student report'),
        onTap: () => context.push('/parent-report'),
      ),
      _ParentItem(
        id: 'attendance',
        icon: Icons.fact_check_rounded,
        color: const Color(0xFF00897B),
        title: locale.t('Mahudhurio ya mfumo', 'System attendance'),
        onTap: () => context.push('/attendance'),
      ),
      _ParentItem(
        id: 'fingerprint',
        icon: Icons.fingerprint_rounded,
        color: const Color(0xFF455A64),
        title: locale.t('Alama za vidole', 'Fingerprints'),
        onTap: () => context.push('/parent-fingerprint'),
      ),
      _ParentItem(
        id: 'subjects',
        icon: Icons.menu_book_rounded,
        color: const Color(0xFF7E57C2),
        title: locale.t('Masomo', 'Subjects'),
        onTap: () => context.push('/parent-subjects'),
      ),
      _ParentItem(
        id: 'package',
        icon: Icons.inventory_2_rounded,
        color: const Color(0xFFEF6C00),
        title: locale.t('Home package', 'Home package'),
        badge: parent.unreadHomePackages,
        onTap: () => context.push('/parent-home-packages'),
      ),
      _ParentItem(
        id: 'notes',
        icon: Icons.sticky_note_2_rounded,
        color: const Color(0xFF00897B),
        title: locale.t('Notes', 'Notes'),
        badge: parent.unreadNotes,
        onTap: () => context.push('/parent-notes'),
      ),
      _ParentItem(
        id: 'past',
        icon: Icons.history_edu_rounded,
        color: const Color(0xFF455A64),
        title: locale.t('Past papers', 'Past papers'),
        badge: parent.unreadPastPapers,
        onTap: () => context.push('/parent-past-papers'),
      ),
      _ParentItem(
        id: 'notebook',
        icon: Icons.edit_note_rounded,
        color: const Color(0xFF00897B),
        title: locale.t('Daftari langu', 'My Notebook'),
        onTap: () => context.push('/notebook'),
      ),
      _ParentItem(
        id: 'pay',
        icon: Icons.payment_rounded,
        color: AppColors.primary,
        title: locale.t('Fanya malipo', 'Make payment'),
        onTap: () => context.push('/parent-payments'),
      ),
      _ParentItem(
        id: 'fees',
        icon: Icons.account_balance_wallet_rounded,
        color: const Color(0xFFC62828),
        title: locale.t('Muhtasari wa ada', 'Fees summary'),
        onTap: () => context.push('/fees'),
      ),
      if (parent.hasPocketMoney)
        _ParentItem(
          id: 'pocket_money',
          icon: Icons.savings_rounded,
          color: const Color(0xFF2E7D32),
          title: locale.t('Pochi', 'Pocket money'),
          onTap: () => context.push('/parent-pocket-money'),
        ),
      _ParentItem(
        id: 'permissions',
        icon: Icons.assignment_ind_rounded,
        color: const Color(0xFF6A1B9A),
        title: locale.t('Ruhusa', 'Permissions'),
        onTap: () => context.push('/parent-permissions'),
      ),
      if (parent.hasAnnouncements)
        _ParentItem(
          id: 'announcements',
          icon: Icons.campaign_rounded,
          color: const Color(0xFFEF6C00),
          title: locale.t('Matangazo', 'Announcements'),
          badge: parent.unreadAnnouncements,
          onTap: () => context.push('/parent-announcements'),
        ),
    ];

    bool matches(_ParentItem item) {
      final q = _query.toLowerCase();
      if (q.isEmpty) return true;
      return item.title.toLowerCase().contains(q) ||
          childLabel.toLowerCase().contains(q);
    }

    final filtered = items.where(matches).toList();

    return AppScreenScaffold(
      title: locale.t('Huduma za mzazi', 'Parent services'),
      subtitle: locale.t('Menyu ya portal', 'Portal menu'),
      showBack: !widget.embedded || widget.onBack != null,
      onBack: widget.onBack,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: TextField(
              controller: _search,
              onChanged: (v) => setState(() => _query = v),
              style: const TextStyle(
                fontFamily: 'Century Gothic',
                fontWeight: FontWeight.w600,
              ),
              decoration: InputDecoration(
                hintText: locale.t('Tafuta huduma…', 'Search services…'),
                prefixIcon: const Icon(Icons.search_rounded),
                filled: true,
                fillColor: context.palette.card,
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: context.palette.border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: context.palette.border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(
                    color: AppColors.primary,
                    width: 1.4,
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: filtered.isEmpty
                ? AppEmptyState(
                    title: locale.t('Hakuna huduma', 'No services'),
                    subtitle: locale.t(
                      'Hakuna huduma zinazolingana na utafutaji.',
                      'No services match your search.',
                    ),
                  )
                : GridView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    itemCount: filtered.length,
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 4,
                          mainAxisSpacing: 10,
                          crossAxisSpacing: 10,
                          childAspectRatio: 0.68,
                        ),
                    itemBuilder: (context, i) {
                      final item = filtered[i];
                      final palette = context.palette;
                      return Pressable(
                        delay: Duration(milliseconds: 30 * (i % 10)),
                        onTap: item.onTap,
                        child: Container(
                          padding: const EdgeInsets.fromLTRB(4, 10, 4, 8),
                          decoration: BoxDecoration(
                            color: palette.chip,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Badge(
                                isLabelVisible: item.badge > 0,
                                label: Text('${item.badge}'),
                                child: Icon(
                                  item.icon,
                                  color: item.color,
                                  size: 28,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                item.title,
                                textAlign: TextAlign.center,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: 'Century Gothic',
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: palette.text,
                                  height: 1.15,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _ParentItem {
  final String id;
  final IconData icon;
  final Color color;
  final String title;
  final int badge;
  final VoidCallback onTap;

  const _ParentItem({
    required this.id,
    required this.icon,
    required this.color,
    required this.title,
    required this.onTap,
    this.badge = 0,
  });
}
