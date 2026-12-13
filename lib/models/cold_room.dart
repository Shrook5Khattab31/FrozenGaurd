import 'dart:convert';

import 'package:flutter/material.dart';

/// Intuitive 1-second health color coding:
/// - Green (80-100%): Healthy / Safe
/// - Amber (50-79%):  Needs Attention Soon
/// - Red   (0-49%):   Urgent Action Needed
enum HealthLevel {
  healthy,
  warning,
  critical;

  static HealthLevel fromScoreAndSeverity(int score, String severity) {
    if (score < 50 || severity.toLowerCase() == 'critical') {
      return HealthLevel.critical;
    }
    if (score < 80 || severity.toLowerCase() == 'warning') {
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

/// Exact JSON prediction schema published by the external Python ML service
/// over `broker.hivemq.com:1883` (`warehouse/+/status`).
class ColdRoomPrediction {
  const ColdRoomPrediction({
    required this.unitId,
    required this.healthScore,
    required this.severity,
    required this.faultType,
    required this.confidence,
    required this.wastedEgpMonthly,
    required this.stockAtRiskEgp,
    required this.timeToAction,
    required this.recommendedAction,
    required this.telemetry,
  });

  final String unitId;
  final int healthScore;
  final String severity;
  final String faultType;
  final double confidence;
  final int wastedEgpMonthly;
  final int stockAtRiskEgp;
  final String timeToAction;
  final String recommendedAction;
  final SensorTelemetry telemetry;

  HealthLevel get level =>
      HealthLevel.fromScoreAndSeverity(healthScore, severity);

  bool get isCritical => level == HealthLevel.critical;

  bool get isDoorOpenNotice =>
      telemetry.doorOpen ||
      faultType.toLowerCase().contains('door');

  bool get hasIssue =>
      level != HealthLevel.healthy ||
      wastedEgpMonthly > 0 ||
      isDoorOpenNotice;

  factory ColdRoomPrediction.fromJson(Map<String, dynamic> json) {
    final rawTelemetry = json['telemetry'];
    final telemetryMap = rawTelemetry is Map<String, dynamic>
        ? rawTelemetry
        : rawTelemetry is Map
            ? Map<String, dynamic>.from(rawTelemetry)
            : <String, dynamic>{};

    return ColdRoomPrediction(
      unitId: (json['unit_id'] as String?)?.trim() ?? 'cold_room_01',
      healthScore:
          ((json['health_score'] as num?)?.round() ?? 100).clamp(0, 100),
      severity: (json['severity'] as String?)?.trim().toLowerCase() ?? 'healthy',
      faultType: (json['fault_type'] as String?)?.trim() ?? 'Healthy',
      confidence:
          ((json['confidence'] as num?)?.toDouble() ?? 1.0).clamp(0.0, 1.0),
      wastedEgpMonthly:
          ((json['wasted_egp_monthly'] as num?)?.round() ?? 0).clamp(0, 99999999),
      stockAtRiskEgp:
          ((json['stock_at_risk_egp'] as num?)?.round() ?? 0).clamp(0, 999999999),
      timeToAction: (json['time_to_action'] as String?)?.trim() ?? '',
      recommendedAction:
          (json['recommended_action'] as String?)?.trim() ?? 'No action needed',
      telemetry: SensorTelemetry.fromJson(telemetryMap),
    );
  }

  static ColdRoomPrediction fromJsonString(String rawJson) {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map) {
      throw const FormatException('Expected JSON object payload.');
    }
    return ColdRoomPrediction.fromJson(Map<String, dynamic>.from(decoded));
  }

  Map<String, dynamic> toJson() => {
        'unit_id': unitId,
        'health_score': healthScore,
        'severity': severity,
        'fault_type': faultType,
        'confidence': confidence,
        'wasted_egp_monthly': wastedEgpMonthly,
        'stock_at_risk_egp': stockAtRiskEgp,
        'time_to_action': timeToAction,
        'recommended_action': recommendedAction,
        'telemetry': telemetry.toJson(),
      };
}

class ColdRoom {
  const ColdRoom({
    required this.unitId,
    required this.titleEn,
    required this.titleAr,
    required this.goodsEn,
    required this.goodsAr,
    required this.icon,
    required this.nominalTempC,
    required this.nominalAmps,
    required this.isLiveSensor,
    required this.prediction,
    this.savedMonthlyEgpAfterFix,
  });

  final String unitId;
  final String titleEn;
  final String titleAr;
  final String goodsEn;
  final String goodsAr;
  final IconData icon;
  final double nominalTempC;
  final double nominalAmps;
  final bool isLiveSensor;
  final ColdRoomPrediction prediction;

  /// Populated when the technician taps "Mark Maintenance Done" to show Before vs. After savings.
  final int? savedMonthlyEgpAfterFix;

  ColdRoom copyWith({
    ColdRoomPrediction? prediction,
    int? savedMonthlyEgpAfterFix,
    bool clearSavedConfirmation = false,
  }) {
    return ColdRoom(
      unitId: unitId,
      titleEn: titleEn,
      titleAr: titleAr,
      goodsEn: goodsEn,
      goodsAr: goodsAr,
      icon: icon,
      nominalTempC: nominalTempC,
      nominalAmps: nominalAmps,
      isLiveSensor: isLiveSensor,
      prediction: prediction ?? this.prediction,
      savedMonthlyEgpAfterFix: clearSavedConfirmation
          ? null
          : (savedMonthlyEgpAfterFix ?? this.savedMonthlyEgpAfterFix),
    );
  }
}

/// 5 one-tap Demo Mode chips for Cold Room 1.
enum DemoPreset {
  healthy,
  coilIcing,
  gasLeak,
  motorVibration,
  doorOpen;

  IconData get icon {
    switch (this) {
      case DemoPreset.healthy:
        return Icons.check_circle_rounded;
      case DemoPreset.coilIcing:
        return Icons.ac_unit_rounded;
      case DemoPreset.gasLeak:
        return Icons.air_rounded;
      case DemoPreset.motorVibration:
        return Icons.vibration_rounded;
      case DemoPreset.doorOpen:
        return Icons.sensor_door_rounded;
    }
  }

  ColdRoomPrediction buildPrediction({String unitId = 'cold_room_01'}) {
    switch (this) {
      case DemoPreset.healthy:
        return ColdRoomPrediction(
          unitId: unitId,
          healthScore: 96,
          severity: 'healthy',
          faultType: 'Healthy',
          confidence: 0.98,
          wastedEgpMonthly: 0,
          stockAtRiskEgp: 0,
          timeToAction: 'No action needed',
          recommendedAction: 'Running smoothly — no maintenance needed',
          telemetry: const SensorTelemetry(
            tempC: -18.2,
            compressorAmps: 12.1,
            vibrationMms: 0.9,
            doorOpen: false,
          ),
        );

      case DemoPreset.coilIcing:
        // Matches exact JSON schema from specification
        return ColdRoomPrediction(
          unitId: unitId,
          healthScore: 62,
          severity: 'warning',
          faultType: 'Condenser Coil Icing',
          confidence: 0.91,
          wastedEgpMonthly: 3200,
          stockAtRiskEgp: 180000,
          timeToAction: '48 hours',
          recommendedAction: 'Clean condenser coils',
          telemetry: const SensorTelemetry(
            tempC: -14.2,
            compressorAmps: 18.4,
            vibrationMms: 2.1,
            doorOpen: false,
          ),
        );

      case DemoPreset.gasLeak:
        return ColdRoomPrediction(
          unitId: unitId,
          healthScore: 31,
          severity: 'critical',
          faultType: 'Gas Leak',
          confidence: 0.94,
          wastedEgpMonthly: 7400,
          stockAtRiskEgp: 420000,
          timeToAction: '4 hours',
          recommendedAction: 'Seal gas leak and recharge freon',
          telemetry: const SensorTelemetry(
            tempC: -7.6,
            compressorAmps: 21.8,
            vibrationMms: 2.4,
            doorOpen: false,
          ),
        );

      case DemoPreset.motorVibration:
        return ColdRoomPrediction(
          unitId: unitId,
          healthScore: 27,
          severity: 'critical',
          faultType: 'Motor Vibration',
          confidence: 0.89,
          wastedEgpMonthly: 6100,
          stockAtRiskEgp: 310000,
          timeToAction: '6 hours',
          recommendedAction: 'Inspect and replace compressor motor bearings',
          telemetry: const SensorTelemetry(
            tempC: -11.4,
            compressorAmps: 23.0,
            vibrationMms: 7.8,
            doorOpen: false,
          ),
        );

      case DemoPreset.doorOpen:
        // Shows "Close Door" notice without triggering a false mechanical alarm
        return ColdRoomPrediction(
          unitId: unitId,
          healthScore: 74,
          severity: 'warning',
          faultType: 'Door Open',
          confidence: 0.99,
          wastedEgpMonthly: 1100,
          stockAtRiskEgp: 0,
          timeToAction: 'Right now',
          recommendedAction: 'Close cold room door tightly',
          telemetry: const SensorTelemetry(
            tempC: -10.5,
            compressorAmps: 17.2,
            vibrationMms: 1.2,
            doorOpen: true,
          ),
        );
    }
  }
}

List<ColdRoom> buildInitialColdRooms() {
  return [
    ColdRoom(
      unitId: 'cold_room_01',
      titleEn: 'Cold Room 1',
      titleAr: 'غرفة تبريد 1',
      goodsEn: 'Frozen Meat',
      goodsAr: 'لحوم مجمدة',
      icon: Icons.ac_unit_rounded,
      nominalTempC: -18.0,
      nominalAmps: 12.2,
      isLiveSensor: true,
      prediction: DemoPreset.coilIcing.buildPrediction(),
    ),
    const ColdRoom(
      unitId: 'cold_room_02',
      titleEn: 'Cold Room 2',
      titleAr: 'غرفة تبريد 2',
      goodsEn: 'Dairy & Cheese',
      goodsAr: 'ألبان وأجبان',
      icon: Icons.egg_alt_outlined,
      nominalTempC: 3.0,
      nominalAmps: 8.4,
      isLiveSensor: false,
      prediction: ColdRoomPrediction(
        unitId: 'cold_room_02',
        healthScore: 95,
        severity: 'healthy',
        faultType: 'Healthy',
        confidence: 0.97,
        wastedEgpMonthly: 0,
        stockAtRiskEgp: 0,
        timeToAction: 'No action needed',
        recommendedAction: 'Running smoothly — no maintenance needed',
        telemetry: SensorTelemetry(
          tempC: 2.8,
          compressorAmps: 8.3,
          vibrationMms: 0.8,
          doorOpen: false,
        ),
      ),
    ),
    const ColdRoom(
      unitId: 'cold_room_03',
      titleEn: 'Cold Room 3',
      titleAr: 'غرفة تبريد 3',
      goodsEn: 'Pharma & Vaccines',
      goodsAr: 'أدوية وأمصال',
      icon: Icons.medication_outlined,
      nominalTempC: 4.0,
      nominalAmps: 7.2,
      isLiveSensor: false,
      prediction: ColdRoomPrediction(
        unitId: 'cold_room_03',
        healthScore: 69,
        severity: 'warning',
        faultType: 'Fan Dust Buildup',
        confidence: 0.88,
        wastedEgpMonthly: 1450,
        stockAtRiskEgp: 95000,
        timeToAction: '72 hours',
        recommendedAction: 'Clean internal air fan blades',
        telemetry: SensorTelemetry(
          tempC: 5.3,
          compressorAmps: 9.6,
          vibrationMms: 3.4,
          doorOpen: false,
        ),
      ),
    ),
    const ColdRoom(
      unitId: 'cold_room_04',
      titleEn: 'Cold Room 4',
      titleAr: 'غرفة تبريد 4',
      goodsEn: 'Frozen Seafood',
      goodsAr: 'أسماك مجمدة',
      icon: Icons.set_meal_outlined,
      nominalTempC: -18.0,
      nominalAmps: 11.5,
      isLiveSensor: false,
      prediction: ColdRoomPrediction(
        unitId: 'cold_room_04',
        healthScore: 92,
        severity: 'healthy',
        faultType: 'Healthy',
        confidence: 0.96,
        wastedEgpMonthly: 0,
        stockAtRiskEgp: 0,
        timeToAction: 'No action needed',
        recommendedAction: 'Running smoothly — no maintenance needed',
        telemetry: SensorTelemetry(
          tempC: -18.4,
          compressorAmps: 11.4,
          vibrationMms: 1.0,
          doorOpen: false,
        ),
      ),
    ),
  ];
}
