import '../models/clamp_models.dart';

/// Deterministic multi-day 1-minute ESP32 / clamp time-series fixtures for
/// frozen fruits & vegetables cold-storage warehouses covering:
/// - Learning (< 14 days healthy baseline)
/// - Normal operation (>= 14 days healthy baseline)
/// - Stale stream
/// - R1 through R10 behavioral signatures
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
  r10AuxFanOrVibration,
  staleStream,
}

class ClampFixtures {
  const ClampFixtures._();

  static List<UnitClampConfig> defaultFleetConfigs() {
    return const [
      UnitClampConfig(
        unitId: 'store_01',
        nameEn: 'Frozen Produce Room 01 – Strawberries',
        nameAr: 'غرفة خضار وفواكه مجمدة 01 – فراولة',
        motorVendorPreset: MotorVendorPreset.bitzer,
        meteredLoads: MeteredLoadScope.unverified,
        hasPowerFactor: true,
        defaultPowerFactorSource: PowerFactorSource.measured,
        hasRoomTempSensor: true,
        hasAmbientTempSensor: true,
        samplingIntervalSec: 60,
        aiPredictionIntervalMin: 15,
        minBaselineDays: 14,
      ),
      UnitClampConfig(
        unitId: 'store_02',
        nameEn: 'Frozen Produce Room 02 – Peas & Sweet Corn',
        nameAr: 'غرفة خضار وفواكه مجمدة 02 – بازلاء وذرة',
        motorVendorPreset: MotorVendorPreset.copeland,
        meteredLoads: MeteredLoadScope.unverified,
        hasPowerFactor: true,
        defaultPowerFactorSource: PowerFactorSource.estimated,
        hasRoomTempSensor: true,
        hasAmbientTempSensor: true,
        maxStartsPerHour: 12,
        minRunMinutes: 2.0,
        minOffSeconds: 10,
        samplingIntervalSec: 60,
        aiPredictionIntervalMin: 15,
        minBaselineDays: 14,
      ),
      UnitClampConfig(
        unitId: 'store_03',
        nameEn: 'Frozen Produce Room 03 – Mango & Okra',
        nameAr: 'غرفة خضار وفواكه مجمدة 03 – مانجو وبامية',
        motorVendorPreset: MotorVendorPreset.bitzer,
        meteredLoads: MeteredLoadScope.compressorOnly,
        hasPowerFactor: false,
        hasRoomTempSensor: true,
        hasAmbientTempSensor: false,
        samplingIntervalSec: 60,
        aiPredictionIntervalMin: 15,
        minBaselineDays: 14,
      ),
    ];
  }

