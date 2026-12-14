import '../models/clamp_models.dart';

/// Deterministic multi-day single-clamp time-series fixtures covering:
/// - Learning (<3 days baseline)
/// - Normal operation
/// - Stale stream
/// - R1 through R9 fault signatures
enum ClampFixtureScenario {
  learning,
  normal,
  r1FallingPowerRisingDuty,
  r2PowerAndDutyRising,
  r3AbruptPowerFanStep,
  r4DefrostMissing,
  r5SteadyDutyCreep,
  r6CapacityDegradingFasterThanPower,
  r7ZeroCurrentOnDemand,
  r8ShortCycling,
  r9SensorInconsistency,
  staleStream,
}

class ClampFixtures {
  const ClampFixtures._();

  static List<UnitClampConfig> defaultFleetConfigs() {
    return const [
      UnitClampConfig(
        unitId: 'store_01',
        nameEn: 'Frozen Store 01',
        nameAr: 'مخزن تجميد 01',
        motorVendorPreset: MotorVendorPreset.bitzer,
        meteredLoads: MeteredLoadScope.wholeFeed,
        hasPowerFactor: true,
        hasRoomTempSensor: true,
        hasAmbientTempSensor: true,
        samplingIntervalSec: 10,
      ),
      UnitClampConfig(
        unitId: 'store_02',
        nameEn: 'Frozen Store 02',
        nameAr: 'مخزن تجميد 02',
        motorVendorPreset: MotorVendorPreset.copeland,
        meteredLoads: MeteredLoadScope.wholeFeed,
        hasPowerFactor: true,
        hasRoomTempSensor: true,
        hasAmbientTempSensor: true,
        maxStartsPerHour: 12,
        minRunMinutes: 2.0,
        minOffSeconds: 10,
        samplingIntervalSec: 10,
      ),
      UnitClampConfig(
        unitId: 'store_03',
        nameEn: 'Frozen Store 03',
        nameAr: 'مخزن تجميد 03',
        motorVendorPreset: MotorVendorPreset.bitzer,
        meteredLoads: MeteredLoadScope.compressorOnly,
        hasPowerFactor: false,
        hasRoomTempSensor: true,
        hasAmbientTempSensor: false,
        samplingIntervalSec: 10,
      ),
    ];
  }

