import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import '../../../core/widgets/skeleton.dart';
import '../../board/presentation/board_widgets.dart';
import '../data/super_admin_api.dart';
import '../data/super_admin_provider.dart';

class SuperAdminInquiryDetailScreen extends StatefulWidget {
  final int inquiryId;
  const SuperAdminInquiryDetailScreen({super.key, required this.inquiryId});

  @override
  State<SuperAdminInquiryDetailScreen> createState() =>
      _SuperAdminInquiryDetailScreenState();
}

class _SuperAdminInquiryDetailScreenState
    extends State<SuperAdminInquiryDetailScreen> {
  Map<String, dynamic>? _data;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res =
          await context.read<SuperAdminApi>().inquiry(widget.inquiryId);
      if (!mounted) return;
      final data = asMap(res['data'] ?? res);
      final nested = asMap(data['inquiry']);
      setState(() {
        _data = nested.isNotEmpty ? nested : data;
        _loading = false;
      });
      context.read<SuperAdminProvider>().refreshUnread();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e is FormError ? e.message : friendlyError(e);
        _loading = false;
      });
    }
  }

  Widget _kv(String label, String value, {bool last = false}) {
    if (value.isEmpty) return const SizedBox.shrink();
    final palette = context.palette;
    return Container(
      decoration: BoxDecoration(
        border: last
            ? null
            : Border(bottom: BorderSide(color: palette.border, width: 0.8)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 118,
            child: Text(
              label,
              style: TextStyle(
                fontFamily: 'Century Gothic',
                fontWeight: FontWeight.w700,
                fontSize: 12.5,
                color: palette.muted,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontFamily: 'Century Gothic',
                fontWeight: FontWeight.w700,
                fontSize: 13.5,
                color: palette.text,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _table(String heading, List<(String, String)> rows) {
    final visible = [for (final r in rows) if (r.$2.isNotEmpty) r];
    if (visible.isEmpty) return const SizedBox.shrink();
    final palette = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          heading.toUpperCase(),
          style: TextStyle(
            fontFamily: 'Century Gothic',
            fontWeight: FontWeight.w700,
            fontSize: 12,
            letterSpacing: 0.4,
            color: palette.muted,
          ),
        ),
        const SizedBox(height: 8),
        Material(
          color: palette.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: palette.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (var i = 0; i < visible.length; i++)
                _kv(
                  visible[i].$1,
                  visible[i].$2,
                  last: i == visible.length - 1,
                ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final row = _data ?? const <String, dynamic>{};
    final wasUnread = row['was_unread'] == true;

    Widget body;
    if (_loading && _data == null) {
      body = const SkeletonList();
    } else if (_data == null) {
      body = AppEmptyState(
        title: _error ?? l.t('Kuna tatizo', 'Something went wrong'),
        actionLabel: l.t('Jaribu tena', 'Try again'),
        onAction: _load,
      );
    } else {
      body = RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
          children: [
            if (wasUnread)
              Container(
                margin: const EdgeInsets.only(bottom: 14),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  l.t('Imewekwa kama imesomwa', 'Marked as read'),
                  style: const TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
                ),
              ),
            _table(l.t('Maelezo', 'Particulars'), [
              (l.t('Jina', 'Name'), s(row['name'])),
              (l.t('Simu', 'Phone'), s(row['phone'])),
              (l.t('Barua pepe', 'Email'), s(row['email'])),
              (l.t('Kichwa', 'Subject'), s(row['subject'])),
              (
                l.t('Tarehe', 'Date'),
                s(row['created_human'] ?? row['created_at']),
              ),
              (
                l.t('Hali', 'Status'),
                wasUnread ||
                        row['is_unread'] == true ||
                        s(row['status']).toLowerCase() == 'unread'
                    ? l.t('Mpya', 'New')
                    : l.t('Imesomwa', 'Read'),
              ),
            ]),
            const SizedBox(height: 18),
            _table(l.t('Ujumbe', 'Message'), [
              (l.t('Ujumbe', 'Message'), s(row['message'])),
            ]),
          ],
        ),
      );
    }

    final phone = s(row['phone']).replaceAll(' ', '');
    final email = s(row['email']);

    return AppScreenScaffold(
      title: s(row['subject']).isEmpty
          ? l.t('Swali', 'Inquiry')
          : s(row['subject']),
      subtitle: s(row['name']),
      actions: [
        if (phone.isNotEmpty)
          IconButton(
            tooltip: l.t('Piga simu', 'Call'),
            onPressed: () => launchUrl(Uri(scheme: 'tel', path: phone)),
            icon: const Icon(Icons.call_rounded, color: Colors.white),
          ),
        if (email.isNotEmpty)
          IconButton(
            tooltip: l.t('Barua pepe', 'Email'),
            onPressed: () => launchUrl(Uri.parse('mailto:$email')),
            icon: const Icon(Icons.email_outlined, color: Colors.white),
          ),
      ],
      body: body,
    );
  }
}
