import 'offline_attendance_queue.dart';
import 'offline_gps_attendance_queue.dart';
import 'offline_learning_portal_queue.dart';
import 'offline_ticket_queue.dart';

Future<int> offlinePendingCount() async {
  final counts = await Future.wait([
    OfflineAttendanceQueue.instance.pendingCount(),
    OfflineGpsAttendanceQueue.instance.pendingCount(),
    OfflineLearningPortalQueue.instance.pendingCount(),
    OfflineTicketQueue.instance.pendingCount(),
  ]);
  return counts.fold<int>(0, (a, b) => a + b);
}
