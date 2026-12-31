import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/api/api_client.dart';
import 'core/api/token_store.dart';
import 'core/l10n/locale_provider.dart';
import 'core/notifications/local_notifications.dart';
import 'core/notifications/session_alarms.dart';
import 'core/router/app_router.dart';
import 'core/services/phone_networks.dart';
import 'core/services/push_notifications.dart';
import 'core/services/system_alerts.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_mode_provider.dart';
import 'core/widgets/ai_agent_button.dart';
import 'core/widgets/app_lock_gate.dart';
import 'core/widgets/app_update_gate.dart';
import 'core/widgets/connectivity_banner.dart';
import 'core/widgets/professional_loading_overlay.dart';
import 'features/splash/presentation/splash_screen.dart';
import 'features/ai/data/ai_api.dart';
import 'features/auth/data/auth_api.dart';
import 'features/auth/data/auth_provider.dart';
import 'features/board/data/board_api.dart';
import 'features/board/data/board_provider.dart';
import 'features/hostel/data/hostel_api.dart';
import 'features/parent/data/parent_api.dart';
import 'features/teacher/data/teacher_api.dart';
import 'features/teacher/data/teacher_provider.dart';
import 'features/parent/data/parent_provider.dart';
import 'features/super_admin/data/super_admin_api.dart';
import 'features/super_admin/data/super_admin_provider.dart';
import 'features/transport/data/transport_api.dart';
import 'features/transport/data/transport_tracker_service.dart';
import 'features/watchman/data/watchman_api.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      statusBarBrightness: Brightness.dark,
    ),
  );
  await SessionAlarms.ensureTimezone();
  await LocalNotifications.init();
  await PushNotifications.instance.init();
  final prefs = await SharedPreferences.getInstance();
  // v2 = redesigned survey/onboarding; old flag alone would skip it.
  final onboardingDone = prefs.getBool('onboarding_done_v2') ?? false;
  final themeMode = ThemeModeProvider();
  await themeMode.load();
  runApp(
    ShuleXpertApp(onboardingDone: onboardingDone, themeMode: themeMode),
  );
}

class ShuleXpertApp extends StatelessWidget {
  final bool onboardingDone;
  final ThemeModeProvider themeMode;
  const ShuleXpertApp({
    super.key,
    required this.onboardingDone,
    required this.themeMode,
  });

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: themeMode),
        ChangeNotifierProvider(create: (_) => LocaleProvider()..load()),
        Provider(create: (_) => TokenStore()),
        Provider(
          create: (ctx) {
            final locale = ctx.read<LocaleProvider>();
            return ApiClient(
              tokenStore: ctx.read<TokenStore>(),
              langCode: () => locale.isSwahili ? 'sw' : 'en',
            );
          },
        ),
        Provider(create: (ctx) => AuthApi(ctx.read<ApiClient>())),
        Provider(create: (ctx) => AiApi(ctx.read<ApiClient>())),
        Provider(create: (ctx) => ParentApi(ctx.read<ApiClient>())),
        ChangeNotifierProvider(
          create: (ctx) => AuthProvider(
            tokenStore: ctx.read<TokenStore>(),
            authApi: ctx.read<AuthApi>(),
          )..bootstrap(),
        ),
        ChangeNotifierProvider(
          create: (ctx) => ParentProvider(ctx.read<ParentApi>()),
        ),
        Provider(create: (ctx) => BoardApi(ctx.read<ApiClient>())),
        ChangeNotifierProvider(
          create: (ctx) => BoardProvider(ctx.read<BoardApi>()),
        ),
        // Shared store / feedback / SGPM / scorecard endpoints follow the
        // signed-in role: teachers → /teacher, all other staff roles → /staff.
        Provider(
          create: (ctx) => TeacherApi(
            ctx.read<ApiClient>(),
            basePath: () => ctx.read<AuthProvider>().isTeacher
                ? '/teacher'
                : '/staff',
          ),
        ),
        ChangeNotifierProvider(
          create: (ctx) => TeacherProvider(ctx.read<TeacherApi>()),
        ),
        Provider(create: (ctx) => WatchmanApi(ctx.read<ApiClient>())),
        Provider(create: (ctx) => HostelApi(ctx.read<ApiClient>())),
        Provider(create: (ctx) => TransportApi(ctx.read<ApiClient>())),
        Provider(create: (ctx) => SuperAdminApi(ctx.read<ApiClient>())),
        ChangeNotifierProvider(
          create: (ctx) => SuperAdminProvider(ctx.read<SuperAdminApi>()),
        ),
        ChangeNotifierProvider(
          create: (ctx) =>
              TransportTrackerService(ctx.read<TransportApi>()),
        ),
      ],
      child: _AppRoot(onboardingDone: onboardingDone),
    );
  }
}

