import 'dart:math' as math;

import '../models/clamp_models.dart';
import '../models/cold_room.dart';

class DetectionEvaluationResult {
  const DetectionEvaluationResult({
    required this.healthState,
    required this.detections,
    required this.ruleGates,
    required this.isStale,
  });

  final UnitHealthState healthState;
  final List<RuleDetection> detections;
  final List<RuleGateStatus> ruleGates;
  final bool isStale;
}

/// Deterministic R1–R10 backend-mirrored fault detection & reading-interpretation
/// evaluator with explicit rule gating, strict missing-data guardrails, cause-agnostic
/// numeric evidence payloads, and sourced vs. unvalidated threshold tracking.
///
/// Note on Dual-Engine Architecture:
/// In production, both this Rule-Based Engine (R1–R10) and the XGBoost AI Engine
/// (Stage 1 Early Warning + Stage 2 Suspected Fault Classification) execute on the
/// backend (1-min ESP32 telemetry, 15-min AI predictions, 14-day healthy baseline)
/// so alerts continue when the Flutter app is closed. The Flutter app executes this
/// deterministic engine locally for offline Demo Mode fallback and rule-gating display.
class FaultDetectionEngine {
  const FaultDetectionEngine._();

  /// Computes R1–R10 rule gating statuses for a single [SensorTelemetry] snapshot
  /// on Unit Detail so missing inputs and unverified fan-compressor circuits are
  /// always surfaced transparently.
  static List<RuleGateStatus> evaluateTelemetryGates(
    SensorTelemetry telemetry, {
    MeteredLoadScope meteredLoads = MeteredLoadScope.unverified,
    bool baselineReady = true,
  }) {
    final hasPower = telemetry.powerW != null || telemetry.compressorAmps != null;
    final hasAmbient = telemetry.ambientTempC != null;
    final hasAux = telemetry.fanRpm != null || telemetry.vibrationG != null;

    List<String> driftMissing({required bool needsAmbient}) => [
          if (!hasPower) 'power_w',
          if (needsAmbient && !hasAmbient) 'ambient_temp_c',
          if (!baselineReady) '14d_baseline',
        ];

    RuleGateStatus gateForDrift(RuleId id, {required bool needsAmbient}) {
      final missing = driftMissing(needsAmbient: needsAmbient);
      return RuleGateStatus(
        ruleId: id,
        state: missing.isEmpty
            ? RuleGateState.enabled
            : RuleGateState.disabledMissingInput,
        missingInputs: missing,
      );
    }

    return [
      gateForDrift(RuleId.r1, needsAmbient: true),
      gateForDrift(RuleId.r2, needsAmbient: true),
      meteredLoads != MeteredLoadScope.wholeFeed
          ? const RuleGateStatus(
              ruleId: RuleId.r3,
              state: RuleGateState.disabledCircuitUnverified,
            )
          : gateForDrift(RuleId.r3, needsAmbient: false),
      gateForDrift(RuleId.r4, needsAmbient: false),
      gateForDrift(RuleId.r5, needsAmbient: false),
      gateForDrift(RuleId.r6, needsAmbient: false),
      RuleGateStatus(
        ruleId: RuleId.r7,
        state: (hasPower && hasAmbient)
            ? RuleGateState.enabled
            : RuleGateState.disabledMissingInput,
        missingInputs: [
          if (!hasPower) 'power_w',
          if (!hasAmbient) 'ambient_temp_c',
        ],
      ),
      RuleGateStatus(
        ruleId: RuleId.r8,
        state: hasPower
            ? RuleGateState.enabled
            : RuleGateState.disabledMissingInput,
        missingInputs: [if (!hasPower) 'power_w'],
      ),
      // R9 dynamically enabled whenever ambient_temp_c and power_w are available.
      RuleGateStatus(
        ruleId: RuleId.r9,
        state: (hasAmbient && hasPower)
            ? RuleGateState.enabled
            : RuleGateState.disabledMissingInput,
        missingInputs: [
          if (!hasAmbient) 'ambient_temp_c',
          if (!hasPower) 'power_w',
        ],
      ),
      // R10 dynamically enabled only when optional fan_rpm or vibration_g is present.
      RuleGateStatus(
        ruleId: RuleId.r10,
        state: hasAux
            ? RuleGateState.enabled
            : RuleGateState.disabledMissingInput,
        missingInputs: hasAux ? const [] : const ['fan_rpm', 'vibration_g'],
      ),
    ];
  }

