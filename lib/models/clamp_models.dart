import 'dart:convert';

enum UnitHealthState {
  learning,
  normal,
  watch,
  actNow;

  static UnitHealthState fromWire(String? raw) {
    switch (raw) {
      case 'learning':
        return UnitHealthState.learning;
      case 'watch':
        return UnitHealthState.watch;
      case 'actNow':
        return UnitHealthState.actNow;
      default:
        return UnitHealthState.normal;
    }
  }
}

enum MeteredLoadScope {
  wholeFeed,
  compressorOnly;

  static MeteredLoadScope fromWire(String? raw) =>
      raw == 'compressorOnly'
          ? MeteredLoadScope.compressorOnly
          : MeteredLoadScope.wholeFeed;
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
  sourcedRefrigerantLimit,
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
  r9('R9');

  const RuleId(this.code);
  final String code;

  static RuleId fromCode(String raw) {
    return RuleId.values.firstWhere(
      (r) => r.code.toUpperCase() == raw.toUpperCase(),
      orElse: () => RuleId.r9,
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

/// Raw reading from a single current clamp (+ optional room/ambient sensors).
class ClampSample {
  const ClampSample({
    required this.timestampMs,
    required this.powerW,
    this.powerFactor,
    this.peakInrushW,
    this.ambientTempC,
    this.roomTempC,
    this.coolingDemanded,
    this.dischargeTempC,
    this.superheatF,
  });

  final int timestampMs;
  final double powerW;
  final double? powerFactor;
  final double? peakInrushW;
  final double? ambientTempC;
  final double? roomTempC;
  final bool? coolingDemanded;
  final double? dischargeTempC;
  final double? superheatF;

  DateTime get timestamp =>
      DateTime.fromMillisecondsSinceEpoch(timestampMs);

  Map<String, dynamic> toJson() => {
        'ts': timestampMs,
        'p': powerW,
        if (powerFactor != null) 'pf': powerFactor,
        if (peakInrushW != null) 'pk': peakInrushW,
        if (ambientTempC != null) 'amb': ambientTempC,
        if (roomTempC != null) 'rm': roomTempC,
        if (coolingDemanded != null) 'dem': coolingDemanded,
        if (dischargeTempC != null) 'dis': dischargeTempC,
        if (superheatF != null) 'sh': superheatF,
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

    return ClampSample(
      timestampMs: ts,
      powerW: ((json['p'] ?? json['power_w'] ?? 0) as num).toDouble(),
      powerFactor: ((json['pf'] ?? json['power_factor']) as num?)?.toDouble(),
      peakInrushW: ((json['pk'] ?? json['peak_inrush_w']) as num?)?.toDouble(),
      ambientTempC:
          ((json['amb'] ?? json['ambient_temp_c']) as num?)?.toDouble(),
      roomTempC: ((json['rm'] ?? json['room_temp_c']) as num?)?.toDouble(),
      coolingDemanded:
          (json['dem'] ?? json['cooling_demanded']) as bool?,
      dischargeTempC:
          ((json['dis'] ?? json['discharge_temp_c']) as num?)?.toDouble(),
      superheatF: ((json['sh'] ?? json['superheat_f']) as num?)?.toDouble(),
    );
  }
}

/// Per-unit hardware & rule threshold configuration separating sourced limits
/// from user-editable indicative/unvalidated rules of thumb.
class UnitClampConfig {
  const UnitClampConfig({
    required this.unitId,
    required this.nameEn,
    required this.nameAr,
    this.hasPowerFactor = true,
    this.samplingIntervalSec = 10,
    this.meteredLoads = MeteredLoadScope.wholeFeed,
    this.hasRoomTempSensor = true,
    this.hasAmbientTempSensor = true,
    this.hasRefrigerantTempSensors = false,
    this.isScrollCompressor = false,
    this.motorVendorPreset = MotorVendorPreset.bitzer,
    // Sourced defaults (BITZER: 6-10 DOL starts/h, abs max 6-20, min run 2-5 min;
    // Copeland: 12 starts/h, 10 s min off; Storage anchor: -18 C)
    this.maxStartsPerHour = 8,
    this.absMaxStartsPerHour = 15,
    this.minRunMinutes = 3.0,
    this.minOffSeconds = 10,
    this.storageAnchorC = -18.0,
    this.maxDischargeTempC = 121.0,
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
    this.standbyCutoffWatts = 80.0,
    this.compressorOnThresholdWatts = 450.0,
    this.staleMinutes = 15,
    this.minBaselineDays = 3,
  });

  final String unitId;
  final String nameEn;
  final String nameAr;
  final bool hasPowerFactor;
  final int samplingIntervalSec;
  final MeteredLoadScope meteredLoads;
  final bool hasRoomTempSensor;
  final bool hasAmbientTempSensor;
  final bool hasRefrigerantTempSensors;
  final bool isScrollCompressor;
  final MotorVendorPreset motorVendorPreset;

  // Sourced limits
  final int maxStartsPerHour;
  final int absMaxStartsPerHour;
  final double minRunMinutes;
  final int minOffSeconds;
  final double storageAnchorC;
  final double maxDischargeTempC;

  double get minSuperheatF => isScrollCompressor ? 10.0 : 15.0;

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
  final double standbyCutoffWatts;
  final double compressorOnThresholdWatts;
  final int staleMinutes;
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
    int? samplingIntervalSec,
    MeteredLoadScope? meteredLoads,
    bool? hasRoomTempSensor,
    bool? hasAmbientTempSensor,
    bool? hasRefrigerantTempSensors,
    bool? isScrollCompressor,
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
      samplingIntervalSec: samplingIntervalSec ?? this.samplingIntervalSec,
      meteredLoads: meteredLoads ?? this.meteredLoads,
      hasRoomTempSensor: hasRoomTempSensor ?? this.hasRoomTempSensor,
      hasAmbientTempSensor: hasAmbientTempSensor ?? this.hasAmbientTempSensor,
      hasRefrigerantTempSensors:
          hasRefrigerantTempSensors ?? this.hasRefrigerantTempSensors,
      isScrollCompressor: isScrollCompressor ?? this.isScrollCompressor,
      motorVendorPreset: motorVendorPreset ?? this.motorVendorPreset,
      maxStartsPerHour: maxStartsPerHour ?? this.maxStartsPerHour,
      absMaxStartsPerHour: absMaxStartsPerHour ?? this.absMaxStartsPerHour,
      minRunMinutes: minRunMinutes ?? this.minRunMinutes,
      minOffSeconds: minOffSeconds ?? this.minOffSeconds,
      storageAnchorC: storageAnchorC ?? this.storageAnchorC,
      maxDischargeTempC: maxDischargeTempC,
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
        'samplingIntervalSec': samplingIntervalSec,
        'meteredLoads': meteredLoads.name,
        'hasRoomTempSensor': hasRoomTempSensor,
        'hasAmbientTempSensor': hasAmbientTempSensor,
        'hasRefrigerantTempSensors': hasRefrigerantTempSensors,
        'isScrollCompressor': isScrollCompressor,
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
      nameEn: json['nameEn'] as String? ?? 'Frozen Store 01',
      nameAr: json['nameAr'] as String? ?? 'غرفة تجميد 01',
      hasPowerFactor: json['hasPowerFactor'] as bool? ?? true,
      samplingIntervalSec:
          (json['samplingIntervalSec'] as num?)?.toInt() ?? 10,
      meteredLoads:
          MeteredLoadScope.fromWire(json['meteredLoads'] as String?),
      hasRoomTempSensor: json['hasRoomTempSensor'] as bool? ?? true,
      hasAmbientTempSensor: json['hasAmbientTempSensor'] as bool? ?? true,
      hasRefrigerantTempSensors:
          json['hasRefrigerantTempSensors'] as bool? ?? false,
      isScrollCompressor: json['isScrollCompressor'] as bool? ?? false,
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
      minBaselineDays: (json['minBaselineDays'] as num?)?.toInt() ?? 3,
    );
  }
}

/// Learned reference baseline for a cold-store unit.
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
    this.inrushRatio,
    required this.inrushMeasurable,
    this.currentRoomTempC,
    this.currentAmbientTempC,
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
  final double? inrushRatio;
  final bool inrushMeasurable;
  final double? currentRoomTempC;
  final double? currentAmbientTempC;
  final bool roomTempStable;

