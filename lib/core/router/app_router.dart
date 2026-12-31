import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../capabilities/cap_module.dart';
import '../widgets/in_app_notifier.dart';
import '../../features/attendance/presentation/attendance_screen.dart';
import '../../features/auth/data/auth_provider.dart';
import '../../features/teacher/data/teacher_provider.dart';
import '../../features/about/presentation/about_screen.dart';
import '../../features/auth/presentation/forgot_password_screen.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/onboarding/presentation/onboarding_screen.dart';
import '../../features/board/presentation/board_committees_screen.dart';
import '../../features/board/presentation/board_documents_screen.dart';
import '../../features/board/presentation/board_home_screen.dart';
import '../../features/board/presentation/board_meetings_screen.dart';
import '../../features/board/presentation/board_members_screen.dart';
import '../../features/board/presentation/board_messages_screen.dart';
import '../../features/board/presentation/board_records_screens.dart';
import '../../features/board/presentation/board_shell.dart';
import '../../features/dictionary/presentation/dictionary_screen.dart';
import '../../features/math_toolkit/presentation/math_toolkit_screen.dart';
import '../../features/notebook/notebook_screen.dart';
import '../../features/explorers/presentation/learning_hub_screen.dart';
import '../../features/explorers/presentation/explorer_screen.dart';
import '../../features/explorers/presentation/geography_screen.dart';
import '../../features/explorers/presentation/climate_screen.dart';
import '../../features/explorers/presentation/science_lab_screen.dart';
import '../../features/fees/presentation/fees_screen.dart';
import '../../features/help/presentation/help_screen.dart';
import '../../features/notices/presentation/notices_screen.dart';
import '../../features/parent/presentation/parent_fingerprint_screen.dart';
import '../../features/parent/presentation/parent_home_packages_screen.dart';
import '../../features/parent/presentation/parent_past_papers_screen.dart';
import '../../features/parent/presentation/parent_payments_screen.dart';
import '../../features/parent/presentation/parent_permissions_screen.dart';
import '../../features/parent/presentation/parent_pocket_money_screen.dart';
import '../../features/teacher/presentation/teacher_system_attendance_screen.dart';
import '../../features/teacher/presentation/teacher_system_attendance_history_screen.dart';
import '../../features/parent/presentation/parent_results_screen.dart';
import '../../features/parent/presentation/parent_services_screen.dart';
import '../../features/parent/presentation/parent_subjects_screen.dart';
import '../../features/profile/presentation/account_screen.dart';
import '../../features/shell/presentation/main_shell.dart';
import '../../features/shell/presentation/parent_shell.dart';
import '../../features/system_alerts/presentation/system_alerts_screen.dart';
import '../../features/students/presentation/students_screen.dart';
import '../../features/teacher/presentation/teacher_attendance_screen.dart';
import '../../features/teacher/presentation/teacher_duty_book_screen.dart';
import '../../features/teacher/presentation/teacher_force_password_screen.dart';
import '../../features/announcements/presentation/announcements_screen.dart';
import '../../features/teacher/presentation/teacher_assignments_screen.dart';
import '../../features/teacher/presentation/teacher_home_screen.dart';
import '../../features/teacher/presentation/teacher_shell.dart';
import '../../features/teacher/presentation/teacher_kit.dart';
import '../../features/teacher/presentation/teacher_goals_screens.dart';
import '../../features/teacher/presentation/teacher_feedback_screen.dart';
import '../../features/teacher/presentation/teacher_store_requisitions_screen.dart';
import '../../features/teacher/presentation/teacher_modules.dart';
import '../../features/teacher/presentation/teacher_notices_screen.dart';
import '../../features/teacher/presentation/teacher_permissions_screen.dart';
import '../../features/teacher/presentation/teacher_my_class_screen.dart';
import '../../features/teacher/presentation/teacher_my_subjects_screen.dart';
import '../../features/teacher/presentation/teacher_results_screen.dart';
import '../../features/teacher/presentation/teacher_exam_screens.dart';
import '../../features/teacher/presentation/teacher_result_approvals_screen.dart';
import '../../features/teacher/presentation/teacher_lesson_screens.dart';
import '../../features/teacher/presentation/teacher_logbook_screens.dart';
import '../../features/teacher/presentation/teacher_scheme_screens.dart';
import '../../features/teacher/presentation/teacher_sessions_screen.dart';
import '../../features/teachers/presentation/teachers_screen.dart';
import '../../features/timetable/presentation/timetable_screen.dart';
import '../../features/staff/presentation/staff_home_screen.dart';
import '../../features/staff/presentation/staff_shell.dart';
import '../../features/super_admin/presentation/super_admin_alerts_screen.dart';
import '../../features/super_admin/presentation/super_admin_school_form_screen.dart';
import '../../features/super_admin/presentation/super_admin_school_view_screen.dart';
import '../../features/super_admin/presentation/super_admin_schools_screen.dart';
import '../../features/super_admin/presentation/super_admin_home_screen.dart';
import '../../features/super_admin/presentation/super_admin_inquiries_screen.dart';
import '../../features/super_admin/presentation/super_admin_inquiry_detail_screen.dart';
import '../../features/super_admin/presentation/super_admin_logs_screen.dart';
import '../../features/super_admin/presentation/super_admin_password_screen.dart';
import '../../features/super_admin/presentation/super_admin_sms_config_screen.dart';
import '../../features/super_admin/presentation/super_admin_ai_settings_screen.dart';
import '../../features/super_admin/presentation/super_admin_tickets_screen.dart';
import '../../features/super_admin/presentation/super_admin_request_detail_screen.dart';
import '../../features/super_admin/presentation/super_admin_school_requests_screen.dart';
import '../../features/super_admin/presentation/super_admin_shell.dart';
import '../../features/transport/presentation/transport_shell.dart';
import '../../features/watchman/presentation/watchman_home_screen.dart';
import '../../features/watchman/presentation/watchman_visitors_screen.dart';
import '../../features/hostel/presentation/hostel_home_screen.dart';
import '../../features/hostel/presentation/hostel_module_screen.dart';
import '../../features/hostel/presentation/hostel_report_screen.dart';
import '../../features/hostel/presentation/hostel_rollcall_screen.dart';
import '../../features/hostel/presentation/hostel_sick_screen.dart';
import '../../features/transport/presentation/transport_boarding_screen.dart';
import '../../features/transport/presentation/transport_home_screen.dart';
import '../../features/transport/presentation/transport_reports_screen.dart';
import '../../features/transport/presentation/transport_students_screen.dart';
import '../../features/transport/presentation/transport_tracking_screen.dart';
import '../../features/transport/presentation/transport_trips_screen.dart';