  /// Generates realistic clamp samples ending at [now] (or shifted back for stale).
  /// Uses 2-minute synthetic steps over 5 days (~3,600 samples) for R1-R6/Normal,
  /// and 10-second high-resolution steps over recent hours where short-cycling (R8)
  /// or demand cut-out (R7) requires fine cycle resolution.
  static List<ClampSample> generateSamples(
    ClampFixtureScenario scenario, {
    DateTime? referenceNow,
  }) {
    final now = referenceNow ?? DateTime.now();
    final endTime = scenario == ClampFixtureScenario.staleStream
        ? now.subtract(const Duration(minutes: 48))
        : now;

    switch (scenario) {
      case ClampFixtureScenario.learning:
        return _buildMultiDaySeries(
          endTime: endTime,
          totalDays: 1.4, // < 3 days minBaselineDays -> Learning state
          stepSeconds: 180,
          latePowerMultiplier: 1.0,
          lateDutyTarget: 0.50,
        );
      case ClampFixtureScenario.normal:
      case ClampFixtureScenario.staleStream:
        return _buildMultiDaySeries(
          endTime: endTime,
          totalDays: 5.0,
          stepSeconds: 180,
          latePowerMultiplier: 1.0,
          lateDutyTarget: 0.50,
        );

      case ClampFixtureScenario.r1FallingPowerRisingDuty:
        // R1: Power BELOW baseline (-5.8%) while duty & run time RISE (+24%)
        return _buildMultiDaySeries(
          endTime: endTime,
          totalDays: 5.0,
          stepSeconds: 180,
          latePowerMultiplier: 0.942,
          lateDutyTarget: 0.64,
          lateCycleMinutes: 46,
        );

      case ClampFixtureScenario.r2PowerAndDutyRising:
        // R2: Power (+8.5%) and duty (+22%) rising together, room stable at -18 C
        return _buildMultiDaySeries(
          endTime: endTime,
          totalDays: 5.0,
          stepSeconds: 180,
          latePowerMultiplier: 1.085,
          lateDutyTarget: 0.63,
          roomStableC: -18.0,
        );

      case ClampFixtureScenario.r3AbruptPowerFanStep:
        // R3: Step jump in compressor steady power (+13%) & loss of fan-only idle watts, duty up
        return _buildMultiDaySeries(
          endTime: endTime,
          totalDays: 5.0,
          stepSeconds: 180,
          latePowerMultiplier: 1.13,
          lateDutyTarget: 0.66,
          abruptStepLastHours: 5,
          dropFanIdleInLateWindow: true,
        );

      case ClampFixtureScenario.r4DefrostMissing:
        // R4: Defrost dip-then-peak absent in final 24h, followed by rising duty
        return _buildMultiDaySeries(
          endTime: endTime,
          totalDays: 5.0,
          stepSeconds: 180,
          latePowerMultiplier: 1.01,
          lateDutyTarget: 0.63,
          suppressLateDefrost: true,
        );

      case ClampFixtureScenario.r5SteadyDutyCreep:
        // R5: Duty rising monotonically across days 3->4->5 (0.50 -> 0.56 -> 0.62 -> 0.67), power flat (+0.8%)
        return _buildMultiDaySeries(
          endTime: endTime,
          totalDays: 5.0,
          stepSeconds: 180,
          latePowerMultiplier: 1.008,
          lateDutyTarget: 0.66,
          gradualDutyCreep: true,
        );

      case ClampFixtureScenario.r6CapacityDegradingFasterThanPower:
        // R6: Pull-down & mean run time degrade (+34%) much faster than steady power (+1.5%), PF drifts -0.05
        return _buildMultiDaySeries(
          endTime: endTime,
          totalDays: 5.0,
          stepSeconds: 180,
          latePowerMultiplier: 1.015,
          lateDutyTarget: 0.55,
          lateCycleMinutes: 54,
          latePfOffset: -0.05,
        );

      case ClampFixtureScenario.r7ZeroCurrentOnDemand:
        // R7: Normal 4-day baseline, then last 50 minutes zero compressor current while room warms to -12.5 C
        final base = _buildMultiDaySeries(
          endTime: endTime.subtract(const Duration(minutes: 55)),
          totalDays: 4.5,
          stepSeconds: 240,
          latePowerMultiplier: 1.0,
          lateDutyTarget: 0.50,
        );
        final tail = <ClampSample>[];
        final startTail = endTime.subtract(const Duration(minutes: 54));
        for (var m = 0; m <= 54; m += 1) {
          final ts = startTail.add(Duration(minutes: m));
          // Brief 20-second aborted trip attempt every 16 minutes
          final tripAttempt = (m == 15 || m == 31 || m == 47);
          tail.add(
            ClampSample(
              timestampMs: ts.millisecondsSinceEpoch,
              powerW: tripAttempt ? 1950.0 : 0.0,
              powerFactor: tripAttempt ? 0.62 : 0.0,
              ambientTempC: 29.0,
              roomTempC: -17.5 + (m * 0.10), // Warms to -12.1 C (cooling demanded!)
              coolingDemanded: true,
            ),
          );
        }
        return [...base, ...tail];

      case ClampFixtureScenario.r8ShortCycling:
        // R8: Normal 4-day baseline, then last 75 minutes cycling 14 starts/hour with 1.2 min run time
        final base = _buildMultiDaySeries(
          endTime: endTime.subtract(const Duration(minutes: 75)),
          totalDays: 4.5,
          stepSeconds: 240,
          latePowerMultiplier: 1.0,
          lateDutyTarget: 0.50,
        );
        final tail = <ClampSample>[];
        final startTail = endTime.subtract(const Duration(minutes: 74));
        // 255-second cycle (~14.1 starts/hour): 70s ON (1.17 min < 3 min BITZER min run), 185s OFF
        for (var sec = 0; sec <= 74 * 60; sec += 15) {
          final ts = startTail.add(Duration(seconds: sec));
          final phase = sec % 255;
          final isOn = phase < 70;
          tail.add(
            ClampSample(
              timestampMs: ts.millisecondsSinceEpoch,
              powerW: isOn ? 2260.0 : 160.0,
              powerFactor: isOn ? 0.84 : 0.55,
              ambientTempC: 28.0,
              roomTempC: -17.8,
              coolingDemanded: isOn,
            ),
          );
        }
        return [...base, ...tail];

      case ClampFixtureScenario.r9SensorInconsistency:
        // R9: Clamp shows 0 W for 40 min while room sensor claims room is cooling from -18 C down to -26 C
        final base = _buildMultiDaySeries(
          endTime: endTime.subtract(const Duration(minutes: 45)),
          totalDays: 4.5,
          stepSeconds: 240,
          latePowerMultiplier: 1.0,
          lateDutyTarget: 0.50,
        );
        final tail = <ClampSample>[];
        final startTail = endTime.subtract(const Duration(minutes: 44));
        for (var m = 0; m <= 44; m += 1) {
          final ts = startTail.add(Duration(minutes: m));
          tail.add(
            ClampSample(
              timestampMs: ts.millisecondsSinceEpoch,
              powerW: 0.0,
              powerFactor: 1.18, // Impossible PF > 1.0 + cooling without power
              ambientTempC: 30.0,
              roomTempC: -18.0 - (m * 0.22),
              coolingDemanded: false,
            ),
          );
        }
        return [...base, ...tail];
    }
  }

