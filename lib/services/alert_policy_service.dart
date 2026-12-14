import '../models/clamp_models.dart';

class AlertDispatchDecision {
  const AlertDispatchDecision({
    required this.updatedDetection,
    required this.shouldPushNotification,
    required this.showUrgentBanner,
    required this.countsInUnreadBadge,
    required this.suppressedByQuietHours,
    required this.escalatedToSecondary,
  });

  final RuleDetection updatedDetection;
  final bool shouldPushNotification;
  final bool showUrgentBanner;
  final bool countsInUnreadBadge;
  final bool suppressedByQuietHours;
  final bool escalatedToSecondary;
}

/// Enforces exact alerting rules:
/// - `info`: in-app only (never pushes, no badge).
/// - `warning`: push + badge, quiet hours 22:00-06:00 respected. Unacknowledged,
///   it re-notifies once after 24 h (never within the 6 h cooldown) and
///   escalates to the secondary contact.
/// - `urgent`: high-priority push + banner, 30 min cooldown, bypasses quiet hours,
///   unacknowledged escalates after 1 h.
/// - Acknowledge keeps detection open (`status == acknowledged`) while halting re-notifications.
/// - Dismiss requires a non-empty reason and mutes ONLY that rule on that unit for 7 days.
class AlertPolicyService {
  const AlertPolicyService._();

  static const Duration warningCooldown = Duration(hours: 6);
  static const Duration urgentCooldown = Duration(minutes: 30);
  static const Duration warningEscalationAfter = Duration(hours: 24);
  static const Duration urgentEscalationAfter = Duration(hours: 1);
  static const Duration dismissMuteDuration = Duration(days: 7);

  static AlertDispatchDecision evaluateNotification({
    required RuleDetection detection,
    required OwnerAlertSettings settings,
    DateTime? now,
  }) {
    final currentTime = now ?? DateTime.now();
    final nowMs = currentTime.millisecondsSinceEpoch;

    // Dismissed is silent. After the 7-day mute the engine opens a new
    // detection if the signal is still there.
    if (detection.status == DetectionStatus.dismissed) {
      return AlertDispatchDecision(
        updatedDetection: detection,
        shouldPushNotification: false,
        showUrgentBanner: false,
        countsInUnreadBadge: false,
        suppressedByQuietHours: false,
        escalatedToSecondary: false,
      );
    }

    // Info alerts are strictly in-app only
    if (detection.severity == AlertSeverity.info) {
      return AlertDispatchDecision(
        updatedDetection: detection,
        shouldPushNotification: false,
        showUrgentBanner: false,
        countsInUnreadBadge: false,
        suppressedByQuietHours: false,
        escalatedToSecondary: false,
      );
    }

    // Acknowledged detections remain visible in Unit Detail, no new push/escalation
    if (detection.status == DetectionStatus.acknowledged) {
      return AlertDispatchDecision(
        updatedDetection: detection,
        shouldPushNotification: false,
        showUrgentBanner: detection.severity == AlertSeverity.urgent,
        countsInUnreadBadge: false,
        suppressedByQuietHours: false,
        escalatedToSecondary: detection.escalatedToSecondary,
      );
    }

    final isUrgent = detection.severity == AlertSeverity.urgent;
    final last = detection.lastNotifiedAtMs;
    final ageSinceDetected = Duration(
      milliseconds: nowMs - detection.detectedAtMs,
    );
    final escalationDue =
        ageSinceDetected >= escalationAfter(detection.severity);
    final sinceLast =
        last == null ? null : Duration(milliseconds: nowMs - last);

    final bool due;
    if (sinceLast == null) {
      due = true;
    } else if (isUrgent) {
      due = sinceLast >= urgentCooldown;
    } else {
      due = escalationDue &&
          !detection.escalatedToSecondary &&
          sinceLast >= warningCooldown;
    }
    final suppressedByQuiet =
        due && !isUrgent && settings.isWithinQuietHours(currentTime);
    final shouldPush = due && !suppressedByQuiet;

    final nextDetection = detection.copyWith(
      lastNotifiedAtMs: shouldPush ? nowMs : last,
      // A warning counts as escalated only once that push actually goes out.
      escalatedToSecondary: detection.escalatedToSecondary ||
          (escalationDue && (isUrgent || shouldPush)),
    );

    return AlertDispatchDecision(
      updatedDetection: nextDetection,
      shouldPushNotification: shouldPush,
      showUrgentBanner: isUrgent,
      countsInUnreadBadge: true,
      suppressedByQuietHours: suppressedByQuiet,
      escalatedToSecondary: nextDetection.escalatedToSecondary,
    );
  }