Map<String, dynamic> _mapExtra(Object? extra) =>
    extra is Map ? extra.cast<String, dynamic>() : <String, dynamic>{};

class AppRouter {
  static final rootNavigatorKey = appNavigatorKey;

  static GoRouter create(AuthProvider auth, {required bool onboardingDone}) {
    return GoRouter(
      navigatorKey: rootNavigatorKey,
      initialLocation: onboardingDone ? '/login' : '/onboarding',
      refreshListenable: auth,
      redirect: (context, state) {
        final isAuth = auth.isAuthenticated;
        final loc = state.matchedLocation;
        final onPublic =
            loc == '/onboarding' ||
            loc == '/login' ||
            loc == '/forgot-password';
        final onAuth = loc == '/login';

        final isBoard = auth.isBoard;
        final isTeacher = auth.isTeacher;
        final isWatchman = auth.isWatchman;
        final isHostel = auth.isHostel;
        final isStaff = auth.isStaff;
        final isSuperAdmin = auth.isSuperAdmin;
        final onBoard = loc == '/board' || loc.startsWith('/board/');
        final onTeacher = loc == '/teacher' || loc.startsWith('/teacher/');
        final onWatchman = loc == '/watchman' || loc.startsWith('/watchman/');
        final onHostel = loc == '/hostel' || loc.startsWith('/hostel/');
        final onTransport =
            loc == '/transport' || loc.startsWith('/transport/');
        final onStaff = loc == '/staff' || loc.startsWith('/staff/');
        final onSuperAdmin =
            loc == '/super-admin' || loc.startsWith('/super-admin/');
        final home = auth.landingRoute;

        // First-run onboarding owns its navigation.
        if (loc == '/onboarding') return null;

        // My Profile should open inside the teacher shell (bottom nav visible).
        if (isAuth && isTeacher && loc == '/teacher/m/profile') {
          return '/teacher?tab=4';
        }

        if (!isAuth && !onPublic) return '/login';
        // Teachers on the default password must change it before anything else.
        if (isAuth && auth.needsPasswordChange) {
          return loc == '/force-password' ? null : '/force-password';
        }
        if (isAuth && loc == '/force-password') return home;
        final studyTool =
            loc == '/math-toolkit' ||
            loc == '/learning' ||
            loc.startsWith('/learning/');
        if (isAuth &&
            studyTool &&
            (auth.isParent || auth.isSuperAdmin || auth.isWatchman)) {
          return home;
        }
        if (isAuth && onAuth && !auth.holdLoginRoute) return home;
        if (isAuth && loc == '/home' && home != '/home') return home;
        if (isAuth && !isBoard && onBoard) return home;
        if (isAuth && !isTeacher && onTeacher) return home;
        if (isAuth &&
            !isWatchman &&
            onWatchman &&
            !auth.canOpenScreen('watchman')) {
          return home;
        }
        if (isAuth &&
            onHostel &&
            !isHostel &&
            !isTeacher &&
            !auth.canOpenScreen('hostel')) {
          return home;
        }
        if (isAuth && onTransport && !auth.canOpenScreen('transport')) {
          return home;
        }
        if (isAuth && !isStaff && onStaff && loc == '/staff') return home;
        if (isAuth && !isSuperAdmin && onSuperAdmin) return home;
        if (isAuth && isSuperAdmin && loc == '/system-alerts') {
          return Uri(
            path: '/super-admin/system-alerts',
            queryParameters: state.uri.queryParameters.isEmpty
                ? null
                : state.uri.queryParameters,
          ).toString();
        }
        return null;
      },
      routes: [
        GoRoute(
          path: '/onboarding',
          builder: (_, _) => const OnboardingScreen(),
        ),
        GoRoute(path: '/about', builder: (_, _) => const AboutScreen()),
        GoRoute(
          path: '/force-password',
          builder: (_, _) => const TeacherForcePasswordScreen(),
        ),
        ShellRoute(
          builder: (context, state, child) => TeacherShell(child: child),
          routes: [
            GoRoute(
              path: '/teacher',
              builder: (_, st) {
                final tab =
                    int.tryParse(st.uri.queryParameters['tab'] ?? '') ?? 0;
                return TeacherHomeScreen(initialTab: tab);
              },
            ),
            GoRoute(
              path: '/teacher/services',
              builder: (_, _) => const TeacherAllServicesScreen(),
            ),
            GoRoute(
              path: '/teacher/assignments',
              builder: (_, _) => const TeacherAssignmentsScreen(),
            ),
            GoRoute(
              path: '/teacher/notices',
              builder: (_, _) => const TeacherNoticesScreen(),
            ),
            GoRoute(
              path: '/teacher/m/:key',
              builder: (ctx, st) {
                final key = st.pathParameters['key'] ?? '';
                if (key == 'performance' &&
                    !ctx.read<TeacherProvider>().hasScorecard) {
                  return const TeacherServicesRedirect();
                }
                final build = teacherModules[key];
                if (build != null) return build(ctx);
                return TeacherPage(title: humanize(key), path: '/$key');
              },
            ),
            GoRoute(
              path: '/teacher/announcements',
              builder: (_, _) => const TeacherAnnouncementsScreen(),
            ),
            GoRoute(
              path: '/teacher/results',
              builder: (_, st) =>
                  TeacherResultsScreen(subject: _mapExtra(st.extra)),
            ),
            GoRoute(
              path: '/teacher/sessions',
              builder: (_, _) => const TeacherSessionsScreen(),
            ),
            GoRoute(
              path: '/teacher/attendance',
              builder: (_, st) =>
                  TeacherAttendanceScreen(session: _mapExtra(st.extra)),
            ),
            GoRoute(
              path: '/teacher/duty/report',
              builder: (_, st) {
                final x = _mapExtra(st.extra);
                return TeacherDutyReportScreen(
                  date: '${x['date'] ?? ''}',
                  reportId: int.tryParse('${x['reportId'] ?? ''}'),
                  canFill: x['canFill'] != false,
                  canSend: x['canSend'] != false,
                  studentLabel: '${x['studentLabel'] ?? ''}',
                );
              },
            ),
            GoRoute(
              path: '/teacher/subjects',
              builder: (_, _) => const TeacherMySubjectsScreen(),
            ),
            GoRoute(
              path: '/teacher/my-subjects',
              builder: (_, _) => const TeacherMySubjectsScreen(),
            ),
            GoRoute(
              path: '/teacher/my-class',
              builder: (_, _) => const TeacherMyClassScreen(),
            ),
            GoRoute(
              path: '/teacher/my-class/manage',
              builder: (_, st) {
                final x = _mapExtra(st.extra);
                return TeacherMyClassManageScreen(
                  subclassId: int.tryParse('${x['subclassId'] ?? ''}'),
                  classId: int.tryParse('${x['classId'] ?? ''}'),
                  coordinator: x['coordinator'] == true,
                  title: '${x['title'] ?? ''}',
                );
              },
            ),
            GoRoute(
              path: '/teacher/logbook',
              builder: (_, _) => const TeacherLogbookScreen(),
            ),
            GoRoute(
              path: '/teacher/logbook/entries',
              builder: (_, st) =>
                  TeacherLogbookEntriesScreen(subject: _mapExtra(st.extra)),
            ),
            GoRoute(
              path: '/teacher/scheme/create',
              builder: (_, st) {
                final x = _mapExtra(st.extra);
                return TeacherSchemeCreateScreen(
                  classSubjectId:
                      int.tryParse('${x['classSubjectId'] ?? ''}') ?? 0,
                  year: int.tryParse('${x['year'] ?? ''}'),
                );
              },
            ),
            GoRoute(
              path: '/teacher/scheme/view',
              builder: (_, st) {
                final x = _mapExtra(st.extra);
                return TeacherSchemeViewScreen(
                  schemeId: int.tryParse('${x['schemeId'] ?? ''}') ?? 0,
                );
              },
            ),
            GoRoute(
              path: '/teacher/scheme/manage',
              builder: (_, st) {
                final x = _mapExtra(st.extra);
                return TeacherSchemeManageScreen(
                  schemeId: int.tryParse('${x['schemeId'] ?? ''}') ?? 0,
                );
              },
            ),
            GoRoute(
              path: '/teacher/lesson-plans/sessions',
              builder: (_, st) {
                final x = _mapExtra(st.extra);
                return TeacherLessonSessionsScreen(
                  subjectId: int.tryParse('${x['subjectID'] ?? ''}') ?? 0,
                  subjectName: '${x['subject_name'] ?? ''}',
                  year:
                      int.tryParse('${x['year'] ?? ''}') ?? DateTime.now().year,
                );
              },
            ),
            GoRoute(
              path: '/teacher/lesson-plans/session',
              builder: (_, st) {
                final x = _mapExtra(st.extra);
                return TeacherLessonSessionHubScreen(
                  sessionId:
                      int.tryParse('${x['session_timetableID'] ?? ''}') ?? 0,
                  subjectName: '${x['subject_name'] ?? ''}',
                  className: '${x['class_name'] ?? ''}',
                  day: '${x['day'] ?? ''}',
                  startTime: '${x['start_time'] ?? ''}',
                  endTime: '${x['end_time'] ?? ''}',
                  year:
                      int.tryParse('${x['year'] ?? ''}') ?? DateTime.now().year,
                );
              },
            ),
            GoRoute(
              path: '/teacher/lesson-plans/form',
              builder: (_, st) {
                final x = _mapExtra(st.extra);
                final planId = int.tryParse('${x['lesson_planID'] ?? ''}');
                final copyFrom = int.tryParse('${x['copy_from_id'] ?? ''}');
                return TeacherLessonPlanFormScreen(
                  sessionId:
                      int.tryParse('${x['session_timetableID'] ?? ''}') ?? 0,
                  lessonDate: '${x['lesson_date'] ?? ''}',
                  lessonPlanId: planId,
                  copyFromId: copyFrom,
                  mode: '${x['mode'] ?? 'edit'}',
                  subjectName: '${x['subject_name'] ?? ''}',
                  className: '${x['class_name'] ?? ''}',
                  day: '${x['day'] ?? ''}',
                  startTime: '${x['start_time'] ?? ''}',
                  endTime: '${x['end_time'] ?? ''}',
                );
              },
            ),
            GoRoute(
              path: '/teacher/exams',
              builder: (_, _) => const TeacherExamsHubScreen(),
            ),
            GoRoute(
              path: '/teacher/exams/add-results',
              builder: (_, _) => const TeacherAddResultsScreen(),
            ),
            GoRoute(
              path: '/teacher/exams/supervise',
              builder: (_, _) => const TeacherSuperviseExamsScreen(),
            ),
            GoRoute(
              path: '/teacher/exams/supervise/attendance',
              builder: (_, st) => TeacherSuperviseAttendanceScreen(
                assignment: _mapExtra(st.extra),
              ),
            ),
            GoRoute(
              path: '/teacher/exams/papers',
              builder: (_, _) => const TeacherExamPapersScreen(),
            ),
            GoRoute(
              path: '/teacher/exams/approvals',
              builder: (_, _) => const TeacherExamPaperApprovalsScreen(),
            ),
            GoRoute(
              path: '/teacher/exams/result-approvals',
              builder: (_, _) => const TeacherResultApprovalsScreen(),
            ),
            GoRoute(
              path: '/teacher/exams/result-approvals/:id',
              builder: (_, st) => TeacherResultApprovalDetailScreen(
                examId: int.tryParse(st.pathParameters['id'] ?? '') ?? 0,
                seed: _mapExtra(st.extra),
              ),
            ),
            GoRoute(
              path: '/teacher/exams/attendance',
              builder: (_, _) => const TeacherExamAttendanceScreen(),
            ),
            GoRoute(
              path: '/teacher/exams/attendance/:id',
              builder: (_, st) => TeacherExamAttendanceDetailScreen(
                id: int.tryParse(st.pathParameters['id'] ?? '') ?? 0,
                assignment: _mapExtra(st.extra),
              ),
            ),
            GoRoute(
              path: '/teacher/view',
              builder: (ctx, st) {
                final x = _mapExtra(st.extra);
                final rawQuery = x['query'];
                final query = <String, Object?>{
                  if (rawQuery is Map)
                    for (final e in rawQuery.entries)
                      if (e.value != null && '${e.value}'.isNotEmpty)
                        '${e.key}': e.value,
                };
                return TeacherPage(
                  title: '${x['title'] ?? ''}',
                  path: '${x['path'] ?? ''}',
                  query: query,
                  itemActions: viewActionsFor(ctx, x['profile'] as String?),
                );
              },
            ),
            GoRoute(
              path: '/teacher/permissions',
              builder: (_, _) => const TeacherPermissionsScreen(),
            ),
            GoRoute(
              path: '/teacher/goals/task',
              builder: (_, st) =>
                  TeacherGoalTaskScreen(task: _mapExtra(st.extra)),
            ),
            GoRoute(
              path: '/teacher/goals/team/:id',
              builder: (_, st) => TeacherTeamProgressScreen(
                taskId: int.tryParse(st.pathParameters['id'] ?? '') ?? 0,
                seed: st.extra is Map
                    ? Map<String, dynamic>.from(st.extra as Map)
                    : null,
              ),
            ),
          ],
        ),
        ShellRoute(
          builder: (context, state, child) => StaffShell(child: child),
          routes: [
            GoRoute(
              path: '/staff',
              builder: (_, st) {
                final tab =
                    int.tryParse(st.uri.queryParameters['tab'] ?? '') ?? 0;
                return StaffHomeScreen(initialTab: tab);
              },
            ),
            GoRoute(
              path: '/staff/transport',
              builder: (_, _) => const TransportHomeScreen(asModule: true),
            ),
            GoRoute(
              path: '/staff/hostel',
              builder: (_, _) => const HostelModuleScreen(),
            ),
            GoRoute(
              path: '/staff/m/:key',
              builder: (ctx, st) {
                final extra = st.extra;
                if (extra is CapModule) {
                  return TeacherPage(
                    title: extra.label,
                    path: extra.fetchPath.isNotEmpty
                        ? extra.fetchPath
                        : '/${extra.norm}',
                    icon: extra.icon,
                    color: extra.color,
                  );
                }
                final key = st.pathParameters['key'] ?? '';
                return TeacherPage(title: humanize(key), path: '/$key');
              },
            ),
            GoRoute(
              path: '/staff/requisitions',
              builder: (_, _) => const TeacherStoreRequisitionsScreen(),
            ),
            GoRoute(
              path: '/staff/feedback',
              builder: (_, st) {
                final tab =
                    int.tryParse(st.uri.queryParameters['tab'] ?? '') ?? 0;
                return tab == 1
                    ? const TeacherFeedbackScreen.incidents()
                    : const TeacherFeedbackScreen.suggestions();
              },
            ),
            GoRoute(
              path: '/staff/sgpm',
              builder: (_, _) => const TeacherSgpmScreen(),
            ),
            GoRoute(
              path: '/staff/scorecard',
              builder: (_, _) => const TeacherScorecardScreen(),
            ),
            GoRoute(
              path: '/staff/announcements',
              builder: (_, _) => const TeacherAnnouncementsScreen(),
            ),
            GoRoute(
              path: '/staff/system-attendance',
              builder: (_, _) => const TeacherSystemAttendanceScreen(),
            ),
            GoRoute(
              path: '/staff/system-attendance-history',
              builder: (_, _) => const TeacherSystemAttendanceHistoryScreen(),
            ),
          ],
        ),
        GoRoute(
          path: '/watchman',
          builder: (_, st) => WatchmanHomeScreen(
            key: ValueKey(st.uri.toString()),
            initialTab: int.tryParse(st.uri.queryParameters['tab'] ?? '') ?? 0,
          ),
        ),
        GoRoute(
          path: '/hostel',
          builder: (_, st) => HostelHomeScreen(
            key: ValueKey(st.uri.toString()),
            initialTab: int.tryParse(st.uri.queryParameters['tab'] ?? '') ?? 0,
          ),
        ),
        ShellRoute(
          builder: (context, state, child) => TransportShell(child: child),
          routes: [
            GoRoute(
              path: '/transport',
              builder: (_, st) {
                final tab =
                    int.tryParse(st.uri.queryParameters['tab'] ?? '') ?? 0;
                return TransportHomeScreen(initialTab: tab);
              },
            ),
            GoRoute(
              path: '/transport/services',
              builder: (_, _) => const TransportServicesScreen(),
            ),
            GoRoute(
              path: '/transport/students',
              builder: (_, _) => const TransportStudentsScreen(),
            ),
            GoRoute(
              path: '/transport/boarding',
              builder: (_, _) => const TransportBoardingScreen(),
            ),
            GoRoute(
              path: '/transport/trips',
              builder: (_, _) => const TransportTripsScreen(),
            ),
            GoRoute(
              path: '/transport/tracking',
              builder: (_, _) => const TransportTrackingScreen(),
            ),
            GoRoute(
              path: '/transport/reports',
              builder: (_, _) => const TransportReportsScreen(),
            ),
          ],
        ),
        // Sibling routes under one shell so module screens keep RoleBottomNav.
        ShellRoute(
          builder: (context, state, child) => BoardShell(child: child),
          routes: [
            GoRoute(path: '/board', builder: (_, _) => const BoardHomeScreen()),
            GoRoute(
              path: '/board/messages',
              builder: (_, _) => const BoardMessagesScreen(),
            ),
            GoRoute(
              path: '/board/messages/:id',
              builder: (_, st) => BoardMessageDetailScreen(
                messageId: int.tryParse(st.pathParameters['id'] ?? '') ?? 0,
              ),
            ),
            GoRoute(
              path: '/board/members',
              builder: (_, _) => const BoardMembersScreen(),
            ),
            GoRoute(
              path: '/board/committees',
              builder: (_, _) => const BoardCommitteesScreen(),
            ),
            GoRoute(
              path: '/board/meetings',
              builder: (_, _) => const BoardMeetingsScreen(),
            ),
            GoRoute(
              path: '/board/meetings/:id',
              builder: (_, st) => BoardMeetingDetailScreen(
                meetingId: int.tryParse(st.pathParameters['id'] ?? '') ?? 0,
              ),
            ),
            GoRoute(
              path: '/board/minutes',
              builder: (_, _) => const BoardMinutesScreen(),
            ),
            GoRoute(
              path: '/board/resolutions',
              builder: (_, _) => const BoardResolutionsScreen(),
            ),
            GoRoute(
              path: '/board/action-items',
              builder: (_, _) => const BoardActionItemsScreen(),
            ),
            GoRoute(
              path: '/board/documents',
              builder: (_, _) => const BoardDocumentsScreen(),
            ),
          ],
        ),
        ShellRoute(
          builder: (context, state, child) => SuperAdminShell(child: child),
          routes: [
            GoRoute(
              path: '/super-admin',
              builder: (_, st) {
                final tab =
                    int.tryParse(st.uri.queryParameters['tab'] ?? '') ?? 0;
                return SuperAdminHomeScreen(initialTab: tab);
              },
            ),
            GoRoute(
              path: '/super-admin/inquiries',
              builder: (_, _) => const SuperAdminInquiriesScreen(),
            ),
            GoRoute(
              path: '/super-admin/inquiries/:id',
              builder: (_, st) => SuperAdminInquiryDetailScreen(
                inquiryId: int.tryParse(st.pathParameters['id'] ?? '') ?? 0,
              ),
            ),
            GoRoute(
              path: '/super-admin/school-requests',
              builder: (_, _) => const SuperAdminSchoolRequestsScreen(),
            ),
            GoRoute(
              path: '/super-admin/school-requests/:id',
              builder: (_, st) => SuperAdminRequestDetailScreen(
                requestId: int.tryParse(st.pathParameters['id'] ?? '') ?? 0,
              ),
            ),
            GoRoute(
              path: '/super-admin/logs',
              builder: (_, _) => const SuperAdminLogsScreen(),
            ),
            GoRoute(
              path: '/super-admin/logs/visitors',
              builder: (_, _) => const SuperAdminLogsScreen(visitors: true),
            ),
            GoRoute(
              path: '/super-admin/logs/visitor',
              builder: (_, st) => SuperAdminVisitorDetailScreen(
                ip:
                    (st.uri.queryParameters['ip'] ??
                            st.uri.queryParameters['ip_address'] ??
                            '${st.extra ?? ''}')
                        .trim(),
              ),
            ),
            GoRoute(
              path: '/super-admin/logs/:id',
              builder: (_, st) => SuperAdminLogDetailScreen(
                logId: int.tryParse(st.pathParameters['id'] ?? '') ?? 0,
                viewPath: st.extra is String ? st.extra as String : null,
              ),
            ),
            GoRoute(
              path: '/super-admin/user-password',
              builder: (_, _) => const SuperAdminPasswordScreen(),
            ),
            GoRoute(
              path: '/super-admin/tickets',
              builder: (_, _) => const SuperAdminTicketsScreen(),
            ),
            GoRoute(
              path: '/super-admin/tickets/:id',
              builder: (_, st) => SuperAdminTicketDetailScreen(
                ticketId: int.tryParse(st.pathParameters['id'] ?? '') ?? 0,
                viewPath: st.extra is String ? st.extra as String : null,
              ),
            ),
            GoRoute(
              path: '/super-admin/ai-settings',
              builder: (_, _) => const SuperAdminAiSettingsScreen(),
            ),
            GoRoute(
              path: '/super-admin/sms-config',
              builder: (_, _) => const SuperAdminSmsConfigScreen(),
            ),
            GoRoute(
              path: '/super-admin/sms-config/:schoolId/history',
              builder: (_, st) => SuperAdminSmsHistoryScreen(
                schoolId:
                    int.tryParse(st.pathParameters['schoolId'] ?? '') ?? 0,
              ),
            ),
            GoRoute(
              path: '/super-admin/sms-config/:schoolId',
              builder: (_, st) => SuperAdminSmsConfigEditScreen(
                schoolId:
                    int.tryParse(st.pathParameters['schoolId'] ?? '') ?? 0,
              ),
            ),
            GoRoute(
              path: '/super-admin/schools',
              builder: (_, _) => const SuperAdminSchoolsScreen(),
            ),
            GoRoute(
              path: '/super-admin/schools/register',
              builder: (_, _) => const SuperAdminSchoolFormScreen(),
            ),
            GoRoute(
              path: '/super-admin/schools/:id/edit',
              builder: (_, st) => SuperAdminSchoolFormScreen(
                schoolId: int.tryParse(st.pathParameters['id'] ?? ''),
              ),
            ),
            GoRoute(
              path: '/super-admin/schools/:id/modules',
              builder: (_, st) => SuperAdminSchoolModulesScreen(
                schoolId: int.tryParse(st.pathParameters['id'] ?? '') ?? 0,
              ),
            ),
            GoRoute(
              path: '/super-admin/schools/:id',
              builder: (_, st) => SuperAdminSchoolViewScreen(
                schoolId: int.tryParse(st.pathParameters['id'] ?? '') ?? 0,
              ),
            ),
            GoRoute(
              path: '/super-admin/system-alerts',
              builder: (_, st) => SuperAdminAlertsScreen(
                initialSchoolId: int.tryParse(
                  st.uri.queryParameters['schoolID'] ??
                      st.uri.queryParameters['school_id'] ??
                      '',
                ),
                initialUserType:
                    st.uri.queryParameters['user_type'] ??
                    st.uri.queryParameters['target_user_type'],
                highlightAlertId: int.tryParse(
                  st.uri.queryParameters['alert_id'] ??
                      st.uri.queryParameters['alertID'] ??
                      '',
                ),
              ),
            ),
          ],
        ),
        GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
        GoRoute(
          path: '/forgot-password',
          builder: (_, _) => const ForgotPasswordScreen(),
        ),
        GoRoute(
          path: '/home',
          builder: (_, st) {
            final tab = int.tryParse(st.uri.queryParameters['tab'] ?? '') ?? 0;
            return MainShell(initialTab: tab);
          },
        ),
        ShellRoute(
          builder: (context, state, child) => ParentShell(child: child),
          routes: [
            GoRoute(
              path: '/students',
              builder: (_, _) => const StudentsScreen(),
            ),
            GoRoute(
              path: '/teachers',
              builder: (_, _) => const TeachersScreen(),
            ),
            GoRoute(
              path: '/timetable',
              builder: (_, _) => const TimetableScreen(),
            ),
            GoRoute(path: '/help', builder: (_, _) => const HelpScreen()),
            GoRoute(
              path: '/support-tickets',
              builder: (_, st) {
                final id =
                    (st.uri.queryParameters['ticket_id'] ??
                            st.uri.queryParameters['ticketID'] ??
                            '')
                        .trim();
                return TeacherPage(
                  title: 'Support tickets',
                  path: id.isEmpty
                      ? '/support-tickets'
                      : '/support-tickets/$id',
                  icon: Icons.support_agent_rounded,
                );
              },
            ),
            GoRoute(path: '/fees', builder: (_, _) => const FeesScreen()),
            GoRoute(
              path: '/parent-payments',
              builder: (_, _) => const ParentPaymentsScreen(),
            ),
            GoRoute(path: '/notices', builder: (_, _) => const NoticesScreen()),
            GoRoute(
              path: '/parent-announcements',
              builder: (_, _) => const ParentAnnouncementsScreen(),
            ),
            GoRoute(
              path: '/parent-pocket-money',
              builder: (_, _) => const ParentPocketMoneyScreen(),
            ),
            GoRoute(
              path: '/parent-pocket-money/:id',
              builder: (_, st) => ParentPocketMoneyChildScreen(
                studentId: int.tryParse(st.pathParameters['id'] ?? '') ?? 0,
              ),
            ),
            GoRoute(
              path: '/parent-services',
              builder: (_, _) => const ParentServicesScreen(),
            ),
            GoRoute(
              path: '/parent-results',
              builder: (_, st) =>
                  ParentResultsScreen(initialOpen: _mapExtra(st.extra)),
            ),
            GoRoute(
              path: '/parent-report',
              builder: (_, st) => ParentResultsScreen(
                report: true,
                initialOpen: _mapExtra(st.extra),
              ),
            ),
            GoRoute(
              path: '/parent-notes',
              builder: (_, _) => const ParentPastPapersScreen(notes: true),
            ),
            GoRoute(
              path: '/parent-past-papers',
              builder: (_, _) => const ParentPastPapersScreen(),
            ),
            GoRoute(
              path: '/parent-home-packages',
              builder: (_, _) => const ParentHomePackagesScreen(),
            ),
            GoRoute(
              path: '/parent-subjects',
              builder: (_, _) => const ParentSubjectsScreen(),
            ),
            GoRoute(
              path: '/parent-fingerprint',
              builder: (_, _) => const ParentFingerprintScreen(),
            ),
            GoRoute(
              path: '/parent-permissions',
              builder: (_, _) => const ParentPermissionsScreen(),
            ),
            GoRoute(
              path: '/attendance',
              builder: (_, _) => const AttendanceScreen(),
            ),
            GoRoute(path: '/account', builder: (_, _) => const AccountScreen()),
            GoRoute(
              path: '/watchman/visitors',
              builder: (_, _) => const WatchmanVisitorsScreen(),
            ),
            GoRoute(
              path: '/hostel/rollcall',
              builder: (_, _) => const HostelRollCallScreen(),
            ),
            GoRoute(
              path: '/hostel/sick',
              builder: (_, _) => const HostelSickScreen(),
            ),
            GoRoute(
              path: '/hostel/report',
              builder: (_, _) => const HostelReportScreen(),
            ),
            GoRoute(
              path: '/dictionary',
              builder: (_, _) => const DictionaryScreen(),
            ),
            GoRoute(
              path: '/math-toolkit',
              builder: (_, _) => const MathToolkitScreen(),
            ),
            GoRoute(
              path: '/notebook',
              builder: (_, _) => const NotebookScreen(),
            ),
            GoRoute(
              path: '/learning',
              builder: (_, _) => const LearningHubScreen(),
            ),
            GoRoute(
              path: '/learning/geography',
              builder: (_, _) => const GeographyScreen(),
            ),
            GoRoute(
              path: '/learning/space',
              builder: (_, _) => const ExplorerScreen(kind: ExplorerKind.space),
            ),
            GoRoute(
              path: '/learning/body',
              builder: (_, _) => const ExplorerScreen(kind: ExplorerKind.body),
            ),
            GoRoute(
              path: '/learning/trips',
              builder: (_, _) => const ExplorerScreen(kind: ExplorerKind.trips),
            ),
            GoRoute(
              path: '/learning/climate',
              builder: (_, _) => const ClimateScreen(),
            ),
            GoRoute(
              path: '/learning/culture',
              builder: (_, _) =>
                  const ExplorerScreen(kind: ExplorerKind.culture),
            ),
            for (final subject in ScienceSubject.values)
              GoRoute(
                path: '/learning/${subject.name}',
                builder: (_, _) => ScienceLabScreen(subject: subject),
              ),
            GoRoute(
              path: '/system-alerts',
              builder: (_, st) => SystemAlertsScreen(
                highlightId:
                    st.uri.queryParameters['alert_id'] ??
                    st.uri.queryParameters['alertID'],
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Scorecard is hidden when the teacher does not have that module.
class TeacherServicesRedirect extends StatefulWidget {
  const TeacherServicesRedirect({super.key});

  @override
  State<TeacherServicesRedirect> createState() =>
      _TeacherServicesRedirectState();
}

class _TeacherServicesRedirectState extends State<TeacherServicesRedirect> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.go('/teacher?tab=1');
    });
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
