import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

abstract class LocalAlertNotifier {
  Future<void> init();
  Future<void> showEarlyAlert({
    required int id,
    required String title,
    required String body,
    required bool isCritical,
  });
}

/// Dispatches native Android/iOS OS notifications via `flutter_local_notifications`
/// with a safe no-op fallback on Web, Desktop, and widget tests so it never crashes.
class SystemLocalNotificationService implements LocalAlertNotifier {
  SystemLocalNotificationService({this.enableOsPlugin = true});

  final bool enableOsPlugin;
  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  bool get _supportsMobileNotifications =>
      enableOsPlugin &&
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  @override
  Future<void> init() async {
    if (!_supportsMobileNotifications || _initialized) return;

    try {
      const androidSettings = AndroidInitializationSettings(
        '@mipmap/ic_launcher',
      );
      const iosSettings = DarwinInitializationSettings();
      const initSettings = InitializationSettings(
        android: androidSettings,
        iOS: iosSettings,
      );

      await _plugin.initialize(settings: initSettings);

      if (defaultTargetPlatform == TargetPlatform.android) {
        await _plugin
            .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin>()
            ?.requestNotificationsPermission();
      }
      _initialized = true;
    } catch (e) {
      debugPrint('Local notifications fallback to in-app banner only: $e');
    }
  }

  @override
  Future<void> showEarlyAlert({
    required int id,
    required String title,
    required String body,
    required bool isCritical,
  }) async {
    if (!_supportsMobileNotifications) return;
    if (!_initialized) {
      await init();
    }
    if (!_initialized) return;

    try {
      final androidDetails = AndroidNotificationDetails(
        isCritical ? 'frozenguard_critical' : 'frozenguard_early_warning',
        isCritical ? 'Critical Spoilage Alerts' : 'Early Warning Alerts',
        channelDescription:
            '24/7 fridge spoilage and compressor preventative alerts',
        importance: isCritical ? Importance.max : Importance.high,
        priority: isCritical ? Priority.high : Priority.defaultPriority,
      );
      const iosDetails = DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      );

      await _plugin.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: NotificationDetails(
          android: androidDetails,
          iOS: iosDetails,
        ),
      );
    } catch (e) {
      debugPrint('Skipped OS notification (in-app popup active): $e');
    }
  }
}
