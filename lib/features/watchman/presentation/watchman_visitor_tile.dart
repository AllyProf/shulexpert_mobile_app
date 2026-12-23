import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/l10n/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../board/presentation/board_widgets.dart';

const _green = Color(0xFF2E7D32);
const _orange = Color(0xFFEF6C00);
const _blue = Color(0xFF1565C0);

/// Compact visitor row — smaller than AppListCard.
class WatchmanVisitorTile extends StatelessWidget {
  final Map<String, dynamic> visitor;
  final VoidCallback onSignIn;
  final VoidCallback onSignOut;

  const WatchmanVisitorTile({
    super.key,
    required this.visitor,
    required this.onSignIn,
    required this.onSignOut,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l = context.watch<LocaleProvider>();
    final signedIn = s(visitor['signedInAt']).isNotEmpty;
    final signedOut = s(visitor['signedOutAt']).isNotEmpty;
    final onSite = signedIn && !signedOut;

    final status = !signedIn
        ? l.t('Haijaingia', 'Not in')
        : onSite
        ? l.t('Ndani', 'On site')
        : l.t('Ametoka', 'Done');
    final color = !signedIn
        ? palette.muted
        : onSite
        ? _orange
        : _green;

    final detail = [
      s(visitor['contact']),
      s(visitor['occupation']),
      s(visitor['officeVisited']),
      s(visitor['reason']),
    ].where((e) => e.isNotEmpty).join(' · ');

    return Material(
      color: palette.card,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: palette.border, width: 0.8),
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                !signedIn
                    ? Icons.person_outline_rounded
                    : onSite
                    ? Icons.login_rounded
                    : Icons.check_circle_rounded,
                color: color,
                size: 18,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s(visitor['name']),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Century Gothic',
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                      color: palette.text,
                    ),
                  ),
                  if (detail.isNotEmpty)
                    Text(
                      detail,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Century Gothic',
                        fontSize: 11,
                        color: palette.muted,
                      ),
                    ),
                  Text(
                    status,
                    style: TextStyle(
                      fontFamily: 'Century Gothic',
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: color,
                    ),
                  ),
                ],
              ),
            ),
            if (!signedIn)
              TextButton(
                onPressed: onSignIn,
                style: TextButton.styleFrom(
                  foregroundColor: _blue,
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                child: Text(
                  l.t('Ingia', 'Sign In'),
                  style: const TextStyle(
                    fontFamily: 'Century Gothic',
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                  ),
                ),
              )
            else if (onSite)
              TextButton(
                onPressed: onSignOut,
                style: TextButton.styleFrom(
                  foregroundColor: _orange,
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                child: Text(
                  l.t('Toka', 'Sign Out'),
                  style: const TextStyle(
                    fontFamily: 'Century Gothic',
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class WatchmanFilterChips extends StatelessWidget {
  final String value;
  final ValueChanged<String> onChanged;
  const WatchmanFilterChips({
    super.key,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l = context.watch<LocaleProvider>();
    final items = [
      ('all', l.t('Wote', 'All')),
      ('on_site', l.t('Ndani', 'On site')),
      ('done', l.t('Wametoka', 'Done')),
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final it in items) ...[
            ChoiceChip(
              label: Text(
                it.$2,
                style: TextStyle(
                  fontFamily: 'Century Gothic',
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                  color: value == it.$1 ? Colors.white : palette.text,
                ),
              ),
              selected: value == it.$1,
              selectedColor: AppColors.primary,
              backgroundColor: palette.card,
              side: BorderSide(color: palette.border),
              onSelected: (_) => onChanged(it.$1),
              showCheckmark: false,
              visualDensity: VisualDensity.compact,
            ),
            const SizedBox(width: 8),
          ],
        ],
      ),
    );
  }
}
