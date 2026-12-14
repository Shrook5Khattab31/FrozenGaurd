import 'package:cold_guard_egypt/models/clamp_models.dart';
import 'package:cold_guard_egypt/services/alert_policy_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const settings = OwnerAlertSettings();
  final noon = DateTime(2026, 6, 1, 12);

  RuleDetection detection(AlertSeverity severity, DateTime at) => RuleDetection(
        detectionId: 'store_01_R8',
        unitId: 'store_01',
        ruleId: RuleId.r8,
        severity: severity,
        provenance: ThresholdProvenance.unvalidatedIndicative,
        evidenceNumbers: const {},
        detectedAtMs: at.millisecondsSinceEpoch,
        updatedAtMs: at.millisecondsSinceEpoch,
      );

  AlertDispatchDecision eval(RuleDetection d, DateTime now) =>
      AlertPolicyService.evaluateNotification(
        detection: d,
        settings: settings,
        now: now,
      );

  test('info never pushes or badges', () {
    final r = eval(detection(AlertSeverity.info, noon), noon);
    expect(r.shouldPushNotification, isFalse);
    expect(r.countsInUnreadBadge, isFalse);
  });

  test('warning re-notifies only after 24 h, with escalation', () {
    final first = eval(detection(AlertSeverity.warning, noon), noon);
    expect(first.shouldPushNotification, isTrue);
    final at7h = eval(first.updatedDetection, noon.add(const Duration(hours: 7)));
    expect(at7h.shouldPushNotification, isFalse);
    final at24h =
        eval(first.updatedDetection, noon.add(const Duration(hours: 24)));
    expect(at24h.shouldPushNotification, isTrue);
    expect(at24h.escalatedToSecondary, isTrue);
  });

  test('quiet hours hold warnings but not urgent', () {
    final night = DateTime(2026, 6, 1, 23);
    expect(
      eval(detection(AlertSeverity.warning, night), night)
          .shouldPushNotification,
      isFalse,
    );
    expect(
      eval(detection(AlertSeverity.urgent, night), night)
          .shouldPushNotification,
      isTrue,
    );
  });

  test('urgent has a 30 min cooldown and escalates after 1 h', () {
    final first = eval(detection(AlertSeverity.urgent, noon), noon);
    final at10 =
        eval(first.updatedDetection, noon.add(const Duration(minutes: 10)));
    expect(at10.shouldPushNotification, isFalse);
    final at60 =
        eval(first.updatedDetection, noon.add(const Duration(hours: 1)));
    expect(at60.shouldPushNotification, isTrue);
    expect(at60.escalatedToSecondary, isTrue);
  });

  test('dismiss needs a reason and mutes for 7 days', () {
    final d = detection(AlertSeverity.warning, noon);
    expect(
      () => AlertPolicyService.dismissForSevenDays(d, reason: '  ', now: noon),
      throwsArgumentError,
    );
    final dismissed = AlertPolicyService.dismissForSevenDays(
      d,
      reason: 'Seasonal loading',
      now: noon,
    );
    expect(dismissed.isMutedAt(noon.add(const Duration(days: 6))), isTrue);
    expect(dismissed.isMutedAt(noon.add(const Duration(days: 8))), isFalse);
  });
}
