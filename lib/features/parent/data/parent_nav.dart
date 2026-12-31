import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/locale_provider.dart';
import '../../../core/widgets/app_feedback.dart';

/// Maps parent-portal `path` / `screen` values to in-app routes.
String parentAppRoute({
  String? path,
  String? screen,
  String? key,
}) {
  final s = '${screen ?? ''}'.toLowerCase().trim();
  if (s.isNotEmpty) {
    switch (s) {
      case 'results':
      case 'result':
        return '/parent-results';
      case 'reports':
      case 'report':
        return '/parent-report';
      case 'home_packages':
      case 'home_package':
        return '/parent-home-packages';
      case 'notes':
      case 'note':
        return '/parent-notes';
      case 'past_papers':
      case 'past_paper':
        return '/parent-past-papers';
      case 'permissions':
      case 'permission':
        return '/parent-permissions';
      case 'payments':
      case 'payment':
        return '/parent-payments';
      case 'fees':
      case 'fees_summary':
        return '/fees';
      case 'attendance':
        return '/attendance';
      case 'fingerprint':
      case 'fingerprint_attendance':
        return '/parent-fingerprint';
      case 'subjects':
        return '/parent-subjects';
      case 'pocket_money':
        return '/parent-pocket-money';
      case 'announcements':
      case 'announcement':
        return '/parent-announcements';
      case 'notifications':
      case 'notices':
        return '/notices';
      case 'children':
      case 'students':
        return '/students';
      case 'account':
      case 'profile':
        return '/account';
    }
  }

  var p = '${path ?? ''}'.trim();
  if (p.toUpperCase().startsWith('GET ')) p = p.substring(4).trim();
  if (p.startsWith('/api/v1/parent')) {
    p = p.substring('/api/v1/parent'.length);
  } else if (p.startsWith('/parent')) {
    p = p.substring('/parent'.length);
  }
  if (!p.startsWith('/')) p = '/$p';
  final uri = Uri.tryParse('https://x$p') ?? Uri();
  final pathOnly = uri.path;
  final kind = uri.queryParameters['kind'] ?? '';
  final type = uri.queryParameters['type'] ?? '';

  if (pathOnly.contains('pocket-money')) return '/parent-pocket-money';
  if (pathOnly.contains('announcement')) return '/parent-announcements';
  if (pathOnly.contains('home-package')) return '/parent-home-packages';
  if (pathOnly.contains('fingerprint')) return '/parent-fingerprint';
  if (pathOnly.contains('permission')) return '/parent-permissions';
  if (pathOnly.contains('subject')) return '/parent-subjects';
  if (pathOnly.contains('fees')) return '/fees';
  if (pathOnly.contains('payment')) return '/parent-payments';
  if (pathOnly.contains('attendance')) return '/attendance';
  if (pathOnly.contains('learning')) {
    return kind == 'past_paper' ? '/parent-past-papers' : '/parent-notes';
  }
  if (pathOnly.contains('past-paper') || pathOnly.contains('past_paper')) {
    return '/parent-past-papers';
  }
  if (pathOnly.contains('note')) return '/parent-notes';
  if (pathOnly.contains('result')) {
    return type == 'report' ? '/parent-report' : '/parent-results';
  }
  if (pathOnly.contains('notification')) return '/notices';
  if (pathOnly.contains('child') || pathOnly.contains('student')) {
    return '/students';
  }
  if (pathOnly.contains('profile') || pathOnly.contains('account')) {
    return '/account';
  }

  final k = '${key ?? ''}'.toLowerCase();
  if (k.contains('pocket')) return '/parent-pocket-money';
  if (k.contains('announce')) return '/parent-announcements';
  if (k.contains('report')) return '/parent-report';
  if (k.contains('result')) return '/parent-results';
  if (k.contains('fee')) return '/fees';
  if (k.contains('pay')) return '/parent-payments';
  if (k.contains('note')) return '/parent-notes';
  if (k.contains('paper')) return '/parent-past-papers';
  if (k.contains('package')) return '/parent-home-packages';
  if (k.contains('fingerprint')) return '/parent-fingerprint';
  if (k.contains('subject')) return '/parent-subjects';
  if (k.contains('attend')) return '/attendance';
  if (k.contains('permission')) return '/parent-permissions';
  return '/parent-services';
}

