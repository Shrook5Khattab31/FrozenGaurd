import 'dart:convert';

import 'package:flutter/material.dart';

import 'ml_alert.dart';

export 'ml_alert.dart' show PowerFactorSource;

/// Intuitive 1-second health color coding:
/// - Green (80-100%): Healthy / Safe
/// - Amber (50-79%):  Early Warning (Act Soon)
/// - Red   (0-49%):   Critical (High Spoilage / Burnout Risk)
enum HealthLevel {
  healthy,
  warning,
  critical;

  static HealthLevel fromScoreAndSeverity(int? score, String severity) {
    final sev = severity.toLowerCase();
    if (sev == 'critical' || (score != null && score < 50)) {
      return HealthLevel.critical;
    }
    if (score == null ||
        sev == 'warning' ||
        sev == 'unknown' ||
        score < 80) {
      return HealthLevel.warning;
    }
    return HealthLevel.healthy;
  }
}

/// Hardware telemetry snapshot for a cold-storage room.
///
/// Confirmed hardware design fields (all nullable when missing — never fall back
/// to `0` or healthy defaults):
/// - [ambientTempC] (`ambient_temp_c` — room temperature, included)
/// - [powerW] (`power_w` — active power in Watts, included)
/// - [powerFactor] (`power_factor` — power factor, included) + [powerFactorSource]
///   (`power_factor_source`: `measured` vs `estimated`)
/// - [fanRpm] (`fan_rpm` — optional in full AI design)
/// - [vibrationG] (`vibration_g` — optional in full AI design, kept nullable)
/// No pressure sensors are present in the hardware design.
class SensorTelemetry {
  const SensorTelemetry({
    double? ambientTempC,
    double? tempC,
    this.powerW,
    this.powerFactor,
    this.powerFactorSource,
    this.fanRpm,
    this.vibrationG,
    this.compressorAmps,
    this.vibrationMms,
    this.doorOpen,
  }) : ambientTempC = ambientTempC ?? tempC;

  const SensorTelemetry.unavailable()
      : ambientTempC = null,
        powerW = null,
        powerFactor = null,
        powerFactorSource = null,
        fanRpm = null,
        vibrationG = null,
        compressorAmps = null,
        vibrationMms = null,
        doorOpen = null;

  /// Room / cold-store temperature (`ambient_temp_c`).
  final double? ambientTempC;
  final double? powerW;
  final double? powerFactor;
  final PowerFactorSource? powerFactorSource;
  final double? fanRpm;
  final double? vibrationG;

  // Optional legacy MQTT fields preserved as nullable (never defaulted to 0).
  final double? compressorAmps;
  final double? vibrationMms;
  final bool? doorOpen;

  /// Backward-compatible nullable alias for room temperature.
  double? get tempC => ambientTempC;

  SensorTelemetry mergeWithAlert(MlAlert alert) {
    return SensorTelemetry(
      ambientTempC: alert.ambientTempC ?? ambientTempC,
      powerW: alert.powerW ?? powerW,
      powerFactor: alert.powerFactor ?? powerFactor,
      powerFactorSource: alert.powerFactorSource ?? powerFactorSource,
      fanRpm: alert.fanRpm ?? fanRpm,
      vibrationG: alert.vibrationG ?? vibrationG,
      compressorAmps: compressorAmps,
      vibrationMms: vibrationMms,
      doorOpen: doorOpen,
    );
  }

  factory SensorTelemetry.fromJson(Map<String, dynamic> json) {
    double? optNum(String key) {
      final v = json[key];
      if (v is num && v.isFinite) return v.toDouble();
      return null;
    }

    return SensorTelemetry(
      ambientTempC: optNum('ambient_temp_c') ?? optNum('temp_c'),
      powerW: optNum('power_w'),
      powerFactor: optNum('power_factor'),
      powerFactorSource: PowerFactorSource.tryFromWire(
        json['power_factor_source'],
      ),
      fanRpm: optNum('fan_rpm'),
      vibrationG: optNum('vibration_g'),
      compressorAmps: optNum('compressor_amps'),
      vibrationMms: optNum('vibration_mms'),
      doorOpen: json['door_open'] is bool ? json['door_open'] as bool : null,
    );
  }

