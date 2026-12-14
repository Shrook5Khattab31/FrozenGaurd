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
/// - `warning`: push + badge, 6 h cooldown, quiet hours 22:00-06:00 respected,
///   unacknowledged re-notifies after 24 h + secondary contact escalation.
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

    // Dismissed & within 7-day mute window -> completely silent
    if (detection.status == DetectionStatus.dismissed &&
        detection.isMutedAt(currentTime)) {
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
    final ageSinceDetected = Duration(
      milliseconds: nowMs - detection.detectedAtMs,
    );
    final escalationLimit = isUrgent
        ? urgentEscalationAfter
        : warningEscalationAfter;
    final shouldEscalate = ageSinceDetected >= escalationLimit;

    final cooldown = isUrgent ? urgentCooldown : warningCooldown;
    final withinCooldown = detection.lastNotifiedAtMs != null &&
        Duration(milliseconds: nowMs - detection.lastNotifiedAtMs!) < cooldown;

    // Warning re-notification check at 24h boundary even if previously notified >6h ago
    final inQuietHours = settings.isWithinQuietHours(currentTime);
    final suppressedByQuiet = !isUrgent && inQuietHours;

    final shouldPush = !withinCooldown && !suppressedByQuiet;

    final nextDetection = detection.copyWith(
      lastNotifiedAtMs: shouldPush ? nowMs : detection.lastNotifiedAtMs,
      escalatedToSecondary:
          detection.escalatedToSecondary || shouldEscalate,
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