  static List<ClampSample> _buildMultiDaySeries({
    required DateTime endTime,
    required double totalDays,
    required int stepSeconds,
    required double latePowerMultiplier,
    required double lateDutyTarget,
    int lateCycleMinutes = 34,
    double roomStableC = -18.2,
    int? abruptStepLastHours,
    bool dropFanIdleInLateWindow = false,
    bool suppressLateDefrost = false,
    bool gradualDutyCreep = false,
    double latePfOffset = 0.0,
  }) {
    final totalSeconds = (totalDays * 86400).round();
    final startTime = endTime.subtract(Duration(seconds: totalSeconds));
    final samples = <ClampSample>[];

    const baseSteadyW = 2200.0;
    const baseFanIdleW = 160.0;
    const baseDuty = 0.50;
    const baseCycleMin = 34;

    for (var elapsedSec = 0; elapsedSec <= totalSeconds; elapsedSec += stepSeconds) {
      final ts = startTime.add(Duration(seconds: elapsedSec));
      final dayIndex = elapsedSec / 86400.0;
      final remainingHours = (totalSeconds - elapsedSec) / 3600.0;

      final isLateWindow = abruptStepLastHours != null
          ? remainingHours <= abruptStepLastHours
          : dayIndex >= 3.0;

      // Smooth diurnal ambient wave around 28 C (night ~23 C, afternoon ~33 C)
      final hourOfDay = ts.hour + (ts.minute / 60.0);
      final diurnal = ((hourOfDay - 4.0) / 12.0).clamp(-1.0, 1.0);
      final ambientC = 28.0 + (3.0 * (hourOfDay >= 10 && hourOfDay <= 18 ? 1 : -0.7)) + (diurnal * 0.4);
      final ambientPowerFactor = 1.0 + ((ambientC - 28.0) * 0.012);

      double targetDuty = baseDuty;
      if (gradualDutyCreep && dayIndex >= 2.0) {
        final progress = ((dayIndex - 2.0) / 3.0).clamp(0.0, 1.0);
        targetDuty = baseDuty + ((lateDutyTarget - baseDuty) * progress);
      } else if (isLateWindow) {
        targetDuty = lateDutyTarget;
      }

      final powerMult = isLateWindow ? latePowerMultiplier : 1.0;
      final cycleMinutes = isLateWindow ? lateCycleMinutes : baseCycleMin;
      final cycleSec = cycleMinutes * 60;

      // Periodic 22-minute defrost every 6 hours (dip to 0/heater -> 12-min recovery peak)
      final secIn6h = elapsedSec % (6 * 3600);
      final inDefrostSlot = secIn6h >= 3600 && secIn6h < (3600 + 22 * 60);
      final inPostDefrostPeak =
          secIn6h >= (3600 + 22 * 60) && secIn6h < (3600 + 34 * 60);

      final defrostActive =
          inDefrostSlot && !(suppressLateDefrost && remainingHours <= 26);
      final recoveryPeakActive =
          inPostDefrostPeak && !(suppressLateDefrost && remainingHours <= 26);

      double powerW;
      double pf;
      if (defrostActive) {
        // Dip (compressor off / low drain heater dip)
        powerW = 45.0;
        pf = 0.98;
      } else if (recoveryPeakActive) {
        powerW = baseSteadyW * ambientPowerFactor * powerMult * 1.16;
        pf = (0.86 + (isLateWindow ? latePfOffset : 0.0)).clamp(0.5, 0.99);
      } else {
        final posInCycle = elapsedSec % cycleSec;
        final isOn = posInCycle < (cycleSec * targetDuty);
        if (isOn) {
          final pullDownBoost = posInCycle < 180 ? 1.04 : 1.0;
          powerW = baseSteadyW * ambientPowerFactor * powerMult * pullDownBoost;
          pf = (0.85 + (isLateWindow ? latePfOffset : 0.0)).clamp(0.5, 0.99);
        } else {
          powerW = (isLateWindow && dropFanIdleInLateWindow) ? 15.0 : baseFanIdleW;
          pf = 0.58;
        }
      }

      samples.add(
        ClampSample(
          timestampMs: ts.millisecondsSinceEpoch,
          powerW: double.parse(powerW.toStringAsFixed(1)),
          powerFactor: double.parse(pf.toStringAsFixed(3)),
          peakInrushW: powerW > 500 ? double.parse((powerW * 4.6).toStringAsFixed(0)) : null,
          ambientTempC: double.parse(ambientC.toStringAsFixed(1)),
          roomTempC: defrostActive ? roomStableC + 1.1 : roomStableC,
          coolingDemanded: powerW > 400,
        ),
      );
    }

    return samples;
  }
}