  Map<String, dynamic> toJson() => {
        if (ambientTempC != null) 'ambient_temp_c': ambientTempC,
        if (ambientTempC != null) 'temp_c': ambientTempC,
        if (powerW != null) 'power_w': powerW,
        if (powerFactor != null) 'power_factor': powerFactor,
        if (powerFactorSource != null)
          'power_factor_source': powerFactorSource!.toWire(),
        if (fanRpm != null) 'fan_rpm': fanRpm,
        if (vibrationG != null) 'vibration_g': vibrationG,
        if (compressorAmps != null) 'compressor_amps': compressorAmps,
        if (vibrationMms != null) 'vibration_mms': vibrationMms,
        if (doorOpen != null) 'door_open': doorOpen,
      };

  /// Fixed 4-key map strictly for legacy `/users/{uid}/fridges/{id}` Firestore rules.
  Map<String, dynamic> toFirestoreLegacyMap({required double fallbackTempC}) => {
        'temp_c': ambientTempC ?? fallbackTempC,
        'compressor_amps': compressorAmps ?? 0.0,
        'vibration_mms': vibrationMms ?? 0.0,
        'door_open': doorOpen ?? false,
      };
}

/// Combined per-unit prediction & telemetry state.
///
/// Supports both Dual-Engine backend ML alerts ([MlAlert], 15-minute cadence)
/// and per-fridge MQTT status payloads (1-minute ESP32 telemetry cadence) with
/// strict null safety when fields are unavailable.
class FridgePrediction {
  const FridgePrediction({
    required this.unitId,
    required this.deviceId,
    required this.online,
    int? healthScore,
    required this.severity,
    this.faultType,
    double? confidence,
    this.stockAtRiskEgp = 0,
    this.wastedEgpMonthly = 0,
    this.timeToAction = '',
    this.stockGuidance = '',
    this.maintenanceGuidance = '',
    required this.telemetry,
    this.mlAlert,
    this.ruleObservations = const [],
  })  : rawHealthScore = healthScore,
        rawConfidence = confidence;

  final String unitId;
  final String deviceId;
  final bool online;
  final int? rawHealthScore;
  final String severity;
  final String? faultType;
  final double? rawConfidence;
  final int stockAtRiskEgp;
  final int wastedEgpMonthly;
  final String timeToAction;
  final String stockGuidance;
  final String maintenanceGuidance;
  final SensorTelemetry telemetry;
  final MlAlert? mlAlert;

  /// Optional backend Rule-Based Engine (R1–R10) observation codes active for this unit.
  final List<String> ruleObservations;

  /// Legacy numeric getter (`0` when unavailable/incomplete); UI checks [rawHealthScore].
  int get healthScore => rawHealthScore ?? 0;

  /// Legacy numeric getter (`0.0` when unavailable/incomplete); UI checks [rawConfidence].
  double get confidence => rawConfidence ?? 0.0;

  bool get incompleteData =>
      (mlAlert?.incompleteData ?? false) ||
      (mlAlert == null && rawHealthScore == null);

  FridgePrediction withMlAlert(MlAlert alert) => FridgePrediction(
        unitId: unitId,
        deviceId: deviceId,
        online: alert.online ?? online,
        healthScore: alert.incompleteData ? null : rawHealthScore,
        severity: alert.incompleteData ? 'warning' : severity,
        faultType: alert.incompleteData
            ? 'Missing / Stale Data'
            : (faultType ?? alert.faultType),
        confidence: alert.codeScore,
        stockAtRiskEgp: alert.stockAtRiskEgp ?? 0,
        wastedEgpMonthly: wastedEgpMonthly,
        timeToAction: alert.leadHours == null || alert.leadHours == 0
            ? timeToAction
            : '${alert.leadHours!.round()} hours',
        stockGuidance:
            alert.incompleteData ? 'Missing / Stale Data' : stockGuidance,
        maintenanceGuidance:
            alert.incompleteData ? 'Missing / Stale Data' : maintenanceGuidance,
        telemetry: alert.incompleteData
            ? const SensorTelemetry.unavailable()
            : telemetry.mergeWithAlert(alert),
        mlAlert: alert,
        ruleObservations: ruleObservations,
      );

