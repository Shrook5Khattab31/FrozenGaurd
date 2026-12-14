import 'dart:convert';

import 'ml_alert.dart';

export 'ml_alert.dart' show PowerFactorSource;

enum UnitHealthState {
  learning,
  normal,
  watch,
  actNow,
  unavailable;

  static UnitHealthState fromWire(String? raw) {
    switch (raw) {
      case 'learning':
        return UnitHealthState.learning;
      case 'watch':
        return UnitHealthState.watch;
      case 'actNow':
        return UnitHealthState.actNow;
      case 'unavailable':
        return UnitHealthState.unavailable;
      default:
        return UnitHealthState.normal;
    }
  }
}

/// Electrical circuit scope metered by the current clamp.
///
/// Defaults to [unverified] because fan-compressor shared circuit wiring is
/// NOT confirmed in the hardware design and must never be assumed.
enum MeteredLoadScope {
  unverified,
  compressorOnly,
  wholeFeed;

  static MeteredLoadScope fromWire(String? raw) {
    switch (raw) {
      case 'compressorOnly':
        return MeteredLoadScope.compressorOnly;
      case 'wholeFeed':
        return MeteredLoadScope.wholeFeed;
      default:
        return MeteredLoadScope.unverified;
    }
  }
}

enum MotorVendorPreset {
  bitzer,
  copeland,
  custom;

  static MotorVendorPreset fromWire(String? raw) {
    switch (raw) {
      case 'copeland':
        return MotorVendorPreset.copeland;
      case 'custom':
        return MotorVendorPreset.custom;
      default:
        return MotorVendorPreset.bitzer;
    }
  }
}

enum ThresholdProvenance {
  sourcedBitzer,
  sourcedCopeland,
  sourcedStorageAnchor,
  unvalidatedIndicative,
}

enum RuleId {
  r1('R1'),
  r2('R2'),
  r3('R3'),
  r4('R4'),
  r5('R5'),
  r6('R6'),
  r7('R7'),
  r8('R8'),
  r9('R9'),
  r10('R10');

  const RuleId(this.code);
  final String code;

  static RuleId fromCode(String raw) {
    return RuleId.values.firstWhere(
      (r) => r.code.toUpperCase() == raw.toUpperCase(),
      orElse: () => RuleId.r9,
    );
  }
}

enum RuleGateState {
  enabled,
  disabledMissingInput,
  disabledCircuitUnverified;

  static RuleGateState fromWire(String? raw) {
    switch (raw) {
      case 'disabledMissingInput':
        return RuleGateState.disabledMissingInput;
      case 'disabledCircuitUnverified':
        return RuleGateState.disabledCircuitUnverified;
      default:
        return RuleGateState.enabled;
    }
  }
}

/// Explicit runtime gating status for each rule in R1–R10.
class RuleGateStatus {
  const RuleGateStatus({
    required this.ruleId,
    required this.state,
    this.missingInputs = const [],
  });

  final RuleId ruleId;
  final RuleGateState state;
  final List<String> missingInputs;

  bool get isEnabled => state == RuleGateState.enabled;

  Map<String, dynamic> toJson() => {
        'ruleId': ruleId.code,
        'state': state.name,
        if (missingInputs.isNotEmpty) 'missingInputs': missingInputs,
      };

