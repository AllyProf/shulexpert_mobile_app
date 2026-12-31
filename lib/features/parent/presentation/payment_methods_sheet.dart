import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_feedback.dart';

class _PayChannel {
  final String name;
  final String ussd;
  final Color color;
  final String mark;
  final String? logo;

  const _PayChannel({
    required this.name,
    required this.ussd,
    required this.color,
    required this.mark,
    this.logo,
  });
}

const _mobileChannels = <_PayChannel>[
  _PayChannel(
    name: 'HaloPesa',
    ussd: '*150*88#',
    color: Color(0xFFE65100),
    mark: 'H',
    logo: 'assets/images/pay/halopesa.png',
  ),
  _PayChannel(
    name: 'M-Pesa',
    ussd: '*150*00#',
    color: Color(0xFFD32F2F),
    mark: 'M',
    logo: 'assets/images/pay/mpesa.png',
  ),
  _PayChannel(
    name: 'Mixx by Yas',
    ussd: '*150*01#',
    color: Color(0xFF6A1B9A),
    mark: 'Mixx',
    logo: 'assets/images/pay/yas.png',
  ),
  _PayChannel(
    name: 'Airtel Money',
    ussd: '*150*60#',
    color: Color(0xFFE53935),
    mark: 'airtel',
    logo: 'assets/images/pay/airtel.png',
  ),
  _PayChannel(
    name: 'SelcomPay',
    ussd: '*150*35#',
    color: Color(0xFFC62828),
    mark: 'S',
    logo: 'assets/images/pay/selcom.png',
  ),
];

const _bankChannels = <_PayChannel>[
  _PayChannel(
    name: 'CRDB Bank',
    ussd: '*150*03#',
    color: Color(0xFF2E7D32),
    mark: 'CRDB',
    logo: 'assets/images/pay/crdb.png',
  ),
  _PayChannel(
    name: 'NBC Bank',
    ussd: '*150*68#',
    color: Color(0xFFB71C1C),
    mark: 'NBC',
    logo: 'assets/images/pay/nbc.png',
  ),
  _PayChannel(
    name: 'NMB Bank',
    ussd: '*150*66#',
    color: Color(0xFF1565C0),
    mark: 'NMB',
    logo: 'assets/images/pay/nmb.jpg',
  ),
];

/// Pay now → Mobile / Bank → provider list → copy control number + USSD.
Future<void> openPaymentMethods({
  required BuildContext context,
  required LocaleProvider locale,
  String controlNumber = '',
}) async {
  final kind = await _showKindSheet(context, locale);
  if (!context.mounted || kind == null) return;
  final mobile = kind == 'mobile';
  final channel = await _showChannelSheet(
    context,
    locale,
    title: mobile
        ? locale.t('Chagua mtandao', 'Select Merchants')
        : locale.t('Chagua benki', 'Select Bank'),
    channels: mobile ? _mobileChannels : _bankChannels,
    searchable: !mobile,
  );
  if (!context.mounted || channel == null) return;
  await _openUssd(context, locale, channel, controlNumber);
}

Future<String?> _showKindSheet(
  BuildContext context,
  LocaleProvider locale,
) {
  final palette = context.palette;
  return showModalBottomSheet<String>(
    context: context,
    useRootNavigator: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      return Material(
        color: palette.sheet,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: palette.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  locale.t('Njia ya malipo', 'Payment method'),
                  style: TextStyle(
                    fontFamily: 'Century Gothic',
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: palette.text,
                  ),
                ),
                const SizedBox(height: 16),
                _KindTile(
                  icon: Icons.phone_android_rounded,
                  title: locale.t('Simu / Mobile', 'Mobile'),
                  subtitle: locale.t(
                    'M-Pesa, Mixx, Airtel, HaloPesa…',
                    'M-Pesa, Mixx, Airtel, HaloPesa…',
                  ),
                  onTap: () => Navigator.pop(ctx, 'mobile'),
                ),
                const SizedBox(height: 10),
                _KindTile(
                  icon: Icons.account_balance_rounded,
                  title: locale.t('Benki', 'Bank'),
                  subtitle: locale.t(
                    'CRDB, NBC, NMB, I&M…',
                    'CRDB, NBC, NMB, I&M…',
                  ),
                  onTap: () => Navigator.pop(ctx, 'bank'),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

Future<_PayChannel?> _showChannelSheet(
  BuildContext context,
  LocaleProvider locale, {
  required String title,
  required List<_PayChannel> channels,
  required bool searchable,
}) {
  return showModalBottomSheet<_PayChannel>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _ChannelSheet(
      title: title,
      channels: channels,
      searchable: searchable,
      searchHint: locale.t('Tafuta', 'Search'),
    ),
  );
}

Future<void> _openUssd(
  BuildContext context,
  LocaleProvider locale,
  _PayChannel channel,
  String control,
) async {
  if (control.trim().isNotEmpty) {
    await Clipboard.setData(ClipboardData(text: control.trim()));
    if (context.mounted) {
      showAppToast(
        context,
        locale.t(
          'Namba ya control imenakiliwa. Fungua ${channel.name}.',
          'Control number copied. Opening ${channel.name}.',
        ),
        animate: false,
      );
    }
  }
  final code = channel.ussd.trim();
  if (code.isEmpty) {
    if (context.mounted) {
      showAppToast(
        context,
        locale.t(
          'Fungua programu ya ${channel.name} kukamilisha malipo.',
          'Open the ${channel.name} app to finish payment.',
        ),
        animate: false,
      );
    }
    return;
  }
  final uri = Uri.parse('tel:${code.replaceAll('#', '%23')}');
  if (await canLaunchUrl(uri)) {
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }
}

class _KindTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _KindTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Material(
      color: palette.chip,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          child: Row(
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: AppColors.primary.withValues(alpha: 0.12),
                child: Icon(icon, color: AppColors.primary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: palette.text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 12,
                        color: palette.muted,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: palette.muted),
            ],
          ),
        ),
      ),
    );
  }
}

