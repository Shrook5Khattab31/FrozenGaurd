import 'dart:async';

import '../models/cold_room.dart';
import '../models/ml_alert.dart';

/// Swap this interface's implementation when the backend endpoint is ready.
abstract interface class MlAlertRepository {
  Future<List<MlAlert>> fetchUnits();
  Stream<List<MlAlert>> watchAlerts();
  Future<void> acknowledgeAlert(String alertId);
  Future<void> markMaintenanceDone(String machineId);
}

/// Adapter contract for a future REST/MQTT-backed implementation.
abstract interface class MlAlertRemoteTransport {
  Future<List<MlAlert>> fetchUnits();
  Stream<List<MlAlert>> watchAlerts();
  Future<void> acknowledgeAlert(String alertId);
  Future<void> markMaintenanceDone(String machineId);
}

class RemoteMlAlertRepository implements MlAlertRepository {
  const RemoteMlAlertRepository(this.transport);
  final MlAlertRemoteTransport transport;

  @override
  Future<List<MlAlert>> fetchUnits() => transport.fetchUnits();
  @override
  Stream<List<MlAlert>> watchAlerts() => transport.watchAlerts();
  @override
  Future<void> acknowledgeAlert(String alertId) =>
      transport.acknowledgeAlert(alertId);
  @override
  Future<void> markMaintenanceDone(String machineId) =>
      transport.markMaintenanceDone(machineId);
}

/// Fully offline repository used by default. Each fetched record is the latest
/// model output for one machine; [watchAlerts] publishes subsequent demo inputs.
class MockMlAlertRepository implements MlAlertRepository {
  MockMlAlertRepository({List<MlAlert>? initialUnits})
    : _units = {
        for (final alert in initialUnits ?? _demoUnits()) alert.id: alert,
      };

  final Map<String, MlAlert> _units;
  final Set<String> acknowledgedAlertIds = {};
  final Set<String> maintainedMachineIds = {};
  final StreamController<List<MlAlert>> _changes =
      StreamController<List<MlAlert>>.broadcast();

  static List<MlAlert> _demoUnits() => [
    _alert(
      'test_01',
      'Condenser',
      'COND_DIRT',
      'Condenser Fouling',
      .86,
      .82,
      36,
      180000,
    ),
    _alert('test_02', 'Normal', 'NORMAL', 'Normal', .98, .98, 0, 0),
    _alert(
      'test_03',
      'Fan',
      'FAN_DEGRAD',
      'Fan degradation',
      .85,
      .8,
      36,
      95000,
    ),
  ];

  static MlAlert _alert(
    String id,
    String part,
    String code,
    String type,
    double partScore,
    double codeScore,
    double leadHours,
    int risk, {
    String sensorNote = '',
  }) => MlAlert.fromJson({
    'machine_id': id,
    'timestamp': '2025-03-27 02:45:00',
    'predicted_part': part,
    'predicted_code': code,
    'part_score': partScore,
    'code_score': codeScore,
    'fault_type': type,
    'lead_h': leadHours,
    'sensor_note': sensorNote,
    'stock_at_risk_egp': risk,
    'online': true,
  });

  @override
  Future<List<MlAlert>> fetchUnits() async => List.unmodifiable(_units.values);

  @override
  Stream<List<MlAlert>> watchAlerts() async* {
    yield List.unmodifiable(_units.values);
    yield* _changes.stream;
  }

  @override
  Future<void> acknowledgeAlert(String alertId) async {
    acknowledgedAlertIds.add(alertId);
  }

  @override
  Future<void> markMaintenanceDone(String machineId) async {
    maintainedMachineIds.add(machineId);
  }

  /// Called by the Demo Mode selector; the model classes mirror backend codes.
  void publishDemo(DemoPreset preset) {
    final alert = switch (preset) {
      DemoPreset.healthy => _alert(
        'test_01',
        'Normal',
        'NORMAL',
        'Normal',
        .98,
        .98,
        0,
        0,
      ),
      DemoPreset.condenserFouling => _alert(
        'test_01',
        'Condenser',
        'COND_DIRT',
        'Condenser Fouling',
        .86,
        .82,
        36,
        180000,
      ),
      DemoPreset.compressorDegradation => _alert(
        'test_01',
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
      DemoPreset.compressorWear => _alert(
        'test_01',
        'Compressor',
        'COMP_WEAR',
        'Compressor wear',
        .81,
        .77,
        72,
        120000,
      ),
      DemoPreset.fanDegradation => _alert(
        'test_01',
        'Fan',
        'FAN_DEGRAD',
        'Fan degradation',
        .85,
        .8,
        36,
        95000,
      ),
      DemoPreset.defrostFailure => _alert(
        'test_01',
        'Defrost system',
        'DEFROST_FAIL',
        'Defrost failure',
        .88,
        .79,
        24,
        150000,
      ),
    };
    _units.removeWhere((_, unit) => unit.machineId == 'test_01');
    _units[alert.id] = alert;
    _changes.add(List.unmodifiable(_units.values));
  }

  Future<void> dispose() => _changes.close();
}