class _AppRoot extends StatefulWidget {
  final bool onboardingDone;
  const _AppRoot({required this.onboardingDone});

  @override
  State<_AppRoot> createState() => _AppRootState();
}

class _AppRootState extends State<_AppRoot> {
  GoRouter? _router;

  @override
  void initState() {
    super.initState();
    // Attach API client after first frame so Provider is available.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      PushNotifications.instance.attachApiClient(context.read<ApiClient>());
      SystemAlerts.instance.attach(context.read<ApiClient>());
      PhoneNetworks.instance.load(context.read<ApiClient>());
      PushNotifications.instance.onOpen = _handlePushOpen;
    });
  }

  void _handlePushOpen(Map<String, String> data) {
    var route = PushNotifications.routeForPayload(data);
    if (route == null || route.isEmpty) return;
    final router = _router;
    if (router == null) return;
    try {
      final auth = context.read<AuthProvider>();
      if (route == '/pocket-money' ||
          route.startsWith('/teacher/m/pocket-money')) {
        final studentId =
            (data['studentID'] ?? data['student_id'] ?? '').trim();
        if (auth.isTeacher) {
          route = '/teacher/m/pocket-money';
        } else if (auth.isAuthenticated && !auth.isBoard) {
          route = studentId.isEmpty
              ? '/parent-pocket-money'
              : '/parent-pocket-money/$studentId';
        } else {
          route = '/board';
        }
      }
      if (route == '/support-tickets' ||
          route.startsWith('/support-tickets')) {
        if (auth.isSuperAdmin) {
          final tid =
              (data['ticket_id'] ?? data['ticketID'] ?? '').trim();
          route = tid.isEmpty
              ? '/super-admin/tickets'
              : '/super-admin/tickets/$tid';
        }
      }
      if (route.startsWith('/super-admin/tickets') && !auth.isSuperAdmin) {
        route = PushNotifications.routeForPayload({
          ...data,
          'screen': 'support_tickets',
        }) ??
            '/support-tickets';
      }
      if (route == '/announcements') {
        route = auth.isTeacher
            ? '/teacher/m/announcements'
            : auth.isBoard
            ? '/board'
            : (auth.isHostel ||
                    auth.isWatchman ||
                    auth.isTransport ||
                    auth.isStaff)
            ? '/staff/announcements'
            : '/parent-announcements';
      }
      if (auth.isSuperAdmin && route.startsWith('/super-admin')) {
        context.read<SuperAdminProvider>().refreshUnread();
      }
      if (auth.isTeacher &&
          (route.contains('assignments') ||
              route.contains('add-results') ||
              route.contains('duty-book'))) {
        context.read<TeacherProvider>().load();
      }
      if (route == '/teacher/exams/add-results') {
        router.go(
          route,
          extra: {
            'exam': data['examID'] ?? data['exam'] ?? data['exam_id'],
            'classID': data['classID'] ?? data['class_id'],
            'subclassID': data['subclassID'] ?? data['subclass_id'],
            'subjectID': data['subjectID'] ?? data['subject_id'],
          },
        );
        return;
      }
      router.go(route);
    } catch (_) {
      // Fall back to role home if the mapped route is unavailable.
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    _router ??= AppRouter.create(
      auth,
      onboardingDone: widget.onboardingDone,
    );

    final theme = context.watch<ThemeModeProvider>();
    return MaterialApp.router(
      title: 'ShuleXpert',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: theme.mode,
      builder: (context, child) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final navBarColor =
            isDark ? const Color(0xFF000000) : const Color(0xFFFFFFFF);
        final overlay = SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.light,
          statusBarBrightness: Brightness.dark,
          systemNavigationBarColor: navBarColor,
          systemNavigationBarIconBrightness:
              isDark ? Brightness.light : Brightness.dark,
        );
        SystemChrome.setSystemUIOverlayStyle(overlay);
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: overlay,
          child: SplashGate(
            child: ConnectivityBanner(
              child: AppLockGate(
                child: AppUpdateGate(
                  child: AppBusyOverlay(
                    child: AiAgentOverlay(
                      child: child ?? const SizedBox.shrink(),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
      routerConfig: _router!,
    );
  }
}