class _ChannelSheet extends StatefulWidget {
  final String title;
  final List<_PayChannel> channels;
  final bool searchable;
  final String searchHint;

  const _ChannelSheet({
    required this.title,
    required this.channels,
    required this.searchable,
    required this.searchHint,
  });

  @override
  State<_ChannelSheet> createState() => _ChannelSheetState();
}

class _ChannelSheetState extends State<_ChannelSheet> {
  final _query = TextEditingController();
  bool _searching = false;

  void _toggleSearch() {
    setState(() {
      _searching = !_searching;
      if (!_searching) _query.clear();
    });
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final q = _query.text.trim().toLowerCase();
    final list = q.isEmpty
        ? widget.channels
        : widget.channels
            .where((c) => c.name.toLowerCase().contains(q))
            .toList();
    final media = MediaQuery.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: Container(
        height: media.size.height * (widget.searchable ? 0.72 : 0.62),
        decoration: BoxDecoration(
          color: palette.sheet,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: palette.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
              child: Row(
                children: [
                  if (widget.searchable)
                    IconButton(
                      onPressed: _toggleSearch,
                      icon: Icon(
                        _searching
                            ? Icons.arrow_back_rounded
                            : Icons.search_rounded,
                        color: _searching ? AppColors.primary : palette.muted,
                      ),
                    )
                  else
                    const SizedBox(width: 48),
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 200),
                      child: _searching
                          ? TextField(
                              key: const ValueKey('search'),
                              controller: _query,
                              autofocus: true,
                              onChanged: (_) => setState(() {}),
                              style: TextStyle(
                                fontFamily: 'Century Gothic',
                                color: palette.text,
                                fontWeight: FontWeight.w600,
                              ),
                              cursorColor: AppColors.primary,
                              decoration: InputDecoration(
                                hintText: widget.searchHint,
                                hintStyle: TextStyle(
                                  fontFamily: 'Century Gothic',
                                  color: palette.muted,
                                ),
                                isDense: true,
                                filled: true,
                                fillColor: palette.chip,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 10,
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(14),
                                  borderSide: BorderSide.none,
                                ),
                              ),
                            )
                          : Text(
                              widget.title,
                              key: const ValueKey('title'),
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontFamily: 'Century Gothic',
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                                color: palette.text,
                              ),
                            ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: Icon(Icons.close_rounded, color: palette.muted),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView.separated(
                itemCount: list.length,
                separatorBuilder: (_, _) => Divider(
                  height: 1,
                  indent: 72,
                  color: palette.divider,
                ),
                itemBuilder: (_, i) {
                  final c = list[i];
                  return ListTile(
                    onTap: () => Navigator.pop(context, c),
                    leading: _ChannelLogo(channel: c),
                    title: Text(
                      c.name,
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                        color: palette.text,
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChannelLogo extends StatelessWidget {
  final _PayChannel channel;
  const _ChannelLogo({required this.channel});

  @override
  Widget build(BuildContext context) {
    final mark = FittedBox(
      fit: BoxFit.scaleDown,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Text(
          channel.mark,
          style: TextStyle(
            fontFamily: 'Century Gothic',
            fontWeight: FontWeight.w800,
            fontSize: channel.mark.length > 3 ? 9 : 13,
            color: Colors.white,
          ),
        ),
      ),
    );
    final logo = channel.logo;
    if (logo == null) {
      return CircleAvatar(
        radius: 22,
        backgroundColor: channel.color,
        child: mark,
      );
    }
    return Container(
      width: 44,
      height: 44,
      padding: const EdgeInsets.all(7),
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        border: Border.all(color: context.palette.border),
      ),
      child: Image.asset(
        logo,
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => CircleAvatar(
          radius: 15,
          backgroundColor: channel.color,
          child: mark,
        ),
      ),
    );
  }
}
