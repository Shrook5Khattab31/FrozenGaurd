import 'package:flutter_test/flutter_test.dart';

import 'package:cold_guard_egypt/l10n/app_strings.dart';
import 'package:cold_guard_egypt/models/cold_room.dart';
import 'package:cold_guard_egypt/models/ml_alert.dart';
import 'package:cold_guard_egypt/services/ml_alert_repository.dart';

void main() {
  const exactPayload = {
    'machine_id': 'test_02',
    'timestamp': '2025-03-27 02:45:00',
    'predicted_part': 'Compressor',
    'predicted_code': 'COMP_DEGRAD',
    'part_score': 0.823,
    'code_score': 0.778,
    'fault_type': 'Compressor degradation',
    'lead_h': 48.0,
    'sensor_note':
        'Vibration unavailable. Check wear before accepting the subtype.',
    'stock_at_risk_egp': 180000,
    'online': true,
  };

  test('parses the backend ML contract without losing its exact fields', () {
    final alert = MlAlert.fromJson(exactPayload);
    expect(alert.incompleteData, isFalse);
    expect(alert.machineId, 'test_02');
    expect(alert.predictedCode, 'COMP_DEGRAD');
    expect(alert.partScore, 0.823);
    expect(alert.codeScore, 0.778);
    expect(alert.leadHours, 48);
    expect(alert.toJson(), exactPayload);
  });

  test('empty sensor note is valid, while missing fields stay incomplete', () {
    final validWithoutNote = MlAlert.fromJson({
      ...exactPayload,
      'sensor_note': '',
    });
    expect(validWithoutNote.incompleteData, isFalse);

    final incomplete = FridgePrediction.fromJson({
      'machine_id': 'test_02',
      'predicted_part': 'Compressor',
    });
    expect(incomplete.incompleteData, isTrue);
    expect(incomplete.healthScore, 0);
    expect(incomplete.confidence, 0);
    expect(incomplete.faultType, 'Missing / Stale Data');
    expect(
      AppStrings(AppLang.en).plainIssueTitle(incomplete),
      'Missing / Stale Data',
    );
  });

  test(
    'default mock repository supplies offline units and action methods',
    () async {
      final repository = MockMlAlertRepository();
      addTearDown(repository.dispose);
      final units = await repository.fetchUnits();
      expect(units.map((unit) => unit.machineId), [
        'test_01',
        'test_02',
        'test_03',
      ]);
      expect(await repository.watchAlerts().first, hasLength(3));

      final alertId = units.first.id;
      await repository.acknowledgeAlert(alertId);
      await repository.markMaintenanceDone('test_01');
      expect(repository.acknowledgedAlertIds, contains(alertId));
      expect(repository.maintainedMachineIds, contains('test_01'));

      repository.publishDemo(DemoPreset.compressorDegradation);
      final updated = await repository.watchAlerts().first;
      final comp = updated.firstWhere((alert) => alert.machineId == 'test_01');
      expect(comp.predictedCode, 'COMP_DEGRAD');
      expect(comp.sensorNote, contains('Vibration unavailable'));
    },
  );
}
