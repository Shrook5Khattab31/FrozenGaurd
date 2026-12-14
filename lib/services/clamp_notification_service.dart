import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

/// OS notifications for clamp detections. [body] is the one measured sentence;
/// [action] is the recommended step, shown as the secondary line.
abstract class ClampNotifier {
  Future<void> show({
    required int id,
    required String title,
    required String body,
    required String action,
    required bool urgent,
  });

  /// Delivered by the OS at [at], even if the app is closed by then.
  Future<void> schedule({
    required int id,
    required DateTime at,
    required String title,
    required String body,
    required String action,
    required bool urgent,
  });

  Future<void> cancel(int id);
}

class SystemClampNotificationService implements ClampNotifier {
  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  Future<bool> _ready() async {
    if (kIsWeb ||
        (defaultTargetPlatform != TargetPlatform.android &&
            defaultTargetPlatform != TargetPlatform.iOS)) {
      return false;
    }
    if (_initialized) return true;
    try {
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          iOS: DarwinInitializationSettings(),
        ),
      );
      _initialized = true;
    } catch (e) {
      debugPrint('Clamp notifications unavailable: $e');
    }
    return _initialized;
  }

  NotificationDetails _details(String action, bool urgent) {
    return NotificationDetails(
      android: AndroidNotificationDetails(
        urgent ? 'frozenguard_clamp_urgent' : 'frozenguard_clamp_warning',
        urgent ? 'Urgent cold-store alerts' : 'Cold-store warnings',
        importance: urgent ? Importance.max : Importance.high,
        priority: urgent ? Priority.high : Priority.defaultPriority,
        subText: action,
      ),
      iOS: DarwinNotificationDetails(
        subtitle: action,
        interruptionLevel: urgent
            ? InterruptionLevel.timeSensitive
            : InterruptionLevel.active,
      ),
    );
  }

  @override
  Future<void> show({
    required int id,
    required String title,
    required String body,
    required String action,
    required bool urgent,
  }) async {
    if (!await _ready()) return;
    try {
      await _plugin.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: _details(action, urgent),
      );
    } catch (e) {
      debugPrint('Clamp notification not shown: $e');
    }
  }

  @override
  Future<void> schedule({
    required int id,
    required DateTime at,
    required String title,
    required String body,
    required String action,
    required bool urgent,
  }) async {
    if (!await _ready()) return;
    try {
      await _plugin.zonedSchedule(
        id: id,
        title: title,
        body: body,
        // An absolute instant, so UTC is enough (no timezone database needed).
        scheduledDate: tz.TZDateTime.from(at, tz.UTC),
        notificationDetails: _details(action, urgent),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    } catch (e) {
      debugPrint('Clamp notification not scheduled: $e');
    }
  }

  @override
  Future<void> cancel(int id) async {
    if (!await _ready()) return;
    try {
      await _plugin.cancel(id: id);
    } catch (e) {
      debugPrint('Clamp notification not cancelled: $e');
    }
  }
}
