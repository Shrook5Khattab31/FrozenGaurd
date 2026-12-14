/// Prediction contract emitted by the backend ML pipeline.
///
/// Missing or malformed required fields remain null and set [incompleteData];
/// they are never interpreted as a healthy prediction or a perfect score.
class MlAlert {
  const MlAlert({
    required this.machineId,
    required this.timestamp,
    required this.predictedPart,
    required this.predictedCode,
    required this.partScore,
    required this.codeScore,
    required this.faultType,
    required this.leadHours,
    required this.sensorNote,
    required this.stockAtRiskEgp,
    required this.online,
    required this.incompleteData,
  });

  final String? machineId;
  final String? timestamp;
  final String? predictedPart;
  final String? predictedCode;
  final double? partScore;
  final double? codeScore;
  final String? faultType;
  final double? leadHours;
  final String? sensorNote;
  final int? stockAtRiskEgp;
  final bool? online;
  final bool incompleteData;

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

    double? requiredNumber(String key) {
      final value = json[key];
      if (value is num && value.isFinite) return value.toDouble();
      incomplete = true;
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
      faultType: requiredString('fault_type'),
      leadHours: requiredNumber('lead_h'),
      sensorNote: note is String ? note.trim() : null,
      stockAtRiskEgp: stock is num && stock.isFinite && stock >= 0
          ? stock.round()
          : null,
      online: onlineValue is bool ? onlineValue : null,
      incompleteData: incomplete,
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
  };
}