void openParentDestination(
  BuildContext context, {
  String? path,
  String? screen,
  String? key,
  Object? extra,
}) {
  final route = parentAppRoute(path: path, screen: screen, key: key);
  if (extra != null && extra is Map && extra.isNotEmpty) {
    context.push(route, extra: extra);
  } else {
    context.push(route);
  }
}

IconData parentServiceIcon(String raw, String key) {
  final t = '${raw}_$key'.toLowerCase();
  if (t.contains('pocket') || t.contains('wallet') || t.contains('savings')) {
    return Icons.savings_rounded;
  }
  if (t.contains('announce') || t.contains('campaign')) {
    return Icons.campaign_rounded;
  }
  if (t.contains('report') || t.contains('description')) {
    return Icons.description_rounded;
  }
  if (t.contains('result') || t.contains('exam') || t.contains('assignment')) {
    return Icons.assignment_turned_in_rounded;
  }
  if (t.contains('fingerprint') || t.contains('finger')) {
    return Icons.fingerprint_rounded;
  }
  if (t.contains('attend') || t.contains('check')) {
    return Icons.fact_check_rounded;
  }
  if (t.contains('subject') || t.contains('book') || t.contains('menu_book')) {
    return Icons.menu_book_rounded;
  }
  if (t.contains('package') || t.contains('inventory')) {
    return Icons.inventory_2_rounded;
  }
  if (t.contains('note') || t.contains('sticky')) {
    return Icons.sticky_note_2_rounded;
  }
  if (t.contains('paper') || t.contains('history_edu')) {
    return Icons.history_edu_rounded;
  }
  if (t.contains('pay') || t.contains('payment')) {
    return Icons.payment_rounded;
  }
  if (t.contains('fee') || t.contains('ada')) {
    return Icons.account_balance_wallet_rounded;
  }
  if (t.contains('permission') || t.contains('ruhusa')) {
    return Icons.assignment_ind_rounded;
  }
  if (t.contains('child') || t.contains('student') || t.contains('people')) {
    return Icons.child_care_rounded;
  }
  if (t.contains('account') || t.contains('person') || t.contains('profile')) {
    return Icons.person_rounded;
  }
  return Icons.grid_view_rounded;
}

void toastControlNumber(
  BuildContext context,
  LocaleProvider locale,
  Map<String, dynamic> res,
) {
  final already = res['already_generated'] == true;
  final sw = '${res['message_sw'] ?? ''}'.trim();
  final en = '${res['message'] ?? ''}'.trim();
  final msg = locale.isSwahili && sw.isNotEmpty
      ? sw
      : (en.isNotEmpty
            ? en
            : already
            ? locale.t(
                'Control number tayari imezalishwa.',
                'Control number already generated.',
              )
            : locale.t(
                'Control number imezalishwa kikamilifu.',
                'Control number generated.',
              ));
  showAppToast(context, msg, animate: !already);
}

Color parentServiceColor(String section, String key) {
  final t = '${section}_$key'.toLowerCase();
  if (t.contains('finance') || t.contains('fee') || t.contains('pay')) {
    return const Color(0xFF2E7D32);
  }
  if (t.contains('pocket')) return const Color(0xFF2E7D32);
  if (t.contains('account')) return const Color(0xFF455A64);
  if (t.contains('report')) return const Color(0xFF6A1B9A);
  if (t.contains('result')) return const Color(0xFF1565C0);
  if (t.contains('permission')) return const Color(0xFF6A1B9A);
  if (t.contains('package')) return const Color(0xFFEF6C00);
  if (t.contains('announce')) return const Color(0xFFEF6C00);
  if (t.contains('note')) return const Color(0xFF00897B);
  if (t.contains('attend')) return const Color(0xFF00897B);
  return const Color(0xFF1565C0);
}
