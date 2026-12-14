import 'package:cold_guard_egypt/main.dart';
import 'package:cold_guard_egypt/models/cold_room.dart';
import 'package:cold_guard_egypt/services/local_notification_service.dart';
import 'package:cold_guard_egypt/services/mqtt_service.dart';
import 'package:cold_guard_egypt/theme/frozenguard_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeMqttClient implements FrozenGuardMqttClient {
  ValueChanged<FridgePrediction>? _onPrediction;
  ValueChanged<MqttStatus>? _onStatus;
  int connectCalls = 0;

  @override
  Future<void> connect({
    required ValueChanged<FridgePrediction> onPrediction,
    required ValueChanged<MqttStatus> onStatusChanged,
  }) async {
    connectCalls += 1;
    _onPrediction = onPrediction;
    _onStatus = onStatusChanged;
    _onStatus?.call(MqttStatus.connected);
  }

  void emitJson(String rawJson) {
    _onPrediction?.call(FridgePrediction.fromJsonString(rawJson));
  }

  @override
  Future<void> disconnect() async {
    _onStatus?.call(MqttStatus.disconnected);
  }
}

class FakeLocalNotifier implements LocalAlertNotifier {
  final List<String> dispatchedTitles = [];
  final List<bool> criticalFlags = [];

  @override
  Future<void> init() async {}

  @override
  Future<void> showEarlyAlert({
    required int id,
    required String title,
    required String body,
    required bool isCritical,
  }) async {
    dispatchedTitles.add(title);
    criticalFlags.add(isCritical);
  }
}