  factory RuleGateStatus.fromJson(Map<String, dynamic> json) {
    return RuleGateStatus(
      ruleId: RuleId.fromCode(json['ruleId'] as String? ?? 'R9'),
      state: RuleGateState.fromWire(json['state'] as String?),
      missingInputs: (json['missingInputs'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
    );
  }
}

enum AlertSeverity {
  info,
  warning,
  urgent;

  static AlertSeverity fromWire(String? raw) {
    switch (raw) {
      case 'urgent':
        return AlertSeverity.urgent;
      case 'warning':
        return AlertSeverity.warning;
      default:
        return AlertSeverity.info;
    }
  }
}

enum DetectionStatus {
  open,
  acknowledged,
  dismissed;

  static DetectionStatus fromWire(String? raw) {
    switch (raw) {
      case 'acknowledged':
        return DetectionStatus.acknowledged;
      case 'dismissed':
        return DetectionStatus.dismissed;
      default:
        return DetectionStatus.open;
    }
  }
}

enum ScreenViewState {
  loading,
  empty,
  stale,
  offline,
  error,
  ready,
}

/// 1-minute ESP32 telemetry reading.
///
/// Every sensor field is nullable when missing so unavailable inputs stay `null`
/// and render as `"Unavailable"` / `"غير متاح"` instead of falling back to `0` or healthy.
/// No pressure sensors are present in the hardware design.
/// Note: The ESP32 firmware tracks compressor on/off transitions internally at a
/// higher sub-second rate between 1-minute publishes via [esp32StartsCount] and
/// [esp32RunSeconds] for accurate start count and runtime.
class ClampSample {
  const ClampSample({
    required this.timestampMs,
    this.powerW,
    this.powerFactor,
    this.powerFactorSource,
    this.peakInrushW,
    this.ambientTempC,
    this.roomTempC,
    this.fanRpm,
    this.vibrationG,
    this.coolingDemanded,
    this.esp32StartsCount,
    this.esp32RunSeconds,
  });

  final int timestampMs;
  final double? powerW;
  final double? powerFactor;
  final PowerFactorSource? powerFactorSource;
  final double? peakInrushW;

  /// Room / cold-store temperature (`ambient_temp_c` in confirmed hardware schema).
  final double? ambientTempC;

  /// Optional explicit cold-room temperature alias when reported separately.
  final double? roomTempC;

  /// Optional evaporator/condenser fan speed in RPM (`fan_rpm` in full AI design).
  final double? fanRpm;

  /// Optional accelerometer vibration in g (`vibration_g` in full AI design).
  final double? vibrationG;

  final bool? coolingDemanded;

  /// Optional sub-minute compressor start transitions counted internally on ESP32.
  final int? esp32StartsCount;

  /// Optional sub-minute compressor run duration (seconds) accumulated internally on ESP32.
  final double? esp32RunSeconds;

  DateTime get timestamp => DateTime.fromMillisecondsSinceEpoch(timestampMs);

  Map<String, dynamic> toJson() => {
        'ts': timestampMs,
        if (powerW != null) 'p': powerW,
        if (powerFactor != null) 'pf': powerFactor,
        if (powerFactorSource != null) 'pfs': powerFactorSource!.toWire(),
        if (peakInrushW != null) 'pk': peakInrushW,
        if (ambientTempC != null) 'amb': ambientTempC,
        if (roomTempC != null) 'rm': roomTempC,
        if (fanRpm != null) 'rpm': fanRpm,
        if (vibrationG != null) 'vib_g': vibrationG,
        if (coolingDemanded != null) 'dem': coolingDemanded,
        if (esp32StartsCount != null) 'starts': esp32StartsCount,
        if (esp32RunSeconds != null) 'run_s': esp32RunSeconds,
      };

  factory ClampSample.fromJson(Map<String, dynamic> json) {
    final tsRaw = json['ts'] ?? json['timestamp_ms'];
    final ts = tsRaw is num
        ? tsRaw.toInt()
        : (json['timestamp'] is String
            ? DateTime.tryParse(json['timestamp'] as String)
                    ?.millisecondsSinceEpoch ??
                DateTime.now().millisecondsSinceEpoch
            : DateTime.now().millisecondsSinceEpoch);

    double? optDouble(Object? a, [Object? b]) {
      final raw = a ?? b;
      if (raw is num && raw.isFinite) return raw.toDouble();
      return null;
    }

    int? optInt(Object? a, [Object? b]) {
      final raw = a ?? b;
      if (raw is num && raw.isFinite) return raw.toInt();
      return null;
    }

    return ClampSample(
      timestampMs: ts,
      powerW: optDouble(json['p'], json['power_w']),
      powerFactor: optDouble(json['pf'], json['power_factor']),
      powerFactorSource: PowerFactorSource.tryFromWire(
        json['pfs'] ?? json['power_factor_source'],
      ),
      peakInrushW: optDouble(json['pk'], json['peak_inrush_w']),
      ambientTempC: optDouble(json['amb'], json['ambient_temp_c']),
      roomTempC: optDouble(json['rm'], json['room_temp_c']),
      fanRpm: optDouble(json['rpm'], json['fan_rpm']),
      vibrationG: optDouble(json['vib_g'], json['vibration_g']),
      coolingDemanded: (json['dem'] ?? json['cooling_demanded']) as bool?,
      esp32StartsCount: optInt(json['starts'], json['esp32_starts']),
      esp32RunSeconds: optDouble(json['run_s'], json['esp32_run_s']),
    );
  }
}

/// Per-unit confirmed hardware & rule threshold configuration separating sourced
/// limits from user-editable indicative/unvalidated rules of thumb.
///
/// Confirmed hardware cadence:
/// - ESP32 telemetry publish interval: 60 s (1 minute), with internal high-rate
///   compressor on/off transition tracking on the ESP32.
/// - Backend AI prediction interval: 15 minutes.
/// - Healthy baseline learning window: 14 days.
/// - No pressure sensors; fan-compressor circuit sharing is NOT confirmed
///   ([MeteredLoadScope.unverified] by default).
class UnitClampConfig {
  const UnitClampConfig({
    required this.unitId,
    required this.nameEn,
    required this.nameAr,
    this.hasPowerFactor = true,
    this.defaultPowerFactorSource = PowerFactorSource.measured,
    this.samplingIntervalSec = 60,
    this.aiPredictionIntervalMin = 15,
    this.esp32TracksInternalTransitions = true,
    this.meteredLoads = MeteredLoadScope.unverified,
    this.hasRoomTempSensor = true,
    this.hasAmbientTempSensor = true,
    this.motorVendorPreset = MotorVendorPreset.bitzer,
    // Sourced defaults (BITZER: 6-10 DOL starts/h, abs max 6-20, min run 2-5 min;
    // Copeland: 12 starts/h, 10 s min off; Storage anchor: -18 C)
    this.maxStartsPerHour = 8,
    this.absMaxStartsPerHour = 15,
    this.minRunMinutes = 3.0,
    this.minOffSeconds = 10,
    this.storageAnchorC = -18.0,
    // Indicative / unvalidated defaults (explicitly badged in UI & editable)
    this.dutyDriftPct = 10.0,
    this.powerDriftUpPct = 5.0,
    this.powerDriftDownPct = 3.0,
    this.stepPowerPct = 8.0,
    this.fanStepWatts = 140.0,
    this.expectedDefrostIntervalHours = 6.0,
    this.minDefrostMinutes = 12.0,
    this.capacityDivergencePct = 12.0,
    this.maxDemandZeroCurrentMinutes = 35.0,
    this.minHealthyFanRpm = 900.0,
    this.maxHealthyVibrationG = 0.85,
    this.standbyCutoffWatts = 80.0,
    this.compressorOnThresholdWatts = 450.0,
    this.staleMinutes = 15,
    this.minBaselineDays = 14,
  });

  final String unitId;
  final String nameEn;
  final String nameAr;
  final bool hasPowerFactor;
  final PowerFactorSource defaultPowerFactorSource;

  /// ESP32 telemetry reporting interval in seconds (confirmed: 60s / 1 minute).
  final int samplingIntervalSec;

  /// Backend XGBoost AI prediction interval in minutes (confirmed: 15 minutes).
  final int aiPredictionIntervalMin;

  /// True because ESP32 samples compressor transitions internally at higher rate.
  final bool esp32TracksInternalTransitions;

  final MeteredLoadScope meteredLoads;
  final bool hasRoomTempSensor;
  final bool hasAmbientTempSensor;
  final MotorVendorPreset motorVendorPreset;

  // Sourced limits
  final int maxStartsPerHour;
  final int absMaxStartsPerHour;
  final double minRunMinutes;
  final int minOffSeconds;
  final double storageAnchorC;

  // Unvalidated / indicative user-editable config parameters
  final double dutyDriftPct;
  final double powerDriftUpPct;
  final double powerDriftDownPct;
  final double stepPowerPct;
  final double fanStepWatts;
  final double expectedDefrostIntervalHours;
  final double minDefrostMinutes;
  final double capacityDivergencePct;
  final double maxDemandZeroCurrentMinutes;
  final double minHealthyFanRpm;
  final double maxHealthyVibrationG;
  final double standbyCutoffWatts;
  final double compressorOnThresholdWatts;
  final int staleMinutes;

  /// Healthy baseline window in days (confirmed: 14 days).
  final int minBaselineDays;

  UnitClampConfig applyVendorPreset(MotorVendorPreset preset) {
    switch (preset) {
      case MotorVendorPreset.bitzer:
        return copyWith(
          motorVendorPreset: MotorVendorPreset.bitzer,
          maxStartsPerHour: 8,
          absMaxStartsPerHour: 15,
          minRunMinutes: 3.0,
          minOffSeconds: 10,
        );
      case MotorVendorPreset.copeland:
        return copyWith(
          motorVendorPreset: MotorVendorPreset.copeland,
          maxStartsPerHour: 12,
          absMaxStartsPerHour: 16,
          minRunMinutes: 2.0,
          minOffSeconds: 10,
        );
      case MotorVendorPreset.custom:
        return copyWith(motorVendorPreset: MotorVendorPreset.custom);
    }
  }

  UnitClampConfig copyWith({
    String? nameEn,
    String? nameAr,
    bool? hasPowerFactor,
    PowerFactorSource? defaultPowerFactorSource,
    int? samplingIntervalSec,
    int? aiPredictionIntervalMin,
    bool? esp32TracksInternalTransitions,
    MeteredLoadScope? meteredLoads,
    bool? hasRoomTempSensor,
    bool? hasAmbientTempSensor,
    MotorVendorPreset? motorVendorPreset,
    int? maxStartsPerHour,
    int? absMaxStartsPerHour,
    double? minRunMinutes,
    int? minOffSeconds,
    double? storageAnchorC,
    double? dutyDriftPct,
    double? powerDriftUpPct,
    double? powerDriftDownPct,
    double? stepPowerPct,
    double? expectedDefrostIntervalHours,
    int? staleMinutes,
    int? minBaselineDays,
  }) {
    return UnitClampConfig(
      unitId: unitId,
      nameEn: nameEn ?? this.nameEn,
      nameAr: nameAr ?? this.nameAr,
      hasPowerFactor: hasPowerFactor ?? this.hasPowerFactor,
      defaultPowerFactorSource:
          defaultPowerFactorSource ?? this.defaultPowerFactorSource,
      samplingIntervalSec: samplingIntervalSec ?? this.samplingIntervalSec,
      aiPredictionIntervalMin:
          aiPredictionIntervalMin ?? this.aiPredictionIntervalMin,
      esp32TracksInternalTransitions:
          esp32TracksInternalTransitions ?? this.esp32TracksInternalTransitions,
      meteredLoads: meteredLoads ?? this.meteredLoads,
      hasRoomTempSensor: hasRoomTempSensor ?? this.hasRoomTempSensor,
      hasAmbientTempSensor: hasAmbientTempSensor ?? this.hasAmbientTempSensor,
      motorVendorPreset: motorVendorPreset ?? this.motorVendorPreset,
      maxStartsPerHour: maxStartsPerHour ?? this.maxStartsPerHour,
      absMaxStartsPerHour: absMaxStartsPerHour ?? this.absMaxStartsPerHour,
      minRunMinutes: minRunMinutes ?? this.minRunMinutes,
      minOffSeconds: minOffSeconds ?? this.minOffSeconds,
      storageAnchorC: storageAnchorC ?? this.storageAnchorC,
      dutyDriftPct: dutyDriftPct ?? this.dutyDriftPct,
      powerDriftUpPct: powerDriftUpPct ?? this.powerDriftUpPct,
      powerDriftDownPct: powerDriftDownPct ?? this.powerDriftDownPct,
      stepPowerPct: stepPowerPct ?? this.stepPowerPct,
      fanStepWatts: fanStepWatts,
      expectedDefrostIntervalHours:
          expectedDefrostIntervalHours ?? this.expectedDefrostIntervalHours,
      minDefrostMinutes: minDefrostMinutes,
      capacityDivergencePct: capacityDivergencePct,
      maxDemandZeroCurrentMinutes: maxDemandZeroCurrentMinutes,
      minHealthyFanRpm: minHealthyFanRpm,
      maxHealthyVibrationG: maxHealthyVibrationG,
      standbyCutoffWatts: standbyCutoffWatts,
      compressorOnThresholdWatts: compressorOnThresholdWatts,
      staleMinutes: staleMinutes ?? this.staleMinutes,
      minBaselineDays: minBaselineDays ?? this.minBaselineDays,
    );
  }

  Map<String, dynamic> toJson() => {
        'unitId': unitId,
        'nameEn': nameEn,
        'nameAr': nameAr,
        'hasPowerFactor': hasPowerFactor,
        'defaultPowerFactorSource': defaultPowerFactorSource.toWire(),
        'samplingIntervalSec': samplingIntervalSec,
        'aiPredictionIntervalMin': aiPredictionIntervalMin,
        'esp32TracksInternalTransitions': esp32TracksInternalTransitions,
        'meteredLoads': meteredLoads.name,
        'hasRoomTempSensor': hasRoomTempSensor,
        'hasAmbientTempSensor': hasAmbientTempSensor,
        'motorVendorPreset': motorVendorPreset.name,
        'maxStartsPerHour': maxStartsPerHour,
        'absMaxStartsPerHour': absMaxStartsPerHour,
        'minRunMinutes': minRunMinutes,
        'minOffSeconds': minOffSeconds,
        'storageAnchorC': storageAnchorC,
        'dutyDriftPct': dutyDriftPct,
        'powerDriftUpPct': powerDriftUpPct,
        'powerDriftDownPct': powerDriftDownPct,
        'stepPowerPct': stepPowerPct,
        'expectedDefrostIntervalHours': expectedDefrostIntervalHours,
        'staleMinutes': staleMinutes,
        'minBaselineDays': minBaselineDays,
      };

  factory UnitClampConfig.fromJson(Map<String, dynamic> json) {
    return UnitClampConfig(
      unitId: json['unitId'] as String? ?? 'store_01',
      nameEn: json['nameEn'] as String? ?? 'Frozen Produce Room 01',
      nameAr: json['nameAr'] as String? ?? 'غرفة خضار وفواكه مجمدة 01',
      hasPowerFactor: json['hasPowerFactor'] as bool? ?? true,
      defaultPowerFactorSource:
          PowerFactorSource.tryFromWire(json['defaultPowerFactorSource']) ??
              PowerFactorSource.measured,
      samplingIntervalSec:
          (json['samplingIntervalSec'] as num?)?.toInt() ?? 60,
      aiPredictionIntervalMin:
          (json['aiPredictionIntervalMin'] as num?)?.toInt() ?? 15,
      esp32TracksInternalTransitions:
          json['esp32TracksInternalTransitions'] as bool? ?? true,
      meteredLoads:
          MeteredLoadScope.fromWire(json['meteredLoads'] as String?),
      hasRoomTempSensor: json['hasRoomTempSensor'] as bool? ?? true,
      hasAmbientTempSensor: json['hasAmbientTempSensor'] as bool? ?? true,
      motorVendorPreset:
          MotorVendorPreset.fromWire(json['motorVendorPreset'] as String?),
      maxStartsPerHour: (json['maxStartsPerHour'] as num?)?.toInt() ?? 8,
      absMaxStartsPerHour:
          (json['absMaxStartsPerHour'] as num?)?.toInt() ?? 15,
      minRunMinutes: (json['minRunMinutes'] as num?)?.toDouble() ?? 3.0,
      minOffSeconds: (json['minOffSeconds'] as num?)?.toInt() ?? 10,
      storageAnchorC: (json['storageAnchorC'] as num?)?.toDouble() ?? -18.0,
      dutyDriftPct: (json['dutyDriftPct'] as num?)?.toDouble() ?? 10.0,
      powerDriftUpPct: (json['powerDriftUpPct'] as num?)?.toDouble() ?? 5.0,
      powerDriftDownPct:
          (json['powerDriftDownPct'] as num?)?.toDouble() ?? 3.0,
      stepPowerPct: (json['stepPowerPct'] as num?)?.toDouble() ?? 8.0,
      expectedDefrostIntervalHours:
          (json['expectedDefrostIntervalHours'] as num?)?.toDouble() ?? 6.0,
      staleMinutes: (json['staleMinutes'] as num?)?.toInt() ?? 15,
      minBaselineDays: (json['minBaselineDays'] as num?)?.toInt() ?? 14,
    );
  }
}

/// Learned 14-day healthy reference baseline for a cold-store unit.
class ClampBaseline {
  const ClampBaseline({
    required this.steadyPowerW,
    required this.powerBandHalfWidthW,
    required this.nightSteadyPowerW,
    required this.dutyCycleFraction,
    required this.meanRunMinutes,
    required this.pullDownMinutes,
    required this.startsPerHour,
    required this.fanOnlyPowerW,
    this.matchedLoadPf,
    this.pfBandHalfWidth = 0.03,
    this.inrushRatio,
    required this.defrostCountPerDay,
    required this.meanDefrostMinutes,
    required this.referenceAmbientC,
    required this.learnedDays,
  });

  final double steadyPowerW;
  final double powerBandHalfWidthW;
  final double nightSteadyPowerW;
  final double dutyCycleFraction;
  final double meanRunMinutes;
  final double pullDownMinutes;
  final double startsPerHour;
  final double fanOnlyPowerW;
  final double? matchedLoadPf;
  final double pfBandHalfWidth;
  final double? inrushRatio;
  final double defrostCountPerDay;
  final double meanDefrostMinutes;
  final double referenceAmbientC;
  final double learnedDays;

  Map<String, dynamic> toJson() => {
        'steadyPowerW': steadyPowerW,
        'powerBandHalfWidthW': powerBandHalfWidthW,
        'nightSteadyPowerW': nightSteadyPowerW,
        'dutyCycleFraction': dutyCycleFraction,
        'meanRunMinutes': meanRunMinutes,
        'pullDownMinutes': pullDownMinutes,
        'startsPerHour': startsPerHour,
        'fanOnlyPowerW': fanOnlyPowerW,
        'matchedLoadPf': matchedLoadPf,
        'pfBandHalfWidth': pfBandHalfWidth,
        'inrushRatio': inrushRatio,
        'defrostCountPerDay': defrostCountPerDay,
        'meanDefrostMinutes': meanDefrostMinutes,
        'referenceAmbientC': referenceAmbientC,
        'learnedDays': learnedDays,
      };

  factory ClampBaseline.fromJson(Map<String, dynamic> json) {
    return ClampBaseline(
      steadyPowerW: (json['steadyPowerW'] as num?)?.toDouble() ?? 2200.0,
      powerBandHalfWidthW:
          (json['powerBandHalfWidthW'] as num?)?.toDouble() ?? 110.0,
      nightSteadyPowerW:
          (json['nightSteadyPowerW'] as num?)?.toDouble() ?? 2050.0,
      dutyCycleFraction:
          (json['dutyCycleFraction'] as num?)?.toDouble() ?? 0.52,
      meanRunMinutes: (json['meanRunMinutes'] as num?)?.toDouble() ?? 18.0,
      pullDownMinutes: (json['pullDownMinutes'] as num?)?.toDouble() ?? 22.0,
      startsPerHour: (json['startsPerHour'] as num?)?.toDouble() ?? 1.8,
      fanOnlyPowerW: (json['fanOnlyPowerW'] as num?)?.toDouble() ?? 160.0,
      matchedLoadPf: (json['matchedLoadPf'] as num?)?.toDouble(),
      pfBandHalfWidth: (json['pfBandHalfWidth'] as num?)?.toDouble() ?? 0.03,
      inrushRatio: (json['inrushRatio'] as num?)?.toDouble(),
      defrostCountPerDay:
          (json['defrostCountPerDay'] as num?)?.toDouble() ?? 4.0,
      meanDefrostMinutes:
          (json['meanDefrostMinutes'] as num?)?.toDouble() ?? 22.0,
      referenceAmbientC:
          (json['referenceAmbientC'] as num?)?.toDouble() ?? 28.0,
      learnedDays: (json['learnedDays'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class DefrostSlotSummary {
  const DefrostSlotSummary({
    required this.timestampMs,
    required this.durationMinutes,
    required this.hasRecoveryPeak,
    required this.status, // 'normal', 'truncated', 'missed'
  });

  final int timestampMs;
  final double durationMinutes;
  final bool hasRecoveryPeak;
  final String status;

  Map<String, dynamic> toJson() => {
        'ts': timestampMs,
        'dur': durationMinutes,
        'peak': hasRecoveryPeak,
        'st': status,
      };

  factory DefrostSlotSummary.fromJson(Map<String, dynamic> json) {
    return DefrostSlotSummary(
      timestampMs: (json['ts'] as num?)?.toInt() ?? 0,
      durationMinutes: (json['dur'] as num?)?.toDouble() ?? 0,
      hasRecoveryPeak: json['peak'] as bool? ?? false,
      status: json['st'] as String? ?? 'normal',
    );
  }
}

class TrendPoint {
  const TrendPoint({
    required this.label,
    required this.steadyPowerW,
    required this.dutyPct,
    required this.startsPerHour,
    this.powerFactor,
  });

  final String label;
  final double steadyPowerW;
  final double dutyPct;
  final double startsPerHour;
  final double? powerFactor;

  Map<String, dynamic> toJson() => {
        'l': label,
        'p': steadyPowerW,
        'd': dutyPct,
        's': startsPerHour,
        if (powerFactor != null) 'pf': powerFactor,
      };

  factory TrendPoint.fromJson(Map<String, dynamic> json) {
    return TrendPoint(
      label: json['l'] as String? ?? '',
      steadyPowerW: (json['p'] as num?)?.toDouble() ?? 0,
      dutyPct: (json['d'] as num?)?.toDouble() ?? 0,
      startsPerHour: (json['s'] as num?)?.toDouble() ?? 0,
      powerFactor: (json['pf'] as num?)?.toDouble(),
    );
  }
}

/// Complete extracted clamp feature rollup produced off the UI isolate.
class ExtractedClampFeatures {
  const ExtractedClampFeatures({
    required this.computedAtMs,
    required this.lastSampleAtMs,
    required this.observedSpanDays,
    required this.dataCoveragePct,
    required this.isFlatlined,
    this.hasPowerData = true,
    this.latestPowerW,
    required this.steadyPowerAmbientNormW,
    required this.nightBaselinePowerW,
    required this.fanIdlePowerW,
    required this.dutyCycle24h,
    required this.startsPerHourLastHour,
    required this.startsPerHour24hMean,
    required this.meanRunMinutes,
    required this.minRunMinutesObserved,
    required this.minOffSecondsObserved,
    required this.pullDownMinutes,
    required this.recentStepPowerDeltaPct,
    required this.dutyCreepMonotonicDays,
    required this.missedOrTruncatedDefrosts24h,
    required this.zeroCurrentDuringDemandMinutes,
    required this.rapidTripCount,
    required this.sensorContradictionMinutes,
    this.matchedLoadPf,
    this.powerFactorSource,
    this.inrushRatio,
    required this.inrushMeasurable,
    this.currentRoomTempC,
    this.currentAmbientTempC,
    this.latestFanRpm,
    this.latestVibrationG,
    this.hasCoolingDemandSignal = false,
    required this.roomTempStable,
    required this.baseline,
    required this.defrostStrip,
    required this.trendPoints,
  });

  final int computedAtMs;
  final int lastSampleAtMs;
  final double observedSpanDays;
  final double dataCoveragePct;
  final bool isFlatlined;
  final bool hasPowerData;
  final double? latestPowerW;

  final double steadyPowerAmbientNormW;
  final double nightBaselinePowerW;
  final double fanIdlePowerW;
  final double dutyCycle24h;
  final double startsPerHourLastHour;
  final double startsPerHour24hMean;
  final double meanRunMinutes;
  final double minRunMinutesObserved;
  final double minOffSecondsObserved;
  final double pullDownMinutes;
  final double recentStepPowerDeltaPct;
  final int dutyCreepMonotonicDays;
  final int missedOrTruncatedDefrosts24h;
  final double zeroCurrentDuringDemandMinutes;
  final int rapidTripCount;
  final double sensorContradictionMinutes;

  final double? matchedLoadPf;
  final PowerFactorSource? powerFactorSource;
  final double? inrushRatio;
  final bool inrushMeasurable;
  final double? currentRoomTempC;
  final double? currentAmbientTempC;
  final double? latestFanRpm;
  final double? latestVibrationG;
  final bool hasCoolingDemandSignal;
  final bool roomTempStable;

  final ClampBaseline baseline;
  final List<DefrostSlotSummary> defrostStrip;
  final List<TrendPoint> trendPoints;

  double get powerDeltaFromBaselinePct {
    if (!hasPowerData || baseline.steadyPowerW <= 0) return 0;
    return ((steadyPowerAmbientNormW - baseline.steadyPowerW) /
            baseline.steadyPowerW) *
        100.0;
  }

  double get dutyDeltaFromBaselinePct {
    if (!hasPowerData || baseline.dutyCycleFraction <= 0) return 0;
    return ((dutyCycle24h - baseline.dutyCycleFraction) /
            baseline.dutyCycleFraction) *
        100.0;
  }

  double get runTimeDeltaFromBaselinePct {
    if (!hasPowerData || baseline.meanRunMinutes <= 0) return 0;
    return ((meanRunMinutes - baseline.meanRunMinutes) /
            baseline.meanRunMinutes) *
        100.0;
  }

  double get pullDownDeltaFromBaselinePct {
    if (!hasPowerData || baseline.pullDownMinutes <= 0) return 0;
    return ((pullDownMinutes - baseline.pullDownMinutes) /
            baseline.pullDownMinutes) *
        100.0;
  }

  double? get pfDeltaFromBaseline {
    if (matchedLoadPf == null || baseline.matchedLoadPf == null) return null;
    return matchedLoadPf! - baseline.matchedLoadPf!;
  }

  Map<String, dynamic> toJson() => {
        'computedAtMs': computedAtMs,
        'lastSampleAtMs': lastSampleAtMs,
        'observedSpanDays': observedSpanDays,
        'dataCoveragePct': dataCoveragePct,
        'isFlatlined': isFlatlined,
        'hasPowerData': hasPowerData,
        'latestPowerW': latestPowerW,
        'steadyPowerAmbientNormW': steadyPowerAmbientNormW,
        'nightBaselinePowerW': nightBaselinePowerW,
        'fanIdlePowerW': fanIdlePowerW,
        'dutyCycle24h': dutyCycle24h,
        'startsPerHourLastHour': startsPerHourLastHour,
        'startsPerHour24hMean': startsPerHour24hMean,
        'meanRunMinutes': meanRunMinutes,
        'minRunMinutesObserved': minRunMinutesObserved,
        'minOffSecondsObserved': minOffSecondsObserved,
        'pullDownMinutes': pullDownMinutes,
        'recentStepPowerDeltaPct': recentStepPowerDeltaPct,
        'dutyCreepMonotonicDays': dutyCreepMonotonicDays,
        'missedOrTruncatedDefrosts24h': missedOrTruncatedDefrosts24h,
        'zeroCurrentDuringDemandMinutes': zeroCurrentDuringDemandMinutes,
        'rapidTripCount': rapidTripCount,
        'sensorContradictionMinutes': sensorContradictionMinutes,
        'matchedLoadPf': matchedLoadPf,
        'powerFactorSource': powerFactorSource?.toWire(),
        'inrushRatio': inrushRatio,
        'inrushMeasurable': inrushMeasurable,
        'currentRoomTempC': currentRoomTempC,
        'currentAmbientTempC': currentAmbientTempC,
        'latestFanRpm': latestFanRpm,
        'latestVibrationG': latestVibrationG,
        'hasCoolingDemandSignal': hasCoolingDemandSignal,
        'roomTempStable': roomTempStable,
        'baseline': baseline.toJson(),
        'defrostStrip': defrostStrip.map((d) => d.toJson()).toList(),
        'trendPoints': trendPoints.map((t) => t.toJson()).toList(),
      };

  factory ExtractedClampFeatures.fromJson(Map<String, dynamic> json) {
    return ExtractedClampFeatures(
      computedAtMs: (json['computedAtMs'] as num?)?.toInt() ?? 0,
      lastSampleAtMs: (json['lastSampleAtMs'] as num?)?.toInt() ?? 0,
      observedSpanDays: (json['observedSpanDays'] as num?)?.toDouble() ?? 0,
      dataCoveragePct: (json['dataCoveragePct'] as num?)?.toDouble() ?? 100,
      isFlatlined: json['isFlatlined'] as bool? ?? false,
      hasPowerData: json['hasPowerData'] as bool? ?? true,
      latestPowerW: (json['latestPowerW'] as num?)?.toDouble(),
      steadyPowerAmbientNormW:
          (json['steadyPowerAmbientNormW'] as num?)?.toDouble() ?? 0,
      nightBaselinePowerW:
          (json['nightBaselinePowerW'] as num?)?.toDouble() ?? 0,
      fanIdlePowerW: (json['fanIdlePowerW'] as num?)?.toDouble() ?? 0,
      dutyCycle24h: (json['dutyCycle24h'] as num?)?.toDouble() ?? 0,
      startsPerHourLastHour:
          (json['startsPerHourLastHour'] as num?)?.toDouble() ?? 0,
      startsPerHour24hMean:
          (json['startsPerHour24hMean'] as num?)?.toDouble() ?? 0,
      meanRunMinutes: (json['meanRunMinutes'] as num?)?.toDouble() ?? 0,
      minRunMinutesObserved:
          (json['minRunMinutesObserved'] as num?)?.toDouble() ?? 0,
      minOffSecondsObserved:
          (json['minOffSecondsObserved'] as num?)?.toDouble() ?? 0,
      pullDownMinutes: (json['pullDownMinutes'] as num?)?.toDouble() ?? 0,
      recentStepPowerDeltaPct:
          (json['recentStepPowerDeltaPct'] as num?)?.toDouble() ?? 0,
      dutyCreepMonotonicDays:
          (json['dutyCreepMonotonicDays'] as num?)?.toInt() ?? 0,
      missedOrTruncatedDefrosts24h:
          (json['missedOrTruncatedDefrosts24h'] as num?)?.toInt() ?? 0,
      zeroCurrentDuringDemandMinutes:
          (json['zeroCurrentDuringDemandMinutes'] as num?)?.toDouble() ?? 0,
      rapidTripCount: (json['rapidTripCount'] as num?)?.toInt() ?? 0,
      sensorContradictionMinutes:
          (json['sensorContradictionMinutes'] as num?)?.toDouble() ?? 0,
      matchedLoadPf: (json['matchedLoadPf'] as num?)?.toDouble(),
      powerFactorSource:
          PowerFactorSource.tryFromWire(json['powerFactorSource']),
      inrushRatio: (json['inrushRatio'] as num?)?.toDouble(),
      inrushMeasurable: json['inrushMeasurable'] as bool? ?? false,
      currentRoomTempC: (json['currentRoomTempC'] as num?)?.toDouble(),
      currentAmbientTempC: (json['currentAmbientTempC'] as num?)?.toDouble(),
      latestFanRpm: (json['latestFanRpm'] as num?)?.toDouble(),
      latestVibrationG: (json['latestVibrationG'] as num?)?.toDouble(),
      hasCoolingDemandSignal: json['hasCoolingDemandSignal'] as bool? ?? false,
      roomTempStable: json['roomTempStable'] as bool? ?? true,
      baseline: ClampBaseline.fromJson(
        Map<String, dynamic>.from(json['baseline'] as Map? ?? {}),
      ),
      defrostStrip: (json['defrostStrip'] as List<dynamic>? ?? [])
          .map(
            (e) =>
                DefrostSlotSummary.fromJson(Map<String, dynamic>.from(e as Map)),
          )
          .toList(),
      trendPoints: (json['trendPoints'] as List<dynamic>? ?? [])
          .map((e) => TrendPoint.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
    );
  }
}

/// Structured, cause-agnostic detection record with numeric evidence metrics.
class RuleDetection {
  const RuleDetection({
    required this.detectionId,
    required this.unitId,
    required this.ruleId,
    required this.severity,
    required this.provenance,
    required this.evidenceNumbers,
    required this.detectedAtMs,
    required this.updatedAtMs,
    this.status = DetectionStatus.open,
    this.acknowledgedAtMs,
    this.dismissReason,
    this.mutedUntilMs,
    this.lastNotifiedAtMs,
    this.escalatedToSecondary = false,
  });

  final String detectionId;
  final String unitId;
  final RuleId ruleId;
  final AlertSeverity severity;
  final ThresholdProvenance provenance;
  final Map<String, double> evidenceNumbers;
  final int detectedAtMs;
  final int updatedAtMs;
  final DetectionStatus status;
  final int? acknowledgedAtMs;
  final String? dismissReason;
  final int? mutedUntilMs;
  final int? lastNotifiedAtMs;
  final bool escalatedToSecondary;

  bool isMutedAt(DateTime when) =>
      mutedUntilMs != null && when.millisecondsSinceEpoch < mutedUntilMs!;

  bool get isActiveForDashboard =>
      status == DetectionStatus.open || status == DetectionStatus.acknowledged;

  RuleDetection copyWith({
    AlertSeverity? severity,
    Map<String, double>? evidenceNumbers,
    int? updatedAtMs,
    DetectionStatus? status,
    int? acknowledgedAtMs,
    String? dismissReason,
    int? mutedUntilMs,
    int? lastNotifiedAtMs,
    bool? escalatedToSecondary,
  }) {
    return RuleDetection(
      detectionId: detectionId,
      unitId: unitId,
      ruleId: ruleId,
      severity: severity ?? this.severity,
      provenance: provenance,
      evidenceNumbers: evidenceNumbers ?? this.evidenceNumbers,
      detectedAtMs: detectedAtMs,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
      status: status ?? this.status,
      acknowledgedAtMs: acknowledgedAtMs ?? this.acknowledgedAtMs,
      dismissReason: dismissReason ?? this.dismissReason,
      mutedUntilMs: mutedUntilMs ?? this.mutedUntilMs,
      lastNotifiedAtMs: lastNotifiedAtMs ?? this.lastNotifiedAtMs,
      escalatedToSecondary: escalatedToSecondary ?? this.escalatedToSecondary,
    );
  }

  String encodeEvidenceJson() => jsonEncode({
        'provenance': provenance.name,
        'numbers': evidenceNumbers,
        if (lastNotifiedAtMs != null) 'lastNotifiedAtMs': lastNotifiedAtMs,
      });

  Map<String, dynamic> toLocalJson() => {
        'detectionId': detectionId,
        'unitId': unitId,
        'ruleId': ruleId.code,
        'severity': severity.name,
        'provenance': provenance.name,
        'evidenceNumbers': evidenceNumbers,
        'detectedAtMs': detectedAtMs,
        'updatedAtMs': updatedAtMs,
        'status': status.name,
        'acknowledgedAtMs': acknowledgedAtMs,
        'dismissReason': dismissReason,
        'mutedUntilMs': mutedUntilMs,
        'lastNotifiedAtMs': lastNotifiedAtMs,
        'escalatedToSecondary': escalatedToSecondary,
      };

  factory RuleDetection.fromLocalJson(Map<String, dynamic> json) {
    final rawNums = json['evidenceNumbers'] as Map? ?? {};
    final parsedNums = <String, double>{};
    for (final entry in rawNums.entries) {
      if (entry.value is num) {
        parsedNums[entry.key.toString()] = (entry.value as num).toDouble();
      }
    }

    final provName = json['provenance'] as String?;
    final prov = ThresholdProvenance.values.firstWhere(
      (p) => p.name == provName,
      orElse: () => ThresholdProvenance.unvalidatedIndicative,
    );

    return RuleDetection(
      detectionId: json['detectionId'] as String? ?? '',
      unitId: json['unitId'] as String? ?? 'store_01',
      ruleId: RuleId.fromCode(json['ruleId'] as String? ?? 'R9'),
      severity: AlertSeverity.fromWire(json['severity'] as String?),
      provenance: prov,
      evidenceNumbers: parsedNums,
      detectedAtMs: (json['detectedAtMs'] as num?)?.toInt() ?? 0,
      updatedAtMs: (json['updatedAtMs'] as num?)?.toInt() ?? 0,
      status: DetectionStatus.fromWire(json['status'] as String?),
      acknowledgedAtMs: (json['acknowledgedAtMs'] as num?)?.toInt(),
      dismissReason: json['dismissReason'] as String?,
      mutedUntilMs: (json['mutedUntilMs'] as num?)?.toInt(),
      lastNotifiedAtMs: (json['lastNotifiedAtMs'] as num?)?.toInt(),
      escalatedToSecondary: json['escalatedToSecondary'] as bool? ?? false,
    );
  }
}

/// Technician intervention log record.
class InterventionEntry {
  const InterventionEntry({
    required this.interventionId,
    required this.unitId,
    required this.unitName,
    required this.actionSummary,
    required this.notes,
    required this.resetBaseline,
    required this.loggedAtMs,
  });

  final String interventionId;
  final String unitId;
  final String unitName;
  final String actionSummary;
  final String notes;
  final bool resetBaseline;
  final int loggedAtMs;

  Map<String, dynamic> toJson() => {
        'interventionId': interventionId,
        'unitId': unitId,
        'unitName': unitName,
        'actionSummary': actionSummary,
        'notes': notes,
        'resetBaseline': resetBaseline,
        'loggedAtMs': loggedAtMs,
      };

  factory InterventionEntry.fromJson(Map<String, dynamic> json) {
    return InterventionEntry(
      interventionId: json['interventionId'] as String? ?? '',
      unitId: json['unitId'] as String? ?? 'store_01',
      unitName: json['unitName'] as String? ?? 'Frozen Produce Room 01',
      actionSummary: json['actionSummary'] as String? ?? '',
      notes: json['notes'] as String? ?? '',
      resetBaseline: json['resetBaseline'] as bool? ?? false,
      loggedAtMs: (json['loggedAtMs'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Global owner alert preferences (quiet hours 22:00-06:00, escalation contacts).
class OwnerAlertSettings {
  const OwnerAlertSettings({
    this.quietStartHour = 22,
    this.quietEndHour = 6,
    this.primaryContact = '',
    this.secondaryContact = '',
    this.fcmToken,
    this.onboardingCompleted = false,
  });

  final int quietStartHour;
  final int quietEndHour;
  final String primaryContact;
  final String secondaryContact;
  final String? fcmToken;
  final bool onboardingCompleted;

  bool isWithinQuietHours(DateTime localTime) {
    final h = localTime.hour;
    if (quietStartHour == quietEndHour) return false;
    if (quietStartHour > quietEndHour) {
      // Overnight span, e.g. 22:00 -> 06:00
      return h >= quietStartHour || h < quietEndHour;
    }
    return h >= quietStartHour && h < quietEndHour;
  }

  OwnerAlertSettings copyWith({
    int? quietStartHour,
    int? quietEndHour,
    String? primaryContact,
    String? secondaryContact,
    String? fcmToken,
    bool? onboardingCompleted,
  }) {
    return OwnerAlertSettings(
      quietStartHour: quietStartHour ?? this.quietStartHour,
      quietEndHour: quietEndHour ?? this.quietEndHour,
      primaryContact: primaryContact ?? this.primaryContact,
      secondaryContact: secondaryContact ?? this.secondaryContact,
      fcmToken: fcmToken ?? this.fcmToken,
      onboardingCompleted: onboardingCompleted ?? this.onboardingCompleted,
    );
  }

  Map<String, dynamic> toJson() => {
        'quietStartHour': quietStartHour,
        'quietEndHour': quietEndHour,
        'primaryContact': primaryContact,
        'secondaryContact': secondaryContact,
        'fcmToken': fcmToken,
        'onboardingCompleted': onboardingCompleted,
      };

  factory OwnerAlertSettings.fromJson(Map<String, dynamic> json) {
    return OwnerAlertSettings(
      quietStartHour: (json['quietStartHour'] as num?)?.toInt() ?? 22,
      quietEndHour: (json['quietEndHour'] as num?)?.toInt() ?? 6,
      primaryContact: json['primaryContact'] as String? ?? '',
      secondaryContact: json['secondaryContact'] as String? ?? '',
      fcmToken: json['fcmToken'] as String?,
      onboardingCompleted: json['onboardingCompleted'] as bool? ?? false,
    );
  }
}

/// Combined state snapshot for a monitored frozen-produce cold-store unit.
class MonitoredStoreUnit {
  const MonitoredStoreUnit({
    required this.config,
    required this.healthState,
    this.features,
    this.detections = const [],
    this.ruleGates = const [],
    this.aiDiagnosis,
    this.isStale = false,
  });

  final UnitClampConfig config;
  final UnitHealthState healthState;
  final ExtractedClampFeatures? features;
  final List<RuleDetection> detections;
  final List<RuleGateStatus> ruleGates;
  final MlAlert? aiDiagnosis;
  final bool isStale;

  List<RuleDetection> get activeDetections =>
      detections.where((d) => d.isActiveForDashboard).toList();

  MonitoredStoreUnit copyWith({
    UnitClampConfig? config,
    UnitHealthState? healthState,
    ExtractedClampFeatures? features,
    List<RuleDetection>? detections,
    List<RuleGateStatus>? ruleGates,
    MlAlert? aiDiagnosis,
    bool? isStale,
  }) {
    return MonitoredStoreUnit(
      config: config ?? this.config,
      healthState: healthState ?? this.healthState,
      features: features ?? this.features,
      detections: detections ?? this.detections,
      ruleGates: ruleGates ?? this.ruleGates,
      aiDiagnosis: aiDiagnosis ?? this.aiDiagnosis,
      isStale: isStale ?? this.isStale,
    );
  }
}