  factory FridgePrediction.fromMlAlert(MlAlert alert) {
    final normal = alert.isNormalPrediction;
    final hasFault = !alert.incompleteData && !normal;
    return FridgePrediction(
      unitId: alert.machineId ?? 'missing',
      deviceId: alert.machineId ?? 'missing',
      online: alert.online ?? false,
      healthScore: alert.incompleteData
          ? null
          : normal
              ? 96
              : 62,
      severity: alert.incompleteData
          ? 'warning'
          : normal
              ? 'healthy'
              : 'warning',
      faultType: alert.incompleteData ? 'Missing / Stale Data' : alert.faultType,
      confidence: alert.codeScore,
      stockAtRiskEgp: alert.stockAtRiskEgp ?? 0,
      wastedEgpMonthly: 0,
      timeToAction: (alert.leadHours ?? 0) > 0
          ? '${alert.leadHours!.round()} hours'
          : '',
      stockGuidance: alert.incompleteData
          ? 'Missing / Stale Data'
          : 'Protect frozen produce stock and verify room temperature.',
      maintenanceGuidance: alert.incompleteData
          ? 'Missing / Stale Data'
          : hasFault
              ? 'Inspect ${alert.predictedPart ?? 'component'} for suspected ${alert.faultType ?? alert.predictedCode ?? 'anomaly'}.'
              : 'No suspected fault indicated by current model output.',
      telemetry: SensorTelemetry(
        ambientTempC: alert.ambientTempC,
        powerW: alert.powerW,
        powerFactor: alert.powerFactor,
        powerFactorSource: alert.powerFactorSource,
        fanRpm: alert.fanRpm,
        vibrationG: alert.vibrationG,
      ),
      mlAlert: alert,
    );
  }

  /// True when open door is detected without a mechanical burnout fault
  /// (suppresses false mechanical/spoilage alarms).
  bool get isDoorOpenOnly {
    if (telemetry.doorOpen != true) return false;
    final ft = (faultType ?? '').toLowerCase();
    return ft.isEmpty ||
        ft.contains('door') ||
        ft.contains('healthy') ||
        ft == 'none';
  }

  HealthLevel get level {
    if (incompleteData) return HealthLevel.warning;
    if (isDoorOpenOnly) return HealthLevel.warning;
    return HealthLevel.fromScoreAndSeverity(rawHealthScore, severity);
  }

  bool get isCritical =>
      !incompleteData && !isDoorOpenOnly && level == HealthLevel.critical;

  bool get isEarlyAlertActive =>
      !isDoorOpenOnly &&
      (level == HealthLevel.warning || level == HealthLevel.critical);

  bool get needsMaintenanceReset =>
      level != HealthLevel.healthy ||
      wastedEgpMonthly > 0 ||
      stockAtRiskEgp > 0 ||
      telemetry.doorOpen == true;