void main() {
  const exactSchemaJson = '''
{
  "unit_id": "fridge_01",
  "device_id": "FG-01",
  "online": true,
  "health_score": 62,
  "severity": "warning",
  "fault_type": "Condenser Coil Icing",
  "confidence": 0.91,
  "stock_at_risk_egp": 180000,
  "wasted_egp_monthly": 3200,
  "time_to_action": "4 hours",
  "stock_guidance": "Keep door sealed and prepare backup cold storage.",
  "maintenance_guidance": "Defrost and clean condenser coils before compressor overheats.",
  "telemetry": {"temp_c": -14.2, "compressor_amps": 18.4, "vibration_mms": 2.1, "door_open": false}
}
''';

  test('Parses exact per-fridge IoT JSON schema accurately', () {
    final p = FridgePrediction.fromJsonString(exactSchemaJson);
    expect(p.unitId, 'fridge_01');
    expect(p.deviceId, 'FG-01');
    expect(p.online, isTrue);
    expect(p.healthScore, 62);
    expect(p.level, HealthLevel.warning);
    expect(p.faultType, 'Condenser Coil Icing');
    expect(p.confidence, 0.91);
    expect(p.stockAtRiskEgp, 180000);
    expect(p.wastedEgpMonthly, 3200);
    expect(p.timeToAction, '4 hours');
    expect(
      p.stockGuidance,
      'Keep door sealed and prepare backup cold storage.',
    );
    expect(
      p.maintenanceGuidance,
      'Defrost and clean condenser coils before compressor overheats.',
    );
    expect(p.telemetry.tempC, -14.2);
    expect(p.telemetry.compressorAmps, 18.4);
    expect(p.telemetry.vibrationMms, 2.1);
    expect(p.telemetry.doorOpen, isFalse);
  });

  testWidgets(
    'FrozenGuard 24/7 end-to-end: Pinned Early Alert, In-App Alert Popup, False-Alarm Suppression, Bell Notification Center, EN/AR RTL, 2-Part Guidance, Maintenance Reset, and Live MQTT',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final fakeMqtt = FakeMqttClient();
      final fakeNotifier = FakeLocalNotifier();

      await tester.pumpWidget(
        FrozenGuardApp(
          mqttClient: fakeMqtt,
          localNotifier: fakeNotifier,
        ),
      );
      await tester.pumpAndSettle();

      // 1. Startup checks: Pinned Early Alert Banner, Red Inventory at Risk (> 0), Live • 24/7 sensor badges
      expect(find.text('FrozenGuard'), findsOneWidget);
      expect(find.byKey(const Key('pinned_early_alert_banner')), findsOneWidget);
      expect(
        find.textContaining(
          'Early Alert: Fridge 01 — Act within 4 hours to prevent 180,000 EGP loss',
        ),
        findsOneWidget,
      );
      expect(find.text('275,000 EGP'), findsOneWidget); // 180,000 + 95,000
      expect(find.text('4,600 EGP'), findsOneWidget); // 3,200 + 1,400
      expect(find.text('Sensor #FG-01'), findsOneWidget);
      expect(find.text('Live • 24/7'), findsWidgets);

      final stockCard = tester.widget<Container>(
        find.byKey(const Key('summary_stock_card')),
      );
      final stockDeco = stockCard.decoration! as BoxDecoration;
      expect(stockDeco.color, const Color(0xFFFEE2E2));
      expect((stockDeco.border! as Border).top.color, FrozenGuardTheme.red);

      // 2. Toggle EN/AR language -> Egyptian-friendly Arabic & RTL
      await tester.tap(find.byKey(const Key('lang_toggle_btn')));
      await tester.pumpAndSettle();
      expect(find.text('بضاعة معرضة للتلف'), findsOneWidget);
      expect(find.text('ثلاجة 01'), findsOneWidget);

      await tester.tap(find.byKey(const Key('lang_toggle_btn')));
      await tester.pumpAndSettle();

      // 3. False-Alarm Suppression: Tap "Door Open" chip -> shows gentle info notice (not critical)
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

      expect(find.byKey(const Key('in_app_alert_popup')), findsOneWidget);
      expect(
        find.textContaining('Fridge 01 Door Left Open — Close Door'),
        findsOneWidget,
      );
      expect(fakeNotifier.criticalFlags.last, isFalse);

      // 4. Tap "Motor Overheating" (Critical) -> triggers Critical Early Alert Popup + OS notification
      final motorChip = find.byKey(
        Key('preset_chip_${DemoPreset.motorOverheating.name}'),
      );
      await tester.scrollUntilVisible(
        motorChip,
        -120,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(motorChip);
      await tester.pumpAndSettle();

      expect(fakeNotifier.criticalFlags.last, isTrue);
      expect(find.byKey(const Key('in_app_alert_popup')), findsOneWidget);

      // 5. Open Bell Notification Center -> verify history & "Mark All Read"
      await tester.tap(find.byKey(const Key('appbar_bell_btn')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('notification_center_sheet')), findsOneWidget);
      expect(find.text('Early Alerts & History'), findsOneWidget);
      await tester.tap(find.byKey(const Key('mark_all_read_btn')));
      await tester.pumpAndSettle();
      Navigator.of(tester.element(find.byKey(const Key('notification_center_sheet')))).pop();
      await tester.pumpAndSettle();

      // 6. Tap "View" on In-App Alert Popup -> opens Fridge 01 Details Screen
      await tester.tap(find.byKey(const Key('alert_popup_view_btn')));
      await tester.pumpAndSettle();

      expect(find.text('#FG-01'), findsOneWidget);
      expect(find.text('Act within 2 hours'), findsOneWidget);
      expect(
        find.byKey(const Key('loss_prevention_guidance_box')),
        findsOneWidget,
      );
      expect(find.text('Step 1 — Protect Stock:'), findsOneWidget);
      expect(find.text('Step 2 — Fix Machine:'), findsOneWidget);

      // 7. Tap "Mark Maintenance Done" -> resets to 96% Healthy & shows Before vs. After saved stock & monthly EGP
      await tester.tap(find.byKey(const Key('mark_maintenance_done_btn')));
      await tester.pumpAndSettle();

      expect(find.text('96%'), findsOneWidget);
      expect(find.byKey(const Key('maintenance_saved_card')), findsOneWidget);
      expect(
        find.textContaining('Protected 360,000 EGP stock & saved 6,800 EGP/mo'),
        findsOneWidget,
      );

      // 8. Navigate back and switch to Live MQTT Mode -> test offline sensor badge too
      await tester.pageBack();
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('mode_toggle_switch')));
      await tester.pumpAndSettle();
      expect(fakeMqtt.connectCalls, 1);

      fakeMqtt.emitJson('''
      {
        "unit_id": "fridge_01",
        "device_id": "FG-01",
        "online": false,
        "health_score": 45,
        "severity": "critical",
        "fault_type": "Gas Leak",
        "confidence": 0.94,
        "stock_at_risk_egp": 410000,
        "wasted_egp_monthly": 7200,
        "time_to_action": "3 hours",
        "stock_guidance": "Keep doors sealed.",
        "maintenance_guidance": "Fix pipe leak.",
        "telemetry": {"temp_c": -6.8, "compressor_amps": 21.0, "vibration_mms": 2.2, "door_open": false}
      }
      ''');
      await tester.pumpAndSettle();

      expect(find.text('Offline'), findsWidgets);
    },
  );
}