  static DetectionEvaluationResult evaluate({
    required UnitClampConfig config,
    required ExtractedClampFeatures? features,
    required List<RuleDetection> existingDetections,
    DateTime? now,
  }) {
    final evalTime = now ?? DateTime.now();
    final nowMs = evalTime.millisecondsSinceEpoch;

    if (features == null) {
      final allMissing = [
        for (final r in RuleId.values)
          RuleGateStatus(
            ruleId: r,
            state: r == RuleId.r3 &&
                    config.meteredLoads != MeteredLoadScope.wholeFeed
                ? RuleGateState.disabledCircuitUnverified
                : RuleGateState.disabledMissingInput,
            missingInputs: r == RuleId.r3 &&
                    config.meteredLoads != MeteredLoadScope.wholeFeed
                ? const []
                : const ['telemetry'],
          ),
      ];
      return DetectionEvaluationResult(
        healthState: UnitHealthState.unavailable,
        detections: const [],
        ruleGates: allMissing,
        isStale: false,
      );
    }

    final ageMinutes = (nowMs - features.lastSampleAtMs) / 60000.0;
    final isStale = ageMinutes > config.staleMinutes;

    final hasPower = features.hasPowerData;
    final hasAmbient =
        config.hasAmbientTempSensor && features.currentAmbientTempC != null;
    final hasDemandOrTemp = hasAmbient ||
        (config.hasRoomTempSensor && features.currentRoomTempC != null) ||
        features.hasCoolingDemandSignal;
    final hasAuxSensors =
        features.latestFanRpm != null || features.latestVibrationG != null;
    final isLearning = features.observedSpanDays < config.minBaselineDays;
    final circuitVerifiedWholeFeed =
        config.meteredLoads == MeteredLoadScope.wholeFeed;

    // Build explicit R1–R10 gating statuses
    List<String> driftMissing({required bool needsAmbient}) => [
          if (!hasPower) 'power_w',
          if (needsAmbient && !hasAmbient) 'ambient_temp_c',
          if (isLearning) '${config.minBaselineDays}d_baseline',
        ];

    final r1Missing = driftMissing(needsAmbient: true);
    final r2Missing = driftMissing(needsAmbient: true);
    final r3Missing = driftMissing(needsAmbient: false);
    final r4Missing = driftMissing(needsAmbient: false);
    final r5Missing = driftMissing(needsAmbient: false);
    final r6Missing = driftMissing(needsAmbient: false);
    final r7Missing = <String>[
      if (!hasPower) 'power_w',
      if (!hasDemandOrTemp) 'ambient_temp_c',
    ];
    final r8Missing = <String>[if (!hasPower) 'power_w'];
    final r9Missing = <String>[
      if (!hasAmbient) 'ambient_temp_c',
      if (!hasPower) 'power_w',
    ];
    final r10Missing = hasAuxSensors
        ? const <String>[]
        : const <String>['fan_rpm', 'vibration_g'];

    final gatesByRule = <RuleId, RuleGateStatus>{
      RuleId.r1: RuleGateStatus(
        ruleId: RuleId.r1,
        state: r1Missing.isEmpty
            ? RuleGateState.enabled
            : RuleGateState.disabledMissingInput,
        missingInputs: r1Missing,
      ),
      RuleId.r2: RuleGateStatus(
        ruleId: RuleId.r2,
        state: r2Missing.isEmpty
            ? RuleGateState.enabled
            : RuleGateState.disabledMissingInput,
        missingInputs: r2Missing,
      ),
      // Never assume fans share the compressor circuit unless explicitly verified.
      RuleId.r3: !circuitVerifiedWholeFeed
          ? const RuleGateStatus(
              ruleId: RuleId.r3,
              state: RuleGateState.disabledCircuitUnverified,
            )
          : RuleGateStatus(
              ruleId: RuleId.r3,
              state: r3Missing.isEmpty
                  ? RuleGateState.enabled
                  : RuleGateState.disabledMissingInput,
              missingInputs: r3Missing,
            ),
      RuleId.r4: RuleGateStatus(
        ruleId: RuleId.r4,
        state: r4Missing.isEmpty
            ? RuleGateState.enabled
            : RuleGateState.disabledMissingInput,
        missingInputs: r4Missing,
      ),
      RuleId.r5: RuleGateStatus(
        ruleId: RuleId.r5,
        state: r5Missing.isEmpty
            ? RuleGateState.enabled
            : RuleGateState.disabledMissingInput,
        missingInputs: r5Missing,
      ),
      RuleId.r6: RuleGateStatus(
        ruleId: RuleId.r6,
        state: r6Missing.isEmpty
            ? RuleGateState.enabled
            : RuleGateState.disabledMissingInput,
        missingInputs: r6Missing,
      ),
      RuleId.r7: RuleGateStatus(
        ruleId: RuleId.r7,
        state: r7Missing.isEmpty
            ? RuleGateState.enabled
            : RuleGateState.disabledMissingInput,
        missingInputs: r7Missing,
      ),
      RuleId.r8: RuleGateStatus(
        ruleId: RuleId.r8,
        state: r8Missing.isEmpty
            ? RuleGateState.enabled
            : RuleGateState.disabledMissingInput,
        missingInputs: r8Missing,
      ),
      // R9 dynamically enabled whenever ambient_temp_c and power_w are non-null.
      RuleId.r9: RuleGateStatus(
        ruleId: RuleId.r9,
        state: r9Missing.isEmpty
            ? RuleGateState.enabled
            : RuleGateState.disabledMissingInput,
        missingInputs: r9Missing,
      ),
      // R10 dynamically enabled whenever optional fan_rpm or vibration_g is non-null.
      RuleId.r10: RuleGateStatus(
        ruleId: RuleId.r10,
        state: r10Missing.isEmpty
            ? RuleGateState.enabled
            : RuleGateState.disabledMissingInput,
        missingInputs: r10Missing,
      ),
    };

    final ruleGates = RuleId.values.map((r) => gatesByRule[r]!).toList();
    bool isEnabled(RuleId id) => gatesByRule[id]!.isEnabled;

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
      if (!isEnabled(ruleId)) return;
      final previous = existingByRule[ruleId];
      if (previous != null &&
          previous.status == DetectionStatus.dismissed &&
          previous.isMutedAt(evalTime)) {
        candidates.add(previous);
        return;
      }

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

    // R9: Control or sensor inconsistency (info only, dynamically gated on ambient_temp_c & power_w)
    if (isEnabled(RuleId.r9)) {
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
          evidence: {
            if (features.sensorContradictionMinutes >= 15.0)
              'contradictionMin': features.sensorContradictionMinutes
            else if (invalidPf)
              'pf': features.matchedLoadPf!
            else
              'flatSamples': 25.0,
            'powerW': features.steadyPowerAmbientNormW,
            if (features.currentAmbientTempC != null)
              'ambientTempC': features.currentAmbientTempC!,
          },
        );
      }
    }

    // R10: Optional direct auxiliary sensor observation (fan_rpm / vibration_g; no circuit assumption)
    if (isEnabled(RuleId.r10)) {
      final lowFanRpm = features.latestFanRpm != null &&
          features.latestFanRpm! < config.minHealthyFanRpm;
      final highVibrationG = features.latestVibrationG != null &&
          features.latestVibrationG! > config.maxHealthyVibrationG;
      if (lowFanRpm || highVibrationG) {
        emitRule(
          ruleId: RuleId.r10,
          severity: AlertSeverity.warning,
          provenance: ThresholdProvenance.unvalidatedIndicative,
          evidence: {
            if (features.latestFanRpm != null)
              'fanRpm': features.latestFanRpm!,
            if (features.latestVibrationG != null)
              'vibrationG': features.latestVibrationG!,
          },
        );
      }
    }

    // R7: Compressor not running while cooling is demanded, or repeated trips
    if (isEnabled(RuleId.r7)) {
      if (features.zeroCurrentDuringDemandMinutes >=
              config.maxDemandZeroCurrentMinutes ||
          features.rapidTripCount >= 3) {
        emitRule(
          ruleId: RuleId.r7,
          severity: AlertSeverity.urgent,
          provenance: (config.hasRoomTempSensor || hasAmbient)
              ? ThresholdProvenance.sourcedStorageAnchor
              : ThresholdProvenance.unvalidatedIndicative,
          evidence: {
            'zeroCurrentMin': features.zeroCurrentDuringDemandMinutes,
            'trips': features.rapidTripCount.toDouble(),
            if (features.currentRoomTempC != null)
              'roomTempC': features.currentRoomTempC!
            else if (features.currentAmbientTempC != null)
              'ambientTempC': features.currentAmbientTempC!,
            'anchorC': config.storageAnchorC,
          },
        );
      }
    }

    // R8: Short cycling (starts/hr above limit, run time below min, or off time below min)
    if (isEnabled(RuleId.r8)) {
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
    }

    // 14-day Baseline Drift Rules: R1–R6
    if (!isLearning && hasPower) {
      final powerDelta = features.powerDeltaFromBaselinePct;
      final dutyDelta = features.dutyDeltaFromBaselinePct;
      final runDelta = features.runTimeDeltaFromBaselinePct;
      final pullDownDelta = features.pullDownDeltaFromBaselinePct;
      final days = math.max(1.0, features.observedSpanDays.roundToDouble());

      // R1: Power BELOW baseline at matched ambient while duty and run time RISE
      if (isEnabled(RuleId.r1) &&
          powerDelta <= -config.powerDriftDownPct &&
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

      // R3: Abrupt step change in shared fan+compressor feed power or loss of fan idle current
      // Gated OFF by default (disabledCircuitUnverified) unless wholeFeed circuit is verified.
      if (isEnabled(RuleId.r3)) {
        final fanDropW =
            features.baseline.fanOnlyPowerW - features.fanIdlePowerW;
        final lostFanStep = features.baseline.fanOnlyPowerW >= 80 &&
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
      }

      // R2: Steady power and duty rising together, room stable
      final r3Fired = candidates.any(
        (d) => d.ruleId == RuleId.r3 && d.isActiveForDashboard,
      );
      if (isEnabled(RuleId.r2) &&
          !r3Fired &&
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
      final r4Triggered = isEnabled(RuleId.r4) &&
          features.missedOrTruncatedDefrosts24h >= 2 &&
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

      // R5: Duty rising steadily across days, power flat or slight rise
      if (isEnabled(RuleId.r5) &&
          !r4Triggered &&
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
      if (isEnabled(RuleId.r6) &&
          !r4Triggered &&
          powerDelta > -config.powerDriftDownPct &&
          maxCapDegrade >= config.capacityDivergencePct &&
          (maxCapDegrade - powerDelta.abs()) >= config.capacityDivergencePct &&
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

    final activeUnmuted = candidates
        .where((d) => d.isActiveForDashboard && !d.isMutedAt(evalTime))
        .toList();

    final UnitHealthState state;
    if (!hasPower) {
      // Missing primary telemetry never falls back to Normal/Healthy.
      state = UnitHealthState.unavailable;
    } else if (activeUnmuted.any((d) => d.severity == AlertSeverity.urgent)) {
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
      ruleGates: ruleGates,
      isStale: isStale,
    );
  }
}