  factory FridgePrediction.fromJson(Map<String, dynamic> json) {
    if (json.keys.any(
      const {
        'machine_id',
        'predicted_part',
        'predicted_code',
        'part_score',
        'code_score',
        'lead_h',
        'sensor_note',
      }.contains,
    )) {
      return FridgePrediction.fromMlAlert(MlAlert.fromJson(json));
    }
    final rawTelemetry = json['telemetry'];
    final telemetryMap = rawTelemetry is Map<String, dynamic>
        ? rawTelemetry
        : rawTelemetry is Map
            ? Map<String, dynamic>.from(rawTelemetry)
            : <String, dynamic>{};

    // Merge top-level hardware keys if published directly on the root object.
    final mergedTelemetryMap = <String, dynamic>{
      for (final k in const [
        'ambient_temp_c',
        'power_w',
        'power_factor',
        'power_factor_source',
        'fan_rpm',
        'vibration_g',
      ])
        if (json.containsKey(k)) k: json[k],
      ...telemetryMap,
    };

    final unitId = (json['unit_id'] as String?)?.trim() ?? 'fridge_01';
    final fallbackMaint = (json['recommended_action'] as String?)?.trim();
    final rawScore = json['health_score'];
    final parsedScore = rawScore is num && rawScore.isFinite
        ? rawScore.round().clamp(0, 100)
        : null;
    final rawConf = json['confidence'];
    final parsedConf = rawConf is num && rawConf.isFinite
        ? rawConf.toDouble().clamp(0.0, 1.0)
        : null;
    final rawFault = json['fault_type'];
    final parsedFault = rawFault is String && rawFault.trim().isNotEmpty
        ? rawFault.trim()
        : null;
    final rawSeverity = json['severity'];
    final parsedSeverity = rawSeverity is String && rawSeverity.trim().isNotEmpty
        ? rawSeverity.trim().toLowerCase()
        : (parsedScore == null ? 'unknown' : 'warning');

    final rawRules = json['rule_observations'];
    final parsedRules = rawRules is List
        ? rawRules.map((e) => e.toString()).toList()
        : const <String>[];

    return FridgePrediction(
      unitId: unitId,
      deviceId: (json['device_id'] as String?)?.trim() ?? 'FG-01',
      online: json['online'] as bool? ?? true,
      healthScore: parsedScore,
      severity: parsedSeverity,
      faultType: parsedFault,
      confidence: parsedConf,
      stockAtRiskEgp: ((json['stock_at_risk_egp'] as num?)?.round() ?? 0).clamp(
        0,
        999999999,
      ),
      wastedEgpMonthly:
          ((json['wasted_egp_monthly'] as num?)?.round() ?? 0).clamp(
        0,
        99999999,
      ),
      timeToAction: (json['time_to_action'] as String?)?.trim() ?? '',
      stockGuidance: (json['stock_guidance'] as String?)?.trim() ?? '',
      maintenanceGuidance:
          (json['maintenance_guidance'] as String?)?.trim() ??
              fallbackMaint ??
              '',
      telemetry: SensorTelemetry.fromJson(mergedTelemetryMap),
      ruleObservations: parsedRules,
    );
  }

  static FridgePrediction fromJsonString(String rawJson) {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map) {
      throw const FormatException('Expected JSON object payload.');
    }
    return FridgePrediction.fromJson(Map<String, dynamic>.from(decoded));
  }

  Map<String, dynamic> toJson() => {
        'unit_id': unitId,
        'device_id': deviceId,
        'online': online,
        if (rawHealthScore != null) 'health_score': rawHealthScore,
        'severity': severity,
        if (faultType != null) 'fault_type': faultType,
        if (rawConfidence != null) 'confidence': rawConfidence,
        'stock_at_risk_egp': stockAtRiskEgp,
        'wasted_egp_monthly': wastedEgpMonthly,
        'time_to_action': timeToAction,
        'stock_guidance': stockGuidance,
        'maintenance_guidance': maintenanceGuidance,
        'telemetry': telemetry.toJson(),
        if (ruleObservations.isNotEmpty) 'rule_observations': ruleObservations,
        if (mlAlert != null) ...mlAlert!.toJson(),
      };
}

class MaintenanceResetReceipt {
  const MaintenanceResetReceipt({
    required this.protectedStockEgp,
    required this.savedMonthlyEgp,
  });

  final int protectedStockEgp;
  final int savedMonthlyEgp;
}

class FridgeUnit {
  const FridgeUnit({
    required this.unitId,
    required this.titleEn,
    required this.titleAr,
    required this.goodsEn,
    required this.goodsAr,
    required this.icon,
    required this.nominalTempC,
    required this.nominalAmps,
    required this.isPrimaryLiveUnit,
    required this.prediction,
    this.lastResetReceipt,
  });

  final String unitId;
  final String titleEn;
  final String titleAr;
  final String goodsEn;
  final String goodsAr;
  final IconData icon;
  final double nominalTempC;
  final double nominalAmps;
  final bool isPrimaryLiveUnit;
  final FridgePrediction prediction;
  final MaintenanceResetReceipt? lastResetReceipt;

