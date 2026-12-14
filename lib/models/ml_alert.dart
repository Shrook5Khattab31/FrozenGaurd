/// Source of a reported Power Factor (`power_factor`) reading.
enum PowerFactorSource {
  measured,
  estimated;

  static PowerFactorSource? tryFromWire(Object? raw) {
    if (raw is! String) return null;
    switch (raw.trim().toLowerCase()) {
      case 'measured':
        return PowerFactorSource.measured;
      case 'estimated':
        return PowerFactorSource.estimated;
      default:
        return null;
    }
  }

  String toWire() => name;
}

/// Prediction contract emitted every 15 minutes by the backend Dual-Engine
/// AI pipeline (XGBoost Stage 1 Early Warning + Stage 2 Suspected Fault Classification).
///
/// Missing or malformed required Stage 1 fields remain null and set [incompleteData];
/// they are never interpreted as a healthy prediction or a perfect score.
/// Optional fields such as [faultType], [vibrationG], and [fanRpm] remain `null`
/// when absent without crashing or inventing fallback numbers.
class MlAlert {
  const MlAlert({
    required this.machineId,
    required this.timestamp,
    required this.predictedPart,
    required this.predictedCode,
    required this.partScore,
    required this.codeScore,
    this.faultType,
    required this.leadHours,
    required this.sensorNote,
    required this.stockAtRiskEgp,
    required this.online,
    required this.incompleteData,
    this.ambientTempC,
    this.powerW,
    this.powerFactor,
    this.powerFactorSource,
    this.fanRpm,
    this.vibrationG,
  });

  /// Confirmed backend AI prediction cadence (minutes).
  static const int predictionIntervalMinutes = 15;

  /// Confirmed 5 suspected fault classes (+ NORMAL operational state).
  static const Set<String> supportedFaultCodes = {
    'COND_DIRT',
    'COMP_DEGRAD',
    'COMP_WEAR',
    'FAN_DEGRAD',
    'DEFROST_FAIL',
  };

  final String? machineId;
  final String? timestamp;

  /// Stage 1 / Stage 2 component family (`Normal`, `Condenser`, `Compressor`, `Fan`, `Defrost system`).
  final String? predictedPart;

  /// Stage 2 suspected fault class code (`NORMAL` or one of [supportedFaultCodes]).
  final String? predictedCode;

  /// Stage 1 XGBoost early-warning anomaly / component probability (0.0–1.0).
  final double? partScore;

  /// Stage 2 XGBoost suspected fault classification score (0.0–1.0, nullable).
  final double? codeScore;

  /// Optional human-readable suspected fault label from the backend model.
  final String? faultType;

  /// Stage 1 estimated early-warning lead time in hours.
  final double? leadHours;
  final String? sensorNote;
  final int? stockAtRiskEgp;
  final bool? online;
  final bool incompleteData;

  // Optional latest hardware telemetry snapshot attached to backend output (all nullable).
  final double? ambientTempC;
  final double? powerW;
  final double? powerFactor;
  final PowerFactorSource? powerFactorSource;
  final double? fanRpm;
  final double? vibrationG;

  bool get isNormalPrediction =>
      !incompleteData &&
      (predictedCode?.toUpperCase() == 'NORMAL' ||
          predictedPart?.toLowerCase() == 'normal');

  bool get hasStage1EarlyWarning =>
      !incompleteData && !isNormalPrediction && partScore != null;

  bool get hasStage2Classification =>
      !incompleteData &&
      predictedCode != null &&
      supportedFaultCodes.contains(predictedCode!.toUpperCase());

  DateTime? get timestampDate =>
      timestamp == null ? null : DateTime.tryParse(timestamp!);
  String get id => '${machineId ?? 'missing'}_${timestamp ?? 'missing'}';

  factory MlAlert.fromJson(Map<String, dynamic> json) {
    var incomplete = false;

    String? requiredString(String key) {
      final value = json[key];
      if (value is String && value.trim().isNotEmpty) return value.trim();
      incomplete = true;
      return null;
    }

    String? optionalString(String key) {
      final value = json[key];
      if (value == null) return null;
      if (value is String) {
        final trimmed = value.trim();
        return trimmed.isEmpty ? null : trimmed;
      }
      return null;
    }

    double? requiredNumber(String key) {
      final value = json[key];
      if (value is num && value.isFinite) return value.toDouble();
      incomplete = true;
      return null;
    }

    double? optionalNumber(String key) {
      final value = json[key];
      if (value is num && value.isFinite) return value.toDouble();
      return null;
    }

    final stock = json['stock_at_risk_egp'];
    final onlineValue = json['online'];
    if (stock is! num || !stock.isFinite || stock < 0) incomplete = true;
    if (onlineValue is! bool) incomplete = true;

    final note = json['sensor_note'];
    if (note is! String) incomplete = true;

    return MlAlert(
      machineId: requiredString('machine_id'),
      timestamp: requiredString('timestamp'),
      predictedPart: requiredString('predicted_part'),
      predictedCode: requiredString('predicted_code'),
      partScore: requiredNumber('part_score'),
      codeScore: requiredNumber('code_score'),
      faultType: optionalString('fault_type'),
      leadHours: requiredNumber('lead_h'),
      sensorNote: note is String ? note.trim() : null,
      stockAtRiskEgp: stock is num && stock.isFinite && stock >= 0
          ? stock.round()
          : null,
      online: onlineValue is bool ? onlineValue : null,
      incompleteData: incomplete,
      ambientTempC: optionalNumber('ambient_temp_c'),
      powerW: optionalNumber('power_w'),
      powerFactor: optionalNumber('power_factor'),
      powerFactorSource: PowerFactorSource.tryFromWire(
        json['power_factor_source'],
      ),
      fanRpm: optionalNumber('fan_rpm'),
      vibrationG: optionalNumber('vibration_g'),
    );
  }

  Map<String, dynamic> toJson() => {
    'machine_id': machineId,
    'timestamp': timestamp,
    'predicted_part': predictedPart,
    'predicted_code': predictedCode,
    'part_score': partScore,
    'code_score': codeScore,
    'fault_type': faultType,
    'lead_h': leadHours,
    'sensor_note': sensorNote,
    'stock_at_risk_egp': stockAtRiskEgp,
    'online': online,
    if (ambientTempC != null) 'ambient_temp_c': ambientTempC,
    if (powerW != null) 'power_w': powerW,
    if (powerFactor != null) 'power_factor': powerFactor,
    if (powerFactorSource != null)
      'power_factor_source': powerFactorSource!.toWire(),
    if (fanRpm != null) 'fan_rpm': fanRpm,
    if (vibrationG != null) 'vibration_g': vibrationG,
  };
}