  final ClampBaseline baseline;
  final List<DefrostSlotSummary> defrostStrip;
  final List<TrendPoint> trendPoints;

  double get powerDeltaFromBaselinePct {
    if (baseline.steadyPowerW <= 0) return 0;
    return ((steadyPowerAmbientNormW - baseline.steadyPowerW) /
            baseline.steadyPowerW) *
        100.0;
  }

  double get dutyDeltaFromBaselinePct {
    if (baseline.dutyCycleFraction <= 0) return 0;
    return ((dutyCycle24h - baseline.dutyCycleFraction) /
            baseline.dutyCycleFraction) *
        100.0;
  }

  double get runTimeDeltaFromBaselinePct {
    if (baseline.meanRunMinutes <= 0) return 0;
    return ((meanRunMinutes - baseline.meanRunMinutes) /
            baseline.meanRunMinutes) *
        100.0;
  }

  double get pullDownDeltaFromBaselinePct {
    if (baseline.pullDownMinutes <= 0) return 0;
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
        'inrushRatio': inrushRatio,
        'inrushMeasurable': inrushMeasurable,
        'currentRoomTempC': currentRoomTempC,
        'currentAmbientTempC': currentAmbientTempC,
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
      inrushRatio: (json['inrushRatio'] as num?)?.toDouble(),
      inrushMeasurable: json['inrushMeasurable'] as bool? ?? false,
      currentRoomTempC: (json['currentRoomTempC'] as num?)?.toDouble(),
      currentAmbientTempC: (json['currentAmbientTempC'] as num?)?.toDouble(),
      roomTempStable: json['roomTempStable'] as bool? ?? true,
      baseline: ClampBaseline.fromJson(
        Map<String, dynamic>.from(json['baseline'] as Map? ?? {}),
      ),
      defrostStrip: (json['defrostStrip'] as List<dynamic>? ?? [])
          .map((e) => DefrostSlotSummary.fromJson(Map<String, dynamic>.from(e as Map)))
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
      unitName: json['unitName'] as String? ?? 'Frozen Store 01',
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

/// Combined state snapshot for a monitored cold-store unit.
class MonitoredStoreUnit {
  const MonitoredStoreUnit({
    required this.config,
    required this.healthState,
    this.features,
    this.detections = const [],
    this.isStale = false,
  });

  final UnitClampConfig config;
  final UnitHealthState healthState;
  final ExtractedClampFeatures? features;
  final List<RuleDetection> detections;
  final bool isStale;

  List<RuleDetection> get activeDetections =>
      detections.where((d) => d.isActiveForDashboard).toList();

  MonitoredStoreUnit copyWith({
    UnitClampConfig? config,
    UnitHealthState? healthState,
    ExtractedClampFeatures? features,
    List<RuleDetection>? detections,
    bool? isStale,
  }) {
    return MonitoredStoreUnit(
      config: config ?? this.config,
      healthState: healthState ?? this.healthState,
      features: features ?? this.features,
      detections: detections ?? this.detections,
      isStale: isStale ?? this.isStale,
    );
  }
}