  FridgeUnit copyWith({
    FridgePrediction? prediction,
    MaintenanceResetReceipt? lastResetReceipt,
    bool clearReceipt = false,
  }) {
    return FridgeUnit(
      unitId: unitId,
      titleEn: titleEn,
      titleAr: titleAr,
      goodsEn: goodsEn,
      goodsAr: goodsAr,
      icon: icon,
      nominalTempC: nominalTempC,
      nominalAmps: nominalAmps,
      isPrimaryLiveUnit: isPrimaryLiveUnit,
      prediction: prediction ?? this.prediction,
      lastResetReceipt: clearReceipt
          ? null
          : (lastResetReceipt ?? this.lastResetReceipt),
    );
  }
}

enum AlertKind { critical, warning, doorInfo }

class EarlyAlertItem {
  const EarlyAlertItem({
    required this.id,
    required this.unitId,
    required this.deviceId,
    required this.fridgeTitleEn,
    required this.fridgeTitleAr,
    this.faultType,
    required this.timeToAction,
    required this.stockAtRiskEgp,
    required this.kind,
    required this.timestamp,
    this.isRead = false,
  });

  final String id;
  final String unitId;
  final String deviceId;
  final String fridgeTitleEn;
  final String fridgeTitleAr;
  final String? faultType;
  final String timeToAction;
  final int stockAtRiskEgp;
  final AlertKind kind;
  final DateTime timestamp;
  final bool isRead;

  EarlyAlertItem copyWith({bool? isRead}) {
    return EarlyAlertItem(
      id: id,
      unitId: unitId,
      deviceId: deviceId,
      fridgeTitleEn: fridgeTitleEn,
      fridgeTitleAr: fridgeTitleAr,
      faultType: faultType,
      timeToAction: timeToAction,
      stockAtRiskEgp: stockAtRiskEgp,
      kind: kind,
      timestamp: timestamp,
      isRead: isRead ?? this.isRead,
    );
  }
}

/// Six one-tap offline Demo Mode presets mirroring the Dual-Engine backend:
/// XGBoost Stage 1 + Stage 2 (5 suspected fault classes + NORMAL) paired with
/// complementary Rule-Based Engine (R1–R10) observations on frozen fruits & vegetables storage.
enum DemoPreset {
  healthy,
  condenserFouling,
  compressorDegradation,
  compressorWear,
  fanDegradation,
  defrostFailure;

  static const coilIcing = condenserFouling;
  static const motorOverheating = compressorDegradation;
  static const gasLeak = compressorWear;
  static const doorOpen = fanDegradation;

  IconData get icon {
    switch (this) {
      case DemoPreset.healthy:
        return Icons.check_circle_rounded;
      case DemoPreset.condenserFouling:
        return Icons.ac_unit_rounded;
      case DemoPreset.compressorDegradation:
        return Icons.local_fire_department_rounded;
      case DemoPreset.compressorWear:
        return Icons.vibration_rounded;
      case DemoPreset.fanDegradation:
        return Icons.air_rounded;
      case DemoPreset.defrostFailure:
        return Icons.device_thermostat_rounded;
    }
  }

