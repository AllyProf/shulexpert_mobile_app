import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_screen_scaffold.dart';
import '../../../core/widgets/skeleton.dart';
import '../../board/presentation/board_widgets.dart';
import '../data/super_admin_api.dart';
import '../data/super_admin_provider.dart';
import 'super_admin_widgets.dart';

class SuperAdminRequestDetailScreen extends StatefulWidget {
  final int requestId;
  const SuperAdminRequestDetailScreen({super.key, required this.requestId});

  @override
  State<SuperAdminRequestDetailScreen> createState() =>
      _SuperAdminRequestDetailScreenState();
}

class _SuperAdminRequestDetailScreenState
    extends State<SuperAdminRequestDetailScreen> {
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
      final res = await context
          .read<SuperAdminApi>()
          .registrationRequest(widget.requestId);
      if (!mounted) return;
      final data = extractSaData(res);
      final nested = asMap(data['request']);
      setState(() {
        _data = nested.isNotEmpty ? nested : data;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e is FormError ? e.message : friendlyError(e);
        _loading = false;
      });
    }
  }

  Future<void> _notesAction({
    required bool verify,
  }) async {
    final l = context.read<LocaleProvider>();
    final notes = TextEditingController();
    final msg = await showFormSheet(
      context: context,
      title: verify
          ? l.t('Weka tayari', 'Mark Ready')
          : l.t('Kataa ombi', 'Reject request'),
      submitLabel: verify ? l.t('Thibitisha', 'Verify') : l.t('Kataa', 'Reject'),
      fields: (ctx, set) => [
        BoardTextField(
          label: l.t('Maelezo (si lazima)', 'Notes (optional)'),
          controller: notes,
          maxLines: 4,
        ),
      ],
      onSubmit: () async {
        final api = context.read<SuperAdminApi>();
        final res = verify
            ? await api.verifyRegistration(
                widget.requestId,
                notes: notes.text,
              )
            : await api.rejectRegistration(
                widget.requestId,
                notes: notes.text,
              );
        return s(res['message']).isEmpty
            ? (verify
                ? l.t('Imewekwa tayari', 'Marked Ready')
                : l.t('Imekataliwa', 'Rejected'))
            : s(res['message']);
      },
    );
    notes.dispose();
    if (!mounted || msg == null) return;
    showAppToast(context, msg);
    context.read<SuperAdminProvider>().refreshBadges();
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.watch<LocaleProvider>();
    final row = _data ?? const <String, dynamic>{};
    final phone = s(row['phone'] ?? row['contact_phone']).replaceAll(' ', '');
    final email = s(row['email'] ?? row['contact_email']);
    final canVerify = row['can_verify'] != false &&
        s(row['status']).toLowerCase() != 'ready' &&
        s(row['status']).toLowerCase() != 'rejected';
    final canReject = row['can_reject'] != false &&
        s(row['status']).toLowerCase() != 'rejected';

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
            saTable(context, l.t('Shule', 'School'), [
              (
                l.t('Jina', 'Name'),
                s(row['school_name'] ?? row['institution_name'] ?? row['name']),
              ),
              (l.t('Mkoa', 'Region'), s(row['region'])),
              (l.t('Wilaya', 'District'), s(row['district'])),
              (l.t('Aina', 'Type'), s(row['school_type'] ?? row['type'])),
              (l.t('Hali', 'Status'), s(row['status'])),
              (
                l.t('Tarehe', 'Date'),
                s(row['created_human'] ?? row['created_at']),
              ),
            ]),
            const SizedBox(height: 18),
            saTable(context, l.t('Mwombaji', 'Applicant'), [
              (
                l.t('Jina', 'Name'),
                s(row['contact_name'] ?? row['applicant_name']),
              ),
              (l.t('Simu', 'Phone'), s(row['phone'] ?? row['contact_phone'])),
              (
                l.t('Barua pepe', 'Email'),
                s(row['email'] ?? row['contact_email']),
              ),
              (l.t('Maelezo', 'Notes'), s(row['notes'] ?? row['applicant_notes'])),
            ]),
            if (s(row['admin_notes']).isNotEmpty) ...[
              const SizedBox(height: 18),
              saTable(context, l.t('Maelezo ya admin', 'Admin notes'), [
                (l.t('Maelezo', 'Notes'), s(row['admin_notes'])),
              ]),
            ],
          ],
        ),
      );
    }

    return AppScreenScaffold(
      title: s(row['school_name'] ?? row['name']).isEmpty
          ? l.t('Ombi', 'Request')
          : s(row['school_name'] ?? row['name']),
      subtitle: s(row['status']),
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
      bottomBar: _data == null || (!canVerify && !canReject)
          ? null
          : Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              decoration: BoxDecoration(
                color: context.palette.card,
                border: Border(
                  top: BorderSide(color: context.palette.border),
                ),
              ),
              child: SafeArea(
                top: false,
                child: Row(
                  children: [
                    if (canReject)
                      Expanded(
                        child: SizedBox(
                          height: 50,
                          child: ElevatedButton(
                            onPressed: () => _notesAction(verify: false),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: AppColors.primary,
                              elevation: 0,
                              side: const BorderSide(
                                color: AppColors.primary,
                                width: 1.5,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            child: Text(
                              l.t('Kataa', 'Reject'),
                              style: const TextStyle(
                                fontFamily: 'Century Gothic',
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                      ),
                    if (canVerify && canReject) const SizedBox(width: 10),
                    if (canVerify)
                      Expanded(
                        child: SizedBox(
                          height: 50,
                          child: ElevatedButton(
                            onPressed: () => _notesAction(verify: true),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            child: Text(
                              l.t('Tayari', 'Mark Ready'),
                              style: const TextStyle(
                                fontFamily: 'Century Gothic',
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
      body: body,
    );
  }
}
