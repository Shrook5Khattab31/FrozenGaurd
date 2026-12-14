import 'dart:async';

import 'package:cold_guard_egypt/main.dart';
import 'package:cold_guard_egypt/models/cold_room.dart';
import 'package:cold_guard_egypt/services/auth_service.dart';
import 'package:cold_guard_egypt/services/firestore_repository.dart';
import 'package:cold_guard_egypt/services/local_notification_service.dart';
import 'package:cold_guard_egypt/services/mqtt_service.dart';
import 'package:cold_guard_egypt/theme/frozenguard_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeAuthGateway implements AuthGateway {
  final StreamController<AppAuthUser?> _controller =
      StreamController<AppAuthUser?>.broadcast();
  AppAuthUser? _user;

  int emailSignInCount = 0;
  int googleSignInCount = 0;
  int signOutCount = 0;

  @override
  Stream<AppAuthUser?> get authStateChanges => _controller.stream;

  @override
  AppAuthUser? get currentUser => _user;

  @override
  Future<AppAuthUser?> signInWithEmail({
    required String email,
    required String password,
  }) async {
    emailSignInCount += 1;
    _user = AppAuthUser(
      uid: 'uid_warehouse_01',
      email: email,
      displayName: 'Cairo Cold Hub',
    );
    _controller.add(_user);
    return _user;
  }

  @override
  Future<AppAuthUser?> registerWithEmail({
    required String email,
    required String password,
    String? displayName,
  }) async {
    _user = AppAuthUser(
      uid: 'uid_warehouse_01',
      email: email,
      displayName: displayName ?? 'New Warehouse',
    );
    _controller.add(_user);
    return _user;
  }

  @override
  Future<AppAuthUser?> signInWithGoogle() async {
    googleSignInCount += 1;
    _user = const AppAuthUser(
      uid: 'uid_google_01',
      email: 'operator@frozenguard.eg',
      displayName: 'Google Operator',
    );
    _controller.add(_user);
    return _user;
  }

  @override
  Future<void> sendPasswordResetEmail(String email) async {}

  @override
  Future<void> signOut() async {
    signOutCount += 1;
    _user = null;
    _controller.add(null);
  }
}

class FakeFirestoreGateway implements FrozenGuardDatabaseGateway {
  final Map<String, FridgeUnit> storedFridges = {};
  final List<EarlyAlertItem> storedAlerts = [];
  final List<String> loggedMaintenanceFaults = [];

  final StreamController<List<FridgeUnit>> _fridgesCtrl =
      StreamController<List<FridgeUnit>>.broadcast();
  final StreamController<List<EarlyAlertItem>> _alertsCtrl =
      StreamController<List<EarlyAlertItem>>.broadcast();

  @override
  Future<void> upsertUserProfile(
    AppAuthUser user, {
    required String langCode,
  }) async {}

  @override
  Future<List<FridgeUnit>> ensureAndLoadFridges(String uid) async {
    if (storedFridges.isEmpty) {
      final seeded = buildInitialFridges();
      for (final f in seeded) {
        storedFridges[f.unitId] = f;
        if (f.prediction.isEarlyAlertActive) {
          storedAlerts.add(
            EarlyAlertItem(
              id: 'seed_${f.unitId}',
              unitId: f.unitId,
              deviceId: f.prediction.deviceId,
              fridgeTitleEn: f.titleEn,
              fridgeTitleAr: f.titleAr,
              faultType: f.prediction.faultType,
              timeToAction: f.prediction.timeToAction,
              stockAtRiskEgp: f.prediction.stockAtRiskEgp,
              kind: f.prediction.isCritical
                  ? AlertKind.critical
                  : AlertKind.warning,
              timestamp: DateTime.now(),
              isRead: false,
            ),
          );
        }
      }
    }
    final list = storedFridges.values.toList()
      ..sort((a, b) => a.unitId.compareTo(b.unitId));
    return list;
  }

  @override
  Stream<List<FridgeUnit>> streamFridges(String uid) => _fridgesCtrl.stream;

  @override
  Future<void> saveFridge(String uid, FridgeUnit fridge) async {
    storedFridges[fridge.unitId] = fridge;
    final list = storedFridges.values.toList()
      ..sort((a, b) => a.unitId.compareTo(b.unitId));
    _fridgesCtrl.add(list);
  }

  @override
  Stream<List<EarlyAlertItem>> streamAlerts(String uid) => _alertsCtrl.stream;

  @override
  Future<void> createAlert(String uid, EarlyAlertItem alert) async {
    storedAlerts.insert(0, alert);
    _alertsCtrl.add(List<EarlyAlertItem>.from(storedAlerts));
  }