  FridgePrediction buildPrediction({
    String unitId = 'fridge_01',
    String deviceId = 'FG-01',
  }) {
    final machineId = unitId.startsWith('fridge_')
        ? 'test_${unitId.substring('fridge_'.length)}'
        : deviceId;
    switch (this) {
      case DemoPreset.healthy:
        return FridgePrediction(
          unitId: unitId,
          deviceId: deviceId,
          online: true,
          healthScore: 96,
          severity: 'healthy',
          faultType: 'Healthy',
          confidence: 0.98,
          stockAtRiskEgp: 0,
          wastedEgpMonthly: 0,
          timeToAction: '',
          stockGuidance:
              'Frozen fruits and vegetables are safely at -18°C — keep normal loading routine.',
          maintenanceGuidance:
              'Within 14-day healthy baseline — no inspection required.',
          telemetry: const SensorTelemetry(
            ambientTempC: -18.2,
            powerW: 2190.0,
            powerFactor: 0.85,
            powerFactorSource: PowerFactorSource.measured,
            fanRpm: 1420.0,
            vibrationG: 0.22,
            compressorAmps: 12.1,
            vibrationMms: 0.9,
            doorOpen: false,
          ),
          ruleObservations: const [],
          mlAlert: _demoMlAlert(
            machineId,
            'Normal',
            'NORMAL',
            'Normal',
            .98,
            .98,
            0,
            0,
          ),
        );

      case DemoPreset.condenserFouling:
        return FridgePrediction(
          unitId: unitId,
          deviceId: deviceId,
          online: true,
          healthScore: 62,
          severity: 'warning',
          faultType: 'Condenser Coil Icing',
          confidence: 0.91,
          stockAtRiskEgp: 180000,
          wastedEgpMonthly: 3200,
          timeToAction: '4 hours',
          stockGuidance:
              'Keep cold-room doors sealed to protect frozen strawberries and prepare backup storage.',
          maintenanceGuidance:
              'Inspect condenser coils for suspected fouling or airflow blockage.',
          telemetry: const SensorTelemetry(
            ambientTempC: -14.2,
            powerW: 2390.0,
            powerFactor: 0.83,
            powerFactorSource: PowerFactorSource.measured,
            fanRpm: 1380.0,
            vibrationG: 0.34,
            compressorAmps: 18.4,
            vibrationMms: 2.1,
            doorOpen: false,
          ),
          ruleObservations: const ['R2'],
          mlAlert: _demoMlAlert(
            machineId,
            'Condenser',
            'COND_DIRT',
            'Condenser Fouling',
            .86,
            .82,
            36,
            180000,
          ),
        );

      case DemoPreset.compressorDegradation:
        return FridgePrediction(
          unitId: unitId,
          deviceId: deviceId,
          online: true,
          healthScore: 26,
          severity: 'critical',
          faultType: 'Motor Overheating',
          confidence: 0.93,
          stockAtRiskEgp: 180000,
          wastedEgpMonthly: 4100,
          timeToAction: '48 hours',
          stockGuidance:
              'Protect frozen produce pallets and prepare transfer to backup cold room.',
          maintenanceGuidance:
              'Inspect compressor performance and verify suspected degradation subtype on site.',
          // Optional vibration_g is intentionally null here to demonstrate strict missing-sensor handling.
          telemetry: const SensorTelemetry(
            ambientTempC: -12.5,
            powerW: 2510.0,
            powerFactor: 0.78,
            powerFactorSource: PowerFactorSource.estimated,
            fanRpm: null,
            vibrationG: null,
            compressorAmps: 23.6,
            vibrationMms: null,
            doorOpen: false,
          ),
          ruleObservations: const ['R6'],
          mlAlert: _demoMlAlert(
            machineId,
            'Compressor',
            'COMP_DEGRAD',
            'Compressor degradation',
            .823,
            .778,
            48,
            180000,
            sensorNote:
                'Vibration unavailable. Check wear before accepting the subtype.',
          ),
        );

      case DemoPreset.compressorWear:
        return FridgePrediction(
          unitId: unitId,
          deviceId: deviceId,
          online: true,
          healthScore: 31,
          severity: 'critical',
          faultType: 'Compressor Wear',
          confidence: 0.95,
          stockAtRiskEgp: 120000,
          wastedEgpMonthly: 2900,
          timeToAction: '72 hours',
          stockGuidance:
              'Keep cold-room doors shut tightly and stage frozen vegetables for backup transfer.',
          maintenanceGuidance:
              'Schedule technician inspection for suspected mechanical compressor wear.',
          telemetry: const SensorTelemetry(
            ambientTempC: -13.4,
            powerW: 2440.0,
            powerFactor: 0.79,
            powerFactorSource: PowerFactorSource.measured,
            fanRpm: 1400.0,
            vibrationG: 1.12,
            compressorAmps: 21.8,
            vibrationMms: 4.8,
            doorOpen: false,
          ),
          ruleObservations: const ['R6', 'R10'],
          mlAlert: _demoMlAlert(
            machineId,
            'Compressor',
            'COMP_WEAR',
            'Compressor wear',
            .81,
            .77,
            72,
            120000,
          ),
        );

      case DemoPreset.fanDegradation:
        return FridgePrediction(
          unitId: unitId,
          deviceId: deviceId,
          online: true,
          healthScore: 62,
          severity: 'warning',
          faultType: 'Fan Degradation',
          confidence: 0.85,
          stockAtRiskEgp: 95000,
          wastedEgpMonthly: 1400,
          timeToAction: '36 hours',
          stockGuidance:
              'Keep frozen produce cartons clear of evaporator airflow vents.',
          maintenanceGuidance:
              'Inspect fan blades, motor speed, and airflow path (suspected fan degradation).',
          telemetry: const SensorTelemetry(
            ambientTempC: -15.6,
            powerW: 2310.0,
            powerFactor: 0.84,
            powerFactorSource: PowerFactorSource.estimated,
            fanRpm: 740.0,
            vibrationG: 0.41,
            compressorAmps: 17.1,
            vibrationMms: 1.4,
            doorOpen: false,
          ),
          ruleObservations: const ['R5', 'R10'],
          mlAlert: _demoMlAlert(
            machineId,
            'Fan',
            'FAN_DEGRAD',
            'Fan degradation',
            .85,
            .8,
            36,
            95000,
          ),
        );

      case DemoPreset.defrostFailure:
        return FridgePrediction(
          unitId: unitId,
          deviceId: deviceId,
          online: true,
          healthScore: 62,
          severity: 'warning',
          faultType: 'Defrost Failure',
          confidence: .79,
          stockAtRiskEgp: 150000,
          wastedEgpMonthly: 2400,
          timeToAction: '24 hours',
          stockGuidance:
              'Keep doors closed to limit frost buildup around frozen fruit pallets.',
          maintenanceGuidance:
              'Inspect defrost heater timer, termination sensor, and drain line (suspected defrost anomaly).',
          telemetry: const SensorTelemetry(
            ambientTempC: -14.2,
            powerW: 2245.0,
            powerFactor: 0.85,
            powerFactorSource: PowerFactorSource.measured,
            fanRpm: 1360.0,
            vibrationG: 0.28,
            compressorAmps: 18.4,
            vibrationMms: 1.1,
            doorOpen: false,
          ),
          ruleObservations: const ['R4'],
          mlAlert: _demoMlAlert(
            machineId,
            'Defrost system',
            'DEFROST_FAIL',
            'Defrost failure',
            .88,
            .79,
            24,
            150000,
          ),
        );
    }
  }
}

