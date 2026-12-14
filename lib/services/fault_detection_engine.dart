import 'dart:math' as math;

import '../models/clamp_models.dart';

class DetectionEvaluationResult {
  const DetectionEvaluationResult({
    required this.healthState,
    required this.detections,
    required this.isStale,
  });

  final UnitHealthState healthState;
  final List<RuleDetection> detections;
  final bool isStale;
}

/// Deterministic R1-R9 fault detection evaluator with strict cause-agnostic
/// numeric evidence payloads and sourced vs. unvalidated threshold tracking.
class FaultDetectionEngine {
  const FaultDetectionEngine._();

  static DetectionEvaluationResult evaluate({
    required UnitClampConfig config,
    required ExtractedClampFeatures? features,
    required List<RuleDetection> existingDetections,
    DateTime? now,
  }) {
    final evalTime = now ?? DateTime.now();
    final nowMs = evalTime.millisecondsSinceEpoch;

    if (features == null) {
      return const DetectionEvaluationResult(
        healthState: UnitHealthState.learning,
        detections: [],
        isStale: false,
      );
    }

    final ageMinutes = (nowMs - features.lastSampleAtMs) / 60000.0;
    final isStale = ageMinutes > config.staleMinutes;

    // R9 can always fire as info-only when readings contradict the power signal
    final candidates = <RuleDetection>[];
    final existingByRule = <RuleId, RuleDetection>{
      for (final d in existingDetections) d.ruleId: d,
    };

    void emitRule({
      required RuleId ruleId,
      required AlertSeverity severity,
      required ThresholdProvenance provenance,
      required Map<String, double> evidence,
    }) {
      final previous = existingByRule[ruleId];
      // Respect active 7-day dismiss mute for this rule on this unit
      if (previous != null &&
          previous.status == DetectionStatus.dismissed &&
          previous.isMutedAt(evalTime)) {
        candidates.add(previous);
        return;
      }

      // A rise in severity starts a new alert (and its own escalation clock).
      // Severity is not lowered while active, so it cannot flap past cooldowns.
      if (previous != null &&
          previous.isActiveForDashboard &&
          severity.index <= previous.severity.index) {
        candidates.add(
          previous.copyWith(
            evidenceNumbers: evidence,
            updatedAtMs: nowMs,
          ),
        );
      } else {
        candidates.add(
          RuleDetection(
            detectionId: '${config.unitId}_${ruleId.code}',
            unitId: config.unitId,
            ruleId: ruleId,
            severity: severity,
            provenance: provenance,
            evidenceNumbers: evidence,
            detectedAtMs: nowMs,
            updatedAtMs: nowMs,
          ),
        );
      }
    }

    // R9: Control or sensor inconsistency (info only, in-app only)
    final invalidPf = config.hasPowerFactor &&
        features.matchedLoadPf != null &&
        (features.matchedLoadPf! > 1.0 || features.matchedLoadPf! <= 0.05);
    if (features.sensorContradictionMinutes >= 15.0 ||
        features.isFlatlined ||
        invalidPf) {
      emitRule(
        ruleId: RuleId.r9,
        severity: AlertSeverity.info,
        provenance: ThresholdProvenance.unvalidatedIndicative,
        // Only what was actually measured for the condition that fired.
        evidence: {
          if (features.sensorContradictionMinutes >= 15.0)
            'contradictionMin': features.sensorContradictionMinutes
          else if (invalidPf)
            'pf': features.matchedLoadPf!
          else
            'flatSamples': 25.0,
          'powerW': features.steadyPowerAmbientNormW,
        },
      );
    }

    // Immediate operational safety rules R7 & R8 apply even during baseline learning
    // R7: Compressor not running while cooling is demanded, or repeated trips
    if (features.zeroCurrentDuringDemandMinutes >=
            config.maxDemandZeroCurrentMinutes ||
        features.rapidTripCount >= 3) {
      emitRule(
        ruleId: RuleId.r7,
        severity: AlertSeverity.urgent,
        provenance: config.hasRoomTempSensor
            ? ThresholdProvenance.sourcedStorageAnchor
            : ThresholdProvenance.unvalidatedIndicative,
        evidence: {
          'zeroCurrentMin': features.zeroCurrentDuringDemandMinutes,
          'trips': features.rapidTripCount.toDouble(),
          if (features.currentRoomTempC != null)
            'roomTempC': features.currentRoomTempC!,
          'anchorC': config.storageAnchorC,
        },
      );
    }

    // R8: Short cycling (starts/hr above limit, run time below min, or off time below min)
    final startsExceeded =
        features.startsPerHourLastHour > config.maxStartsPerHour;
    final minRunViolated = features.startsPerHourLastHour >= 3 &&
        features.minRunMinutesObserved > 0 &&
        features.minRunMinutesObserved < config.minRunMinutes;
    final minOffViolated = features.startsPerHourLastHour >= 3 &&
        features.minOffSecondsObserved > 0 &&
        features.minOffSecondsObserved < config.minOffSeconds;

    if (startsExceeded || minRunViolated || minOffViolated) {
      final isAbsMax =
          features.startsPerHourLastHour >= config.absMaxStartsPerHour;
      final prov = config.motorVendorPreset == MotorVendorPreset.copeland
          ? ThresholdProvenance.sourcedCopeland
          : ThresholdProvenance.sourcedBitzer;
      emitRule(
        ruleId: RuleId.r8,
        severity: isAbsMax ? AlertSeverity.urgent : AlertSeverity.warning,
        provenance: prov,
        evidence: {
          'startsPerHr': features.startsPerHourLastHour,
          'limitStartsPerHr': config.maxStartsPerHour.toDouble(),
          'minRunMin': features.minRunMinutesObserved,
          'limitMinRunMin': config.minRunMinutes,
        },
      );
    }

    // Learning Gate: R1-R6 compare against learned multi-day baseline
    final isLearning = features.observedSpanDays < config.minBaselineDays;
    if (!isLearning) {
      final powerDelta = features.powerDeltaFromBaselinePct;
      final dutyDelta = features.dutyDeltaFromBaselinePct;
      final runDelta = features.runTimeDeltaFromBaselinePct;
      final pullDownDelta = features.pullDownDeltaFromBaselinePct;
      final days = math.max(1.0, features.observedSpanDays.roundToDouble());

      // R1: Power BELOW baseline at matched ambient while duty and run time RISE
      if (powerDelta <= -config.powerDriftDownPct &&
          (dutyDelta >= config.dutyDriftPct ||
              runDelta >= config.dutyDriftPct)) {
        emitRule(
          ruleId: RuleId.r1,
          severity: AlertSeverity.warning,
          provenance: ThresholdProvenance.unvalidatedIndicative,
          evidence: {
            'powerDownPct': powerDelta.abs(),
            'dutyUpPct': math.max(dutyDelta, runDelta),
            'days': days,
          },
        );
      }

      // R3: Abrupt step change in power or loss of fan idle current, duty up
      final fanDropW =
          features.baseline.fanOnlyPowerW - features.fanIdlePowerW;
      final lostFanStep =
          config.meteredLoads == MeteredLoadScope.wholeFeed &&
          features.baseline.fanOnlyPowerW >= 80 &&
          fanDropW >= (config.fanStepWatts * 0.65);
      final abruptPowerStep =
          features.recentStepPowerDeltaPct.abs() >= config.stepPowerPct;

      if ((abruptPowerStep || lostFanStep) &&
          dutyDelta >= (config.dutyDriftPct * 0.8)) {
        emitRule(
          ruleId: RuleId.r3,
          severity: AlertSeverity.urgent,
          provenance: ThresholdProvenance.unvalidatedIndicative,
          evidence: {
            'stepPowerPct': abruptPowerStep
                ? features.recentStepPowerDeltaPct.abs()
                : powerDelta.abs(),
            'dutyPct': features.dutyCycle24h * 100.0,
            'fanDropW': math.max(0.0, fanDropW),
          },
        );
      }

      // R2: Steady power and duty rising together, room stable (when not an abrupt R3 step)
      final r3Fired = candidates.any(
        (d) => d.ruleId == RuleId.r3 && d.isActiveForDashboard,
      );
      if (!r3Fired &&
          powerDelta >= config.powerDriftUpPct &&
          dutyDelta >= config.dutyDriftPct &&
          (!config.hasRoomTempSensor || features.roomTempStable)) {
        emitRule(
          ruleId: RuleId.r2,
          severity: AlertSeverity.warning,
          provenance: ThresholdProvenance.unvalidatedIndicative,
          evidence: {
            'powerUpPct': powerDelta,
            'dutyUpPct': dutyDelta,
            'days': days,
          },
        );
      }

      // R4: Defrost signature absent, truncated, or reshaped, then rising duty
      final r4Triggered = features.missedOrTruncatedDefrosts24h >= 2 &&
          dutyDelta >= config.dutyDriftPct;
      if (r4Triggered) {
        emitRule(
          ruleId: RuleId.r4,
          severity: AlertSeverity.warning,
          provenance: ThresholdProvenance.unvalidatedIndicative,
          evidence: {
            'missedDefrosts':
                features.missedOrTruncatedDefrosts24h.toDouble(),
            'dutyUpPct': dutyDelta,
          },
        );
      }

      // R5: Duty rising steadily across days, power flat or slight rise (defrost normal)
      if (!r4Triggered &&
          features.dutyCreepMonotonicDays >= 2 &&
          dutyDelta >= config.dutyDriftPct &&
          powerDelta > -config.powerDriftDownPct &&
          powerDelta < config.powerDriftUpPct) {
        emitRule(
          ruleId: RuleId.r5,
          severity: AlertSeverity.warning,
          provenance: ThresholdProvenance.unvalidatedIndicative,
          evidence: {
            'baseDutyPct': features.baseline.dutyCycleFraction * 100.0,
            'currDutyPct': features.dutyCycle24h * 100.0,
            'days': features.dutyCreepMonotonicDays.toDouble() + 1,
          },
        );
      }

      // R6: Capacity proxy (run time / pull-down) degrading faster than steady power
      final maxCapDegrade = math.max(runDelta, pullDownDelta);
      if (!r4Triggered &&
          powerDelta > -config.powerDriftDownPct &&
          maxCapDegrade >= config.capacityDivergencePct &&
          (maxCapDegrade - powerDelta.abs()) >=
              config.capacityDivergencePct &&
          features.dutyCreepMonotonicDays < 2) {
        emitRule(
          ruleId: RuleId.r6,
          severity: AlertSeverity.warning,
          provenance: ThresholdProvenance.unvalidatedIndicative,
          evidence: {
            'runTimeUpPct': maxCapDegrade,
            'powerDeltaPct': powerDelta,
            if (features.pfDeltaFromBaseline != null)
              'pfDelta': features.pfDeltaFromBaseline!,
            'days': days,
          },
        );
      }
    }

    // Derive the single UnitHealthState for the Dashboard:
    // Learning | Normal | Watch | Act Now
    final activeUnmuted = candidates
        .where((d) => d.isActiveForDashboard && !d.isMutedAt(evalTime))
        .toList();

    final UnitHealthState state;
    if (activeUnmuted.any((d) => d.severity == AlertSeverity.urgent)) {
      state = UnitHealthState.actNow;
    } else if (isLearning) {
      state = UnitHealthState.learning;
    } else if (activeUnmuted.any((d) => d.severity == AlertSeverity.warning)) {
      state = UnitHealthState.watch;
    } else {
      state = UnitHealthState.normal;
    }

    return DetectionEvaluationResult(
      healthState: state,
      detections: candidates,
      isStale: isStale,
    );
  }
}
