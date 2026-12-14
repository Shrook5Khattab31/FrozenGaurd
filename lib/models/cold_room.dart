import 'dart:convert';

import 'package:flutter/material.dart';
import 'ml_alert.dart';

/// Intuitive 1-second health color coding:
/// - Green (80-100%): Healthy / Safe
/// - Amber (50-79%):  Early Warning (Act Soon)
/// - Red   (0-49%):   Critical (High Spoilage / Burnout Risk)
enum HealthLevel {
  healthy,
  warning,
  critical;

  static HealthLevel fromScoreAndSeverity(int score, String severity) {
    final sev = severity.toLowerCase();
    if (score < 50 || sev == 'critical') {
      return HealthLevel.critical;
    }
    if (score < 80 || sev == 'warning') {
      return HealthLevel.warning;
    }
    return HealthLevel.healthy;
  }
}

class SensorTelemetry {
  const SensorTelemetry({
    required this.tempC,
    required this.compressorAmps,
    required this.vibrationMms,
    required this.doorOpen,
  });

  final double tempC;
  final double compressorAmps;
  final double vibrationMms;
  final bool doorOpen;

  factory SensorTelemetry.fromJson(Map<String, dynamic> json) {
    return SensorTelemetry(
      tempC: (json['temp_c'] as num?)?.toDouble() ?? 0.0,
      compressorAmps: (json['compressor_amps'] as num?)?.toDouble() ?? 0.0,
      vibrationMms: (json['vibration_mms'] as num?)?.toDouble() ?? 0.0,
      doorOpen: json['door_open'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
    'temp_c': tempC,
    'compressor_amps': compressorAmps,
    'vibration_mms': vibrationMms,
    'door_open': doorOpen,
  };
}

/// Exact JSON prediction schema published per fridge IoT sensor (#FG-01, etc.)
/// by the external Python ML backend over `broker.hivemq.com:1883` (`warehouse/+/status`).
class FridgePrediction {
  const FridgePrediction({
    required this.unitId,
    required this.deviceId,
    required this.online,
    required this.healthScore,
    required this.severity,
    required this.faultType,
    required this.confidence,
    required this.stockAtRiskEgp,
    required this.wastedEgpMonthly,
    required this.timeToAction,
    required this.stockGuidance,
    required this.maintenanceGuidance,
    required this.telemetry,
    this.mlAlert,
  });

  final String unitId;
  final String deviceId;
  final bool online;
  final int healthScore;
  final String severity;
  final String faultType;
  final double confidence;
  final int stockAtRiskEgp;
  final int wastedEgpMonthly;
  final String timeToAction;
  final String stockGuidance;
  final String maintenanceGuidance;
  final SensorTelemetry telemetry;
  final MlAlert? mlAlert;

  bool get incompleteData => mlAlert?.incompleteData ?? false;

  FridgePrediction withMlAlert(MlAlert alert) => FridgePrediction(
    unitId: unitId,
    deviceId: deviceId,
    online: alert.online ?? online,
    healthScore: alert.incompleteData ? 0 : healthScore,
    severity: alert.incompleteData ? 'warning' : severity,
    faultType: alert.incompleteData ? 'Missing / Stale Data' : faultType,
    confidence: alert.codeScore ?? 0,
    stockAtRiskEgp: alert.stockAtRiskEgp ?? 0,
    wastedEgpMonthly: wastedEgpMonthly,
    timeToAction: alert.leadHours == null || alert.leadHours == 0
        ? timeToAction
        : '${alert.leadHours!.round()} hours',
    stockGuidance: alert.incompleteData
        ? 'Missing / Stale Data'
        : stockGuidance,
    maintenanceGuidance: alert.incompleteData
        ? 'Missing / Stale Data'
        : maintenanceGuidance,
    telemetry: alert.incompleteData
        ? const SensorTelemetry(
            tempC: 0,
            compressorAmps: 0,
            vibrationMms: 0,
            doorOpen: false,
          )
        : telemetry,
    mlAlert: alert,
  );

  factory FridgePrediction.fromMlAlert(MlAlert alert) {
    final normal =
        !alert.incompleteData &&
        (alert.predictedPart?.toLowerCase() == 'normal' ||
            alert.predictedCode?.toUpperCase() == 'NORMAL');
    final hasFault = !alert.incompleteData && !normal;
    return FridgePrediction(
      unitId: alert.machineId ?? 'missing',
      deviceId: alert.machineId ?? 'missing',
      online: alert.online ?? false,
      healthScore: alert.incompleteData
          ? 0
          : normal
          ? 96
          : 62,
      severity: alert.incompleteData
          ? 'warning'
          : normal
          ? 'healthy'
          : 'warning',
      faultType: alert.faultType ?? 'Missing / Stale Data',
      confidence: alert.codeScore ?? 0,
      stockAtRiskEgp: alert.stockAtRiskEgp ?? 0,
      wastedEgpMonthly: 0,
      timeToAction: (alert.leadHours ?? 0) > 0
          ? '${alert.leadHours!.round()} hours'
          : '',
      stockGuidance: alert.incompleteData
          ? 'Missing / Stale Data'
          : 'Protect frozen stock and check the unit temperature.',
      maintenanceGuidance: alert.incompleteData
          ? 'Missing / Stale Data'
          : hasFault
          ? 'Inspect ${alert.predictedPart ?? 'component'}: ${alert.faultType ?? ''}.'
          : 'No component inspection is indicated by this model output.',
      telemetry: const SensorTelemetry(
        tempC: 0,
        compressorAmps: 0,
        vibrationMms: 0,
        doorOpen: false,
      ),
      mlAlert: alert,
    );
  }

  /// True when open door is detected without a mechanical burnout fault
  /// (suppresses false mechanical/spoilage alarms).
  bool get isDoorOpenOnly =>
      telemetry.doorOpen &&
      (faultType.toLowerCase().contains('door') ||
          faultType.toLowerCase().contains('healthy') ||
          faultType.toLowerCase() == 'none');

  HealthLevel get level {
    if (isDoorOpenOnly) return HealthLevel.warning;
    return HealthLevel.fromScoreAndSeverity(healthScore, severity);
  }

  bool get isCritical => !isDoorOpenOnly && level == HealthLevel.critical;

  bool get isEarlyAlertActive =>
      !isDoorOpenOnly &&
      (level == HealthLevel.warning || level == HealthLevel.critical);

  bool get needsMaintenanceReset =>
      level != HealthLevel.healthy ||
      wastedEgpMonthly > 0 ||
      stockAtRiskEgp > 0 ||
      telemetry.doorOpen;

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

    final unitId = (json['unit_id'] as String?)?.trim() ?? 'fridge_01';
    final fallbackMaint = (json['recommended_action'] as String?)?.trim();

    return FridgePrediction(
      unitId: unitId,
      deviceId: (json['device_id'] as String?)?.trim() ?? 'FG-01',
      online: json['online'] as bool? ?? true,
      healthScore: ((json['health_score'] as num?)?.round() ?? 100).clamp(
        0,
        100,
      ),
      severity:
          (json['severity'] as String?)?.trim().toLowerCase() ?? 'healthy',
      faultType: (json['fault_type'] as String?)?.trim() ?? 'Healthy',
      confidence: ((json['confidence'] as num?)?.toDouble() ?? 1.0).clamp(
        0.0,
        1.0,
      ),
      stockAtRiskEgp: ((json['stock_at_risk_egp'] as num?)?.round() ?? 0).clamp(
        0,
        999999999,
      ),
      wastedEgpMonthly: ((json['wasted_egp_monthly'] as num?)?.round() ?? 0)
          .clamp(0, 99999999),
      timeToAction: (json['time_to_action'] as String?)?.trim() ?? '',
      stockGuidance:
          (json['stock_guidance'] as String?)?.trim() ??
          'Stock is stored within safe temperature range.',
      maintenanceGuidance:
          (json['maintenance_guidance'] as String?)?.trim() ??
          fallbackMaint ??
          'No maintenance needed.',
      telemetry: SensorTelemetry.fromJson(telemetryMap),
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
    'health_score': healthScore,
    'severity': severity,
    'fault_type': faultType,
    'confidence': confidence,
    'stock_at_risk_egp': stockAtRiskEgp,
    'wasted_egp_monthly': wastedEgpMonthly,
    'time_to_action': timeToAction,
    'stock_guidance': stockGuidance,
    'maintenance_guidance': maintenanceGuidance,
    'telemetry': telemetry.toJson(),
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
    required this.faultType,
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
  final String faultType;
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

/// Six one-tap demo classes that mirror the backend ML codes.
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
        return Icons.air_rounded;
      case DemoPreset.fanDegradation:
        return Icons.sensor_door_rounded;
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
              'Stock is safely frozen — keep normal loading routine.',
          maintenanceGuidance: 'Running smoothly — no maintenance required.',
          telemetry: const SensorTelemetry(
            tempC: -18.2,
            compressorAmps: 12.1,
            vibrationMms: 0.9,
            doorOpen: false,
          ),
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
        // Matches exact JSON schema from specification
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
          stockGuidance: 'Keep door sealed and prepare backup cold storage.',
          maintenanceGuidance:
              'Defrost and clean condenser coils before compressor overheats.',
          telemetry: const SensorTelemetry(
            tempC: -14.2,
            compressorAmps: 18.4,
            vibrationMms: 2.1,
            doorOpen: false,
          ),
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
          wastedEgpMonthly: 0,
          timeToAction: '48 hours',
          stockGuidance:
              'Protect frozen stock and monitor the room temperature.',
          maintenanceGuidance:
              'Inspect the compressor component and verify its subtype.',
          telemetry: const SensorTelemetry(
            tempC: -8.5,
            compressorAmps: 23.6,
            vibrationMms: 6.9,
            doorOpen: false,
          ),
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
          wastedEgpMonthly: 0,
          timeToAction: '72 hours',
          stockGuidance:
              'Keep doors shut tightly and prepare emergency stock transfer.',
          maintenanceGuidance:
              'Seal refrigerant pipe leak and recharge Freon immediately.',
          telemetry: const SensorTelemetry(
            tempC: -7.4,
            compressorAmps: 21.8,
            vibrationMms: 2.4,
            doorOpen: false,
          ),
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
        // Suppresses false mechanical burnout/spoilage alarm
        return FridgePrediction(
          unitId: unitId,
          deviceId: deviceId,
          online: true,
          healthScore: 62,
          severity: 'warning',
          faultType: 'Fan Degradation',
          confidence: 0.85,
          stockAtRiskEgp: 95000,
          wastedEgpMonthly: 0,
          timeToAction: '36 hours',
          stockGuidance: 'Protect frozen stock and monitor room temperature.',
          maintenanceGuidance: 'Inspect fan operation and airflow.',
          telemetry: const SensorTelemetry(
            tempC: -10.6,
            compressorAmps: 17.1,
            vibrationMms: 1.2,
            doorOpen: false,
          ),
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
          wastedEgpMonthly: 0,
          timeToAction: '24 hours',
          stockGuidance: 'Protect frozen stock and monitor room temperature.',
          maintenanceGuidance: 'Inspect the defrost system and its cycle.',
          telemetry: const SensorTelemetry(
            tempC: -14.2,
            compressorAmps: 18.4,
            vibrationMms: 1.1,
            doorOpen: false,
          ),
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
}) => MlAlert.fromJson({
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
      goodsEn: 'Frozen Peas & Corn',
      goodsAr: 'بازلاء وذرة مجمدة',
      icon: Icons.egg_alt_outlined,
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
            'Frozen peas and corn are stored within the target range.',
        maintenanceGuidance: 'Running smoothly — no maintenance required.',
        telemetry: SensorTelemetry(
          tempC: -18.1,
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
      goodsEn: 'Frozen Mango',
      goodsAr: 'مانجو مجمدة',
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
            'Protect frozen mango and monitor the storage temperature.',
        maintenanceGuidance: 'Inspect the fan and airflow.',
        telemetry: SensorTelemetry(
          tempC: -17.7,
          compressorAmps: 9.5,
          vibrationMms: 3.1,
          doorOpen: false,
        ),
      ),
    ),
    const FridgeUnit(
      unitId: 'fridge_04',
      titleEn: 'Fridge 04',
      titleAr: 'ثلاجة 04',
      goodsEn: 'Frozen Blueberries',
      goodsAr: 'توت أزرق مجمد',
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
        stockGuidance: 'Stock is safely frozen — ready as backup room.',
        maintenanceGuidance: 'Running smoothly — no maintenance required.',
        telemetry: SensorTelemetry(
          tempC: -18.4,
          compressorAmps: 11.2,
          vibrationMms: 0.9,
          doorOpen: false,
        ),
      ),
    ),
  ];
}