MlAlert _demoMlAlert(
  String machineId,
  String part,
  String code,
  String faultType,
  double partScore,
  double codeScore,
  double leadHours,
  int stockAtRiskEgp, {
  String sensorNote = '',
}) =>
    MlAlert.fromJson({
      'machine_id': machineId,
      'timestamp': '2025-03-27 02:45:00',
      'predicted_part': part,
      'predicted_code': code,
      'part_score': partScore,
      'code_score': codeScore,
      'fault_type': faultType,
      'lead_h': leadHours,
      'sensor_note': sensorNote,
      'stock_at_risk_egp': stockAtRiskEgp,
      'online': true,
    });

/// Frozen fruits & vegetables cold-storage warehouse fleet (مخازن وثلاجات الخضار والفواكه المجمدة).
List<FridgeUnit> buildInitialFridges() {
  return [
    FridgeUnit(
      unitId: 'fridge_01',
      titleEn: 'Fridge 01',
      titleAr: 'ثلاجة 01',
      goodsEn: 'Frozen Strawberries',
      goodsAr: 'فراولة مجمدة',
      icon: Icons.ac_unit_rounded,
      nominalTempC: -18.0,
      nominalAmps: 12.2,
      isPrimaryLiveUnit: true,
      prediction: DemoPreset.condenserFouling.buildPrediction(
        deviceId: 'FG-01',
      ),
    ),
    const FridgeUnit(
      unitId: 'fridge_02',
      titleEn: 'Fridge 02',
      titleAr: 'ثلاجة 02',
      goodsEn: 'Frozen Peas & Sweet Corn',
      goodsAr: 'بازلاء وذرة حلوة مجمدة',
      icon: Icons.eco_outlined,
      nominalTempC: -18.0,
      nominalAmps: 8.4,
      isPrimaryLiveUnit: false,
      prediction: FridgePrediction(
        unitId: 'fridge_02',
        deviceId: 'FG-02',
        online: true,
        healthScore: 95,
        severity: 'healthy',
        faultType: 'Healthy',
        confidence: 0.98,
        stockAtRiskEgp: 0,
        wastedEgpMonthly: 0,
        timeToAction: '',
        stockGuidance:
            'Frozen peas and sweet corn are stored within the -18°C target range.',
        maintenanceGuidance:
            'Within 14-day healthy baseline — no maintenance required.',
        telemetry: SensorTelemetry(
          ambientTempC: -18.1,
          powerW: 1840.0,
          powerFactor: 0.86,
          powerFactorSource: PowerFactorSource.measured,
          fanRpm: 1440.0,
          vibrationG: 0.19,
          compressorAmps: 8.3,
          vibrationMms: 0.8,
          doorOpen: false,
        ),
      ),
    ),
    const FridgeUnit(
      unitId: 'fridge_03',
      titleEn: 'Fridge 03',
      titleAr: 'ثلاجة 03',
      goodsEn: 'Frozen Mango & Guava',
      goodsAr: 'مانجو وجوافة مجمدة',
      icon: Icons.spa_outlined,
      nominalTempC: -18.0,
      nominalAmps: 7.2,
      isPrimaryLiveUnit: false,
      prediction: FridgePrediction(
        unitId: 'fridge_03',
        deviceId: 'FG-03',
        online: true,
        healthScore: 68,
        severity: 'warning',
        faultType: 'Fan Airflow Drop',
        confidence: 0.89,
        stockAtRiskEgp: 95000,
        wastedEgpMonthly: 1400,
        timeToAction: '6 hours',
        stockGuidance:
            'Protect frozen mango & guava pallets and monitor room temperature.',
        maintenanceGuidance:
            'Inspect evaporator fan airflow (suspected fan degradation).',
        telemetry: SensorTelemetry(
          ambientTempC: -17.7,
          powerW: 2050.0,
          powerFactor: 0.82,
          powerFactorSource: PowerFactorSource.estimated,
          fanRpm: 760.0,
          vibrationG: null,
          compressorAmps: 9.5,
          vibrationMms: 3.1,
          doorOpen: false,
        ),
        ruleObservations: ['R5', 'R10'],
      ),
    ),
    const FridgeUnit(
      unitId: 'fridge_04',
      titleEn: 'Fridge 04',
      titleAr: 'ثلاجة 04',
      goodsEn: 'Frozen Okra & Spinach',
      goodsAr: 'بامية وسبانخ مجمدة',
      icon: Icons.kitchen_rounded,
      nominalTempC: -18.0,
      nominalAmps: 11.4,
      isPrimaryLiveUnit: false,
      prediction: FridgePrediction(
        unitId: 'fridge_04',
        deviceId: 'FG-04',
        online: true,
        healthScore: 93,
        severity: 'healthy',
        faultType: 'Healthy',
        confidence: 0.97,
        stockAtRiskEgp: 0,
        wastedEgpMonthly: 0,
        timeToAction: '',
        stockGuidance:
            'Frozen okra and spinach are safely frozen — ready as backup cold room.',
        maintenanceGuidance:
            'Within 14-day healthy baseline — no maintenance required.',
        telemetry: SensorTelemetry(
          ambientTempC: -18.4,
          powerW: 2110.0,
          powerFactor: 0.85,
          powerFactorSource: PowerFactorSource.measured,
          fanRpm: null,
          vibrationG: null,
          compressorAmps: 11.2,
          vibrationMms: 0.9,
          doorOpen: false,
        ),
      ),
    ),
  ];
}