  /// Generates realistic samples ending at [now] (or shifted back for stale).
  /// Post-baseline scenarios span 15 days (>= 14-day healthy baseline window),
  /// while [ClampFixtureScenario.learning] spans 5 days (< 14-day baseline).
  static List<ClampSample> generateSamples(
    ClampFixtureScenario scenario, {
    DateTime? referenceNow,
    PowerFactorSource pfSource = PowerFactorSource.measured,
  }) {
    final now = referenceNow ?? DateTime.now();
    final endTime = scenario == ClampFixtureScenario.staleStream
        ? now.subtract(const Duration(minutes: 48))
        : now;

    switch (scenario) {
      case ClampFixtureScenario.learning:
        return _buildMultiDaySeries(
          endTime: endTime,
          totalDays: 5.0, // < 14 days minBaselineDays -> Learning state
          stepSeconds: 300,
          latePowerMultiplier: 1.0,
          lateDutyTarget: 0.50,
          pfSource: pfSource,
        );
      case ClampFixtureScenario.normal:
      case ClampFixtureScenario.staleStream:
        return _buildMultiDaySeries(
          endTime: endTime,
          totalDays: 15.0,
          stepSeconds: 360,
          latePowerMultiplier: 1.0,
          lateDutyTarget: 0.50,
          pfSource: pfSource,
        );

      case ClampFixtureScenario.r1FallingPowerRisingDuty:
        return _buildMultiDaySeries(
          endTime: endTime,
          totalDays: 15.0,
          stepSeconds: 360,
          latePowerMultiplier: 0.942,
          lateDutyTarget: 0.64,
          lateCycleMinutes: 46,
          pfSource: pfSource,
        );

      case ClampFixtureScenario.r2PowerAndDutyRising:
        return _buildMultiDaySeries(
          endTime: endTime,
          totalDays: 15.0,
          stepSeconds: 360,
          latePowerMultiplier: 1.085,
          lateDutyTarget: 0.63,
          roomStableC: -18.0,
          pfSource: pfSource,
        );

      case ClampFixtureScenario.r3AbruptPowerFanStep:
        return _buildMultiDaySeries(
          endTime: endTime,
          totalDays: 15.0,
          stepSeconds: 360,
          latePowerMultiplier: 1.13,
          lateDutyTarget: 0.66,
          abruptStepLastHours: 5,
          dropFanIdleInLateWindow: true,
          pfSource: pfSource,
        );

      case ClampFixtureScenario.r4DefrostMissing:
        return _buildMultiDaySeries(
          endTime: endTime,
          totalDays: 15.0,
          stepSeconds: 360,
          latePowerMultiplier: 1.01,
          lateDutyTarget: 0.63,
          suppressLateDefrost: true,
          pfSource: pfSource,
        );

      case ClampFixtureScenario.r5SteadyDutyCreep:
        return _buildMultiDaySeries(
          endTime: endTime,
          totalDays: 15.0,
          stepSeconds: 360,
          latePowerMultiplier: 1.008,
          lateDutyTarget: 0.66,
          gradualDutyCreep: true,
          pfSource: pfSource,
        );

      case ClampFixtureScenario.r6CapacityDegradingFasterThanPower:
        return _buildMultiDaySeries(
          endTime: endTime,
          totalDays: 15.0,
          stepSeconds: 360,
          latePowerMultiplier: 1.015,
          lateDutyTarget: 0.55,
          lateCycleMinutes: 54,
          latePfOffset: -0.05,
          pfSource: pfSource,
        );

      case ClampFixtureScenario.r7ZeroCurrentOnDemand:
        final base = _buildMultiDaySeries(
          endTime: endTime.subtract(const Duration(minutes: 55)),
          totalDays: 14.5,
          stepSeconds: 420,
          latePowerMultiplier: 1.0,
          lateDutyTarget: 0.50,
          pfSource: pfSource,
        );
        final tail = <ClampSample>[];
        final startTail = endTime.subtract(const Duration(minutes: 54));
        for (var m = 0; m <= 54; m += 1) {
          final ts = startTail.add(Duration(minutes: m));
          final tripAttempt = (m == 15 || m == 31 || m == 47);
          tail.add(
            ClampSample(
              timestampMs: ts.millisecondsSinceEpoch,
              powerW: tripAttempt ? 1950.0 : 0.0,
              powerFactor: tripAttempt ? 0.62 : 0.0,
              powerFactorSource: pfSource,
              ambientTempC: 29.0,
              roomTempC: -17.5 + (m * 0.10),
              coolingDemanded: true,
            ),
          );
        }
        return [...base, ...tail];

      case ClampFixtureScenario.r8ShortCycling:
        // Demonstrates 1-minute ESP32 telemetry carrying internal high-rate
        // sub-minute transition counters (~14 starts/hour, ~1.1 min run time).
        final base = _buildMultiDaySeries(
          endTime: endTime.subtract(const Duration(minutes: 75)),
          totalDays: 14.5,
          stepSeconds: 420,
          latePowerMultiplier: 1.0,
          lateDutyTarget: 0.50,
          pfSource: pfSource,
        );
        final tail = <ClampSample>[];
        final startTail = endTime.subtract(const Duration(minutes: 74));
        for (var m = 0; m <= 74; m += 1) {
          final ts = startTail.add(Duration(minutes: m));
          final startInThisMin = (m % 4 == 0) ? 1 : 0; // 15 starts/hour
          final isOn = (m % 4) <= 1;
          tail.add(
            ClampSample(
              timestampMs: ts.millisecondsSinceEpoch,
              powerW: isOn ? 2260.0 : 160.0,
              powerFactor: isOn ? 0.84 : 0.55,
              powerFactorSource: pfSource,
              ambientTempC: 28.0,
              roomTempC: -17.8,
              coolingDemanded: isOn,
              esp32StartsCount: startInThisMin,
              esp32RunSeconds: startInThisMin == 1 ? 68.0 : 0.0,
            ),
          );
        }
        return [...base, ...tail];

      case ClampFixtureScenario.r9SensorInconsistency:
        final base = _buildMultiDaySeries(
          endTime: endTime.subtract(const Duration(minutes: 45)),
          totalDays: 14.5,
          stepSeconds: 420,
          latePowerMultiplier: 1.0,
          lateDutyTarget: 0.50,
          pfSource: pfSource,
        );
        final tail = <ClampSample>[];
        final startTail = endTime.subtract(const Duration(minutes: 44));
        for (var m = 0; m <= 44; m += 1) {
          final ts = startTail.add(Duration(minutes: m));
          tail.add(
            ClampSample(
              timestampMs: ts.millisecondsSinceEpoch,
              powerW: 0.0,
              powerFactor: 1.18,
              powerFactorSource: pfSource,
              ambientTempC: -18.0 - (m * 0.22),
              roomTempC: -18.0 - (m * 0.22),
              coolingDemanded: false,
            ),
          );
        }
        return [...base, ...tail];

      case ClampFixtureScenario.r10AuxFanOrVibration:
        final base = _buildMultiDaySeries(
          endTime: endTime.subtract(const Duration(minutes: 30)),
          totalDays: 15.0,
          stepSeconds: 360,
          latePowerMultiplier: 1.0,
          lateDutyTarget: 0.50,
          pfSource: pfSource,
        );
        final tail = <ClampSample>[];
        final startTail = endTime.subtract(const Duration(minutes: 29));
        for (var m = 0; m <= 29; m += 1) {
          final ts = startTail.add(Duration(minutes: m));
          tail.add(
            ClampSample(
              timestampMs: ts.millisecondsSinceEpoch,
              powerW: 2210.0,
              powerFactor: 0.84,
              powerFactorSource: pfSource,
              ambientTempC: -17.6,
              fanRpm: 680.0,
              vibrationG: 1.15,
              coolingDemanded: true,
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
    PowerFactorSource pfSource = PowerFactorSource.measured,
  }) {
    final totalSeconds = (totalDays * 86400).round();
    final startTime = endTime.subtract(Duration(seconds: totalSeconds));
    final samples = <ClampSample>[];

    const baseSteadyW = 2200.0;
    const baseFanIdleW = 160.0;
    const baseDuty = 0.50;
    const baseCycleMin = 34;
    final lateStartDay = totalDays >= 14.0 ? (totalDays - 2.0) : 3.0;
    final creepStartDay = totalDays >= 14.0 ? (totalDays - 3.5) : 2.0;

    for (
      var elapsedSec = 0;
      elapsedSec <= totalSeconds;
      elapsedSec += stepSeconds
    ) {
      final ts = startTime.add(Duration(seconds: elapsedSec));
      final dayIndex = elapsedSec / 86400.0;
      final remainingHours = (totalSeconds - elapsedSec) / 3600.0;

      final isLateWindow = abruptStepLastHours != null
          ? remainingHours <= abruptStepLastHours
          : dayIndex >= lateStartDay;

      final hourOfDay = ts.hour + (ts.minute / 60.0);
      final diurnal = ((hourOfDay - 4.0) / 12.0).clamp(-1.0, 1.0);
      final ambientC =
          28.0 +
          (3.0 * (hourOfDay >= 10 && hourOfDay <= 18 ? 1 : -0.7)) +
          (diurnal * 0.4);
      final ambientPowerFactor = 1.0 + ((ambientC - 28.0) * 0.012);

      double targetDuty = baseDuty;
      if (gradualDutyCreep && dayIndex >= creepStartDay) {
        final progress =
            ((dayIndex - creepStartDay) / 3.0).clamp(0.0, 1.0);
        targetDuty = baseDuty + ((lateDutyTarget - baseDuty) * progress);
      } else if (isLateWindow) {
        targetDuty = lateDutyTarget;
      }

      final powerMult = isLateWindow ? latePowerMultiplier : 1.0;
      final cycleMinutes = isLateWindow ? lateCycleMinutes : baseCycleMin;
      final cycleSec = cycleMinutes * 60;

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
          powerW =
              baseSteadyW * ambientPowerFactor * powerMult * pullDownBoost;
          pf = (0.85 + (isLateWindow ? latePfOffset : 0.0)).clamp(0.5, 0.99);
        } else {
          powerW = (isLateWindow && dropFanIdleInLateWindow)
              ? 15.0
              : baseFanIdleW;
          pf = 0.58;
        }
      }

      samples.add(
        ClampSample(
          timestampMs: ts.millisecondsSinceEpoch,
          powerW: double.parse(powerW.toStringAsFixed(1)),
          powerFactor: double.parse(pf.toStringAsFixed(3)),
          powerFactorSource: pfSource,
          peakInrushW: powerW > 500
              ? double.parse((powerW * 4.6).toStringAsFixed(0))
              : null,
          ambientTempC: double.parse(ambientC.toStringAsFixed(1)),
          roomTempC: defrostActive ? roomStableC + 1.1 : roomStableC,
          coolingDemanded: powerW > 400,
        ),
      );
    }

    return samples;
  }
}
