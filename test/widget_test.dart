import 'package:cold_guard_egypt/main.dart';
import 'package:cold_guard_egypt/models/cold_room.dart';
import 'package:cold_guard_egypt/services/mqtt_service.dart';
import 'package:cold_guard_egypt/theme/frozenguard_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeFrozenGuardMqtt implements FrozenGuardMqttClient {
  ValueChanged<ColdRoomPrediction>? _onPrediction;
  ValueChanged<MqttStatus>? _onStatus;
  int connectCount = 0;

  @override
  Future<void> connect({
    required ValueChanged<ColdRoomPrediction> onPrediction,
    required ValueChanged<MqttStatus> onStatusChanged,
  }) async {
    connectCount += 1;
    _onPrediction = onPrediction;
    _onStatus = onStatusChanged;
    _onStatus?.call(MqttStatus.connected);
  }

  void pushJson(String rawJson) {
    _onPrediction?.call(ColdRoomPrediction.fromJsonString(rawJson));
  }

  @override
  Future<void> disconnect() async {
    _onStatus?.call(MqttStatus.disconnected);
  }
}

void main() {
  const exactSchemaJson = '''
{
  "unit_id": "cold_room_01",
  "health_score": 62,
  "severity": "warning",
  "fault_type": "Condenser Coil Icing",
  "confidence": 0.91,
  "wasted_egp_monthly": 3200,
  "stock_at_risk_egp": 180000,
  "time_to_action": "48 hours",
  "recommended_action": "Clean condenser coils",
  "telemetry": {
    "temp_c": -14.2,
    "compressor_amps": 18.4,
    "vibration_mms": 2.1,
    "door_open": false
  }
}
''';

  test('Parses exact FrozenGuard MQTT JSON schema and health levels', () {
    final p = ColdRoomPrediction.fromJsonString(exactSchemaJson);
    expect(p.unitId, 'cold_room_01');
    expect(p.healthScore, 62);
    expect(p.level, HealthLevel.warning);
    expect(p.faultType, 'Condenser Coil Icing');
    expect(p.confidence, 0.91);
    expect(p.wastedEgpMonthly, 3200);
    expect(p.stockAtRiskEgp, 180000);
    expect(p.timeToAction, '48 hours');
    expect(p.recommendedAction, 'Clean condenser coils');
    expect(p.telemetry.tempC, -14.2);
    expect(p.telemetry.compressorAmps, 18.4);
    expect(p.telemetry.vibrationMms, 2.1);
    expect(p.telemetry.doorOpen, isFalse);
  });

  testWidgets(
    'FrozenGuard EN/AR toggle, Inventory-at-Risk red rule, Demo chips, Unit Details, Maintenance Done savings, and Live MQTT',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final fakeMqtt = FakeFrozenGuardMqtt();
      await tester.pumpWidget(FrozenGuardApp(mqttClient: fakeMqtt));
      await tester.pumpAndSettle();

      // 1. Default startup: English + Demo Mode + Warning only (no critical unit -> Stock card is white, NOT red)
      expect(find.text('FrozenGuard'), findsOneWidget);
      expect(find.text('4,650 EGP'), findsOneWidget); // 3200 + 1450
      expect(find.text('275,000 EGP'), findsOneWidget); // 180000 + 95000

      Container stockCard = tester.widget<Container>(
        find.byKey(const Key('summary_stock_card')),
      );
      BoxDecoration stockDeco = stockCard.decoration! as BoxDecoration;
      expect(stockDeco.color, Colors.white);

      // 2. Toggle Arabic language -> natural Egyptian Arabic & RTL
      await tester.tap(find.byKey(const Key('lang_toggle_btn')));
      await tester.pumpAndSettle();
      expect(find.text('هدر الكهرباء الشهري'), findsOneWidget);
      expect(find.text('بضاعة معرضة للخطر'), findsOneWidget);
      expect(find.text('غرفة تبريد 1'), findsOneWidget);

      // Switch back to English
      await tester.tap(find.byKey(const Key('lang_toggle_btn')));
      await tester.pumpAndSettle();

      // 3. Tap "Door Open" chip -> shows "Close Door" without false mechanical alarm
      final doorChip = find.byKey(
        Key('preset_chip_${DemoPreset.doorOpen.name}'),
      );
      await tester.scrollUntilVisible(
        doorChip,
        120,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(doorChip);
      await tester.pumpAndSettle();
      expect(find.text('Close Door'), findsOneWidget);

      // 4. Tap "Gas Leak" (Critical) -> Inventory at Risk card highlights in RED
      final gasChip = find.byKey(
        Key('preset_chip_${DemoPreset.gasLeak.name}'),
      );
      await tester.scrollUntilVisible(
        gasChip,
        -120,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(gasChip);
      await tester.pumpAndSettle();

      stockCard = tester.widget<Container>(
        find.byKey(const Key('summary_stock_card')),
      );
      stockDeco = stockCard.decoration! as BoxDecoration;
      expect(stockDeco.color, const Color(0xFFFEE2E2));
      expect((stockDeco.border! as Border).top.color, FrozenGuardTheme.red);

      // 5. Open Cold Room 1 Unit Details Screen
      await tester.tap(find.byKey(const Key('room_card_cold_room_01')));
      await tester.pumpAndSettle();

      expect(find.text('Cooling Gas (Freon) Leak'), findsOneWidget);
      expect(find.text('Fix within 4 hours'), findsOneWidget);
      expect(find.text('7,400 EGP/mo'), findsOneWidget);
      expect(find.text('420,000 EGP'), findsOneWidget);
      expect(find.byKey(const Key('sensor_temp')), findsOneWidget);
      expect(find.byKey(const Key('sensor_amps')), findsOneWidget);
      expect(find.byKey(const Key('sensor_vibration')), findsOneWidget);
      expect(find.byKey(const Key('sensor_door')), findsOneWidget);

      // 6. Tap "Mark Maintenance Done" -> resets to 96% Healthy & shows Before vs. After saved EGP/mo card
      await tester.tap(find.byKey(const Key('mark_maintenance_done_btn')));
      await tester.pumpAndSettle();

      expect(find.text('96%'), findsOneWidget);
      expect(find.byKey(const Key('maintenance_saved_card')), findsOneWidget);
      expect(find.text('You saved 7,400 EGP/mo'), findsOneWidget);

      // Navigate back to Home Screen and toggle Live MQTT Mode
      await tester.pageBack();
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('mode_toggle_switch')));
      await tester.pumpAndSettle();
      expect(fakeMqtt.connectCount, 1);

      fakeMqtt.pushJson(exactSchemaJson);
      await tester.pumpAndSettle();
      expect(find.text('Clean Coils'), findsOneWidget);
      expect(find.text('62%'), findsOneWidget);
    },
  );
}