  @override
  Future<void> markAlertRead(String uid, String alertId) async {
    for (var i = 0; i < storedAlerts.length; i++) {
      if (storedAlerts[i].id == alertId) {
        storedAlerts[i] = storedAlerts[i].copyWith(isRead: true);
      }
    }
    _alertsCtrl.add(List<EarlyAlertItem>.from(storedAlerts));
  }

  @override
  Future<void> markAllAlertsRead(
    String uid,
    List<EarlyAlertItem> alerts,
  ) async {
    for (var i = 0; i < storedAlerts.length; i++) {
      storedAlerts[i] = storedAlerts[i].copyWith(isRead: true);
    }
    _alertsCtrl.add(List<EarlyAlertItem>.from(storedAlerts));
  }

  @override
  Future<void> createMaintenanceLog({
    required String uid,
    required FridgeUnit fridge,
    required String resolvedFault,
    required int protectedStockEgp,
    required int savedMonthlyEgp,
  }) async {
    loggedMaintenanceFaults.add(resolvedFault);
  }
}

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
    expect(p.stockAtRiskEgp, 180000);
    expect(p.wastedEgpMonthly, 3200);
    expect(p.timeToAction, '4 hours');
  });

  testWidgets(
    'Firebase Auth (Email/Password + Google Sign-In) & Firestore persistence integrate cleanly with FrozenGuard 24/7',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final fakeAuth = FakeAuthGateway();
      final fakeDb = FakeFirestoreGateway();
      final fakeMqtt = FakeMqttClient();
      final fakeNotifier = FakeLocalNotifier();

      await tester.pumpWidget(
        FrozenGuardApp(
          auth: fakeAuth,
          database: fakeDb,
          mqttClient: fakeMqtt,
          localNotifier: fakeNotifier,
        ),
      );
      await tester.pumpAndSettle();

      // 1. Starts on AuthScreen when signed out (shows Email/Password & Google Sign-In)
      expect(find.byKey(const Key('auth_email_field')), findsOneWidget);
      expect(find.byKey(const Key('auth_password_field')), findsOneWidget);
      expect(find.byKey(const Key('auth_google_signin_btn')), findsOneWidget);

      // Test Email/Password Sign-In
      await tester.enterText(
        find.byKey(const Key('auth_email_field')),
        'manager@frozenguard.eg',
      );
      await tester.enterText(
        find.byKey(const Key('auth_password_field')),
        'secret123',
      );
      await tester.tap(find.byKey(const Key('auth_submit_email_btn')));
      await tester.pumpAndSettle();
      expect(fakeAuth.emailSignInCount, 1);

      // 2. Signed into HomeScreen + Firestore seeded 4 fridges
      expect(fakeDb.storedFridges.length, 4);
      expect(find.byKey(const Key('pinned_early_alert_banner')), findsOneWidget);
      expect(find.text('275,000 EGP'), findsOneWidget);

      final stockCard = tester.widget<Container>(
        find.byKey(const Key('summary_stock_card')),
      );
      final stockDeco = stockCard.decoration! as BoxDecoration;
      expect((stockDeco.border! as Border).top.color, FrozenGuardTheme.red);

      // 3. Tap "Motor Overheating" -> persists to Firestore & opens Details via "View"
      final motorChip = find.byKey(
        Key('preset_chip_${DemoPreset.motorOverheating.name}'),
      );
      await tester.scrollUntilVisible(
        motorChip,
        120,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(motorChip);
      await tester.pumpAndSettle();

      expect(
        fakeDb.storedFridges['fridge_01']!.prediction.faultType,
        'Motor Overheating',
      );
      await tester.tap(find.byKey(const Key('alert_popup_view_btn')));
      await tester.pumpAndSettle();

      // 4. Tap "Mark Maintenance Done" -> logs to Firestore maintenance_logs & resets to 96%
      await tester.tap(find.byKey(const Key('mark_maintenance_done_btn')));
      await tester.pumpAndSettle();

      expect(find.text('96%'), findsOneWidget);
      expect(fakeDb.loggedMaintenanceFaults, contains('Motor Overheating'));
      expect(
        fakeDb.storedFridges['fridge_01']!.prediction.healthScore,
        96,
      );

      // 5. Sign Out and sign back in with Google Sign-In
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('appbar_account_btn')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_signout_btn')));
      await tester.pumpAndSettle();

      expect(fakeAuth.signOutCount, 1);
      expect(find.byKey(const Key('auth_google_signin_btn')), findsOneWidget);

      await tester.tap(find.byKey(const Key('auth_google_signin_btn')));
      await tester.pumpAndSettle();
      expect(fakeAuth.googleSignInCount, 1);
      expect(find.text('Sensor #FG-01'), findsOneWidget);
    },
  );
}