  static Duration escalationAfter(AlertSeverity severity) =>
      severity == AlertSeverity.urgent
          ? urgentEscalationAfter
          : warningEscalationAfter;

  /// Reminders to hand to the OS after the first push, so they fire with the
  /// app closed: urgent at 30 min and 1 h, warning once at 24 h (moved to the
  /// end of quiet hours if needed).
  static List<DateTime> followUpTimes(
    RuleDetection detection,
    OwnerAlertSettings settings,
  ) {
    if (detection.status != DetectionStatus.open ||
        detection.severity == AlertSeverity.info ||
        detection.lastNotifiedAtMs == null) {
      return const [];
    }
    final detected =
        DateTime.fromMillisecondsSinceEpoch(detection.detectedAtMs);
    if (detection.severity == AlertSeverity.urgent) {
      return [
        detected.add(urgentCooldown),
        detected.add(urgentEscalationAfter),
      ];
    }
    var at = detected.add(warningEscalationAfter);
    if (settings.isWithinQuietHours(at)) {
      var end = DateTime(at.year, at.month, at.day, settings.quietEndHour);
      if (!end.isAfter(at)) {
        end = DateTime(at.year, at.month, at.day + 1, settings.quietEndHour);
      }
      at = end;
    }
    return [at];
  }

  /// Counts reminders the OS has already delivered, so reopening the app does
  /// not send them a second time.
  static RuleDetection applyDeliveredFollowUps(
    RuleDetection detection,
    OwnerAlertSettings settings,
    DateTime now,
  ) {
    final past = followUpTimes(detection, settings)
        .where((t) => !t.isAfter(now))
        .toList();
    if (past.isEmpty ||
        past.last.millisecondsSinceEpoch <= detection.lastNotifiedAtMs!) {
      return detection;
    }
    final deliveredMs = past.last.millisecondsSinceEpoch;
    return detection.copyWith(
      lastNotifiedAtMs: deliveredMs,
      escalatedToSecondary: detection.escalatedToSecondary ||
          deliveredMs - detection.detectedAtMs >=
              escalationAfter(detection.severity).inMilliseconds,
    );
  }

  /// Acknowledges an open detection: keeps it open on the unit while stopping escalation/push repeats.
  static RuleDetection acknowledge(
    RuleDetection detection, {
    DateTime? now,
  }) {
    final ts = (now ?? DateTime.now()).millisecondsSinceEpoch;
    return detection.copyWith(
      status: DetectionStatus.acknowledged,
      acknowledgedAtMs: ts,
      updatedAtMs: ts,
    );
  }

  /// Dismisses a detection with a mandatory reason and mutes that rule on that unit for 7 days.
  static RuleDetection dismissForSevenDays(
    RuleDetection detection, {
    required String reason,
    DateTime? now,
  }) {
    final trimmed = reason.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('A non-empty dismiss reason is required.');
    }
    final current = now ?? DateTime.now();
    final muteUntil = current.add(dismissMuteDuration);
    return detection.copyWith(
      status: DetectionStatus.dismissed,
      dismissReason: trimmed,
      mutedUntilMs: muteUntil.millisecondsSinceEpoch,
      updatedAtMs: current.millisecondsSinceEpoch,
    );
  }
}
