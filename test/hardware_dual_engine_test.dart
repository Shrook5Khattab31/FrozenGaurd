import 'package:cold_guard_egypt/fixtures/clamp_fixtures.dart';
import 'package:cold_guard_egypt/l10n/app_strings.dart';
import 'package:cold_guard_egypt/l10n/clamp_strings.dart';
import 'package:cold_guard_egypt/models/clamp_models.dart';
import 'package:cold_guard_egypt/models/cold_room.dart';
import 'package:cold_guard_egypt/models/ml_alert.dart';
import 'package:cold_guard_egypt/screens/clamp_state_widgets.dart';
import 'package:cold_guard_egypt/screens/clamp_unit_detail_screen.dart';
import 'package:cold_guard_egypt/screens/unit_details_screen.dart';
import 'package:cold_guard_egypt/services/clamp_feature_isolate.dart';
import 'package:cold_guard_egypt/services/fault_detection_engine.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final refNow = DateTime(2026, 6, 15, 12, 0);

  group('Confirmed Hardware Cadence & Nullable Schema', () {
    test('UnitClampConfig defaults to 1-min ESP32, 15-min AI, 14-day baseline, and unverified circuit', () {
      const cfg = UnitClampConfig(
        unitId: 'store_01',
        nameEn: 'Frozen Produce Room 01',
        nameAr: 'غرفة خضار وفواكه مجمدة 01',
      );
      expect(cfg.samplingIntervalSec, 60);
      expect(cfg.aiPredictionIntervalMin, 15);
      expect(cfg.minBaselineDays, 14);
      expect(cfg.esp32TracksInternalTransitions, isTrue);
      expect(cfg.meteredLoads, MeteredLoadScope.unverified);
    });

    test('SensorTelemetry & MlAlert preserve nullable vibration_g, fault_type, and power_factor_source', () {
      final alertWithoutOptional = MlAlert.fromJson({
        'machine_id': 'test_01',
        'timestamp': '2026-06-15 12:00:00',
        'predicted_part': 'Compressor',
        'predicted_code': 'COMP_DEGRAD',
        'part_score': 0.84,
        'code_score': 0.78,
        'fault_type': null,
        'lead_h': 36.0,
        'sensor_note': '',
        'stock_at_risk_egp': 180000,
        'online': true,
        'ambient_temp_c': -16.4,
        'power_w': 2380.0,
        'power_factor': 0.81,
        'power_factor_source': 'estimated',
      });

      expect(alertWithoutOptional.incompleteData, isFalse);
      expect(alertWithoutOptional.faultType, isNull);
      expect(alertWithoutOptional.vibrationG, isNull);
      expect(alertWithoutOptional.fanRpm, isNull);
      expect(alertWithoutOptional.powerFactorSource, PowerFactorSource.estimated);
      expect(
        AppStrings(AppLang.en).rawFaultTypeOrUnavailable(alertWithoutOptional),
        'Unavailable',
      );
      // Suspected framing still works cleanly via predicted_code when fault_type is null
      expect(
        AppStrings(AppLang.en).modelFaultLabel(alertWithoutOptional),
        contains('Suspected'),
      );
      expect(
        AppStrings(AppLang.ar).modelFaultLabel(alertWithoutOptional),
        contains('عطل محتمل'),
      );

      final emptyTelemetry = SensorTelemetry.fromJson(const {});
      expect(emptyTelemetry.ambientTempC, isNull);
      expect(emptyTelemetry.powerW, isNull);
      expect(emptyTelemetry.powerFactor, isNull);
      expect(emptyTelemetry.powerFactorSource, isNull);
      expect(emptyTelemetry.fanRpm, isNull);
      expect(emptyTelemetry.vibrationG, isNull);
    });
  });

  group('Rule Gating (R1-R10) & Missing-Data Guardrails', () {
    test('R9 enables dynamically when ambient_temp_c is present and disables when missing', () async {
      const config = UnitClampConfig(
        unitId: 'store_01',
        nameEn: 'Frozen Produce Room 01',
        nameAr: 'غرفة خضار وفواكه مجمدة 01',
      );

      final r9SamplesWithAmbient = ClampFixtures.generateSamples(
        ClampFixtureScenario.r9SensorInconsistency,
        referenceNow: refNow,
      );
      final featWithAmbient = await ClampAnalysisWorker.extractFeaturesOffIsolate(
        samples: r9SamplesWithAmbient,
        config: config,
        now: refNow,
      );
      final evalEnabled = FaultDetectionEngine.evaluate(
        config: config,
        features: featWithAmbient,
        existingDetections: const [],
        now: refNow,
      );

      final r9GateEnabled = evalEnabled.ruleGates.firstWhere(
        (g) => g.ruleId == RuleId.r9,
      );
      expect(r9GateEnabled.state, RuleGateState.enabled);
      expect(
        evalEnabled.detections.any((d) => d.ruleId == RuleId.r9),
        isTrue,
      );

      // Now strip ambient_temp_c so it is null across samples
      final samplesWithoutAmbient = r9SamplesWithAmbient
          .map(
            (s) => ClampSample(
              timestampMs: s.timestampMs,
              powerW: s.powerW,
              powerFactor: s.powerFactor,
              powerFactorSource: s.powerFactorSource,
              ambientTempC: null,
              roomTempC: s.roomTempC,
            ),
          )
          .toList();
      final featNoAmbient = await ClampAnalysisWorker.extractFeaturesOffIsolate(
        samples: samplesWithoutAmbient,
        config: config,
        now: refNow,
      );
      final evalDisabled = FaultDetectionEngine.evaluate(
        config: config,
        features: featNoAmbient,
        existingDetections: const [],
        now: refNow,
      );

      final r9GateDisabled = evalDisabled.ruleGates.firstWhere(
        (g) => g.ruleId == RuleId.r9,
      );
      expect(r9GateDisabled.state, RuleGateState.disabledMissingInput);
      expect(r9GateDisabled.missingInputs, contains('ambient_temp_c'));
      expect(
        evalDisabled.detections.any((d) => d.ruleId == RuleId.r9),
        isFalse,
      );
      expect(
        ClampStrings(AppLang.en).ruleGateBadgeText(r9GateDisabled),
        contains('Disabled – missing input'),
      );
      expect(
        ClampStrings(AppLang.ar).ruleGateBadgeText(r9GateDisabled),
        contains('معطلة – مدخلات غير متوفرة'),
      );
    });

    test('Fan-circuit rule R3 stays Disabled - circuit unverified by default', () async {
      const unverifiedConfig = UnitClampConfig(
        unitId: 'store_01',
        nameEn: 'Frozen Produce Room 01',
        nameAr: 'غرفة خضار وفواكه مجمدة 01',
        // Default: MeteredLoadScope.unverified
      );

      final r3Samples = ClampFixtures.generateSamples(
        ClampFixtureScenario.r3AbruptPowerFanStep,
        referenceNow: refNow,
      );
      final features = await ClampAnalysisWorker.extractFeaturesOffIsolate(
        samples: r3Samples,
        config: unverifiedConfig,
        now: refNow,
      );
      final evalUnverified = FaultDetectionEngine.evaluate(
        config: unverifiedConfig,
        features: features,
        existingDetections: const [],
        now: refNow,
      );

      final r3Gate = evalUnverified.ruleGates.firstWhere(
        (g) => g.ruleId == RuleId.r3,
      );
      expect(r3Gate.state, RuleGateState.disabledCircuitUnverified);
      expect(
        evalUnverified.detections.any((d) => d.ruleId == RuleId.r3),
        isFalse,
      );
      expect(
        ClampStrings(AppLang.en).ruleGateBadgeText(r3Gate),
        'Disabled – circuit unverified',
      );
      expect(
        ClampStrings(AppLang.ar).ruleGateBadgeText(r3Gate),
        'معطلة – دائرة المروحة غير مؤكدة',
      );
    });

    test('Missing power_w telemetry sets UnitHealthState.unavailable instead of Normal', () async {
      const config = UnitClampConfig(
        unitId: 'store_01',
        nameEn: 'Frozen Produce Room 01',
        nameAr: 'غرفة خضار وفواكه مجمدة 01',
      );
      final missingPowerSamples = [
        ClampSample(
          timestampMs: refNow.subtract(const Duration(minutes: 2)).millisecondsSinceEpoch,
          powerW: null,
          ambientTempC: -18.0,
        ),
        ClampSample(
          timestampMs: refNow.millisecondsSinceEpoch,
          powerW: null,
          ambientTempC: -17.9,
        ),
      ];

      final features = await ClampAnalysisWorker.extractFeaturesOffIsolate(
        samples: missingPowerSamples,
        config: config,
        now: refNow,
      );
      final evaluation = FaultDetectionEngine.evaluate(
        config: config,
        features: features,
        existingDetections: const [],
        now: refNow,
      );

      expect(features!.hasPowerData, isFalse);
      expect(evaluation.healthState, UnitHealthState.unavailable);
      expect(
        ClampStrings(AppLang.en).healthStateLabel(evaluation.healthState),
        'Unavailable',
      );
      expect(
        ClampStrings(AppLang.ar).healthStateLabel(evaluation.healthState),
        'غير متاح',
      );
    });
  });

  group('Dual-Engine UI Separation, PowerFactorSource & Null Rendering', () {
    testWidgets('UnitDetailsScreen distinguishes AI vs Rule sections, shows PF source, and renders Unavailable for missing sensors', (tester) async {
      final missingSensorsFridge = FridgeUnit(
        unitId: 'fridge_01',
        titleEn: 'Fridge 01',
        titleAr: 'ثلاجة 01',
        goodsEn: 'Frozen Strawberries',
        goodsAr: 'فراولة مجمدة',
        icon: Icons.ac_unit_rounded,
        nominalTempC: -18.0,
        nominalAmps: 12.0,
        isPrimaryLiveUnit: true,
        prediction: FridgePrediction(
          unitId: 'fridge_01',
          deviceId: 'FG-01',
          online: true,
          healthScore: null,
          severity: 'warning',
          faultType: null,
          confidence: null,
          telemetry: const SensorTelemetry(
            ambientTempC: -15.2,
            powerW: 2410.0,
            powerFactor: 0.79,
            powerFactorSource: PowerFactorSource.estimated,
            fanRpm: null,
            vibrationG: null,
            doorOpen: null,
          ),
          ruleObservations: const ['R2'],
          mlAlert: MlAlert.fromJson({
            'machine_id': 'test_01',
            'timestamp': '2026-06-15 12:00:00',
            'predicted_part': 'Condenser',
            'predicted_code': 'COND_DIRT',
            'part_score': 0.86,
            'code_score': 0.82,
            'fault_type': 'Condenser Fouling',
            'lead_h': 36.0,
            'sensor_note': '',
            'stock_at_risk_egp': 180000,
            'online': true,
          }),
        ),
      );

      final notifier = ValueNotifier<List<FridgeUnit>>([missingSensorsFridge]);
      addTearDown(notifier.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: UnitDetailsScreen(
            fridgesListenable: notifier,
            unitId: 'fridge_01',
            lang: AppLang.en,
            onMarkMaintenanceDone: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Both complementary engine sections are rendered distinctly
      expect(find.byKey(const Key('ai_engine_diagnosis_card')), findsOneWidget);
      expect(find.text('Suspected Fault (Model Prediction)'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.byKey(const Key('rule_engine_observations_card')),
        180,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.byKey(const Key('rule_engine_observations_card')), findsOneWidget);
      expect(find.textContaining('R3: Disabled – circuit unverified'), findsOneWidget);
      expect(find.textContaining('R9: Enabled'), findsOneWidget);

      // 2. Scroll down to telemetry tiles: PF source badge shows "Estimated" and missing optional sensors show "Unavailable"
      await tester.scrollUntilVisible(
        find.byKey(const Key('sensor_door')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.byKey(const Key('pf_source_badge')), findsOneWidget);
      expect(find.text('Estimated'), findsOneWidget);
      // fan_rpm, vibration_g, and door_open are null -> all 3 render "Unavailable", never 0!
      expect(find.text('Unavailable'), findsNWidgets(3));

      // 3. Verify Arabic RTL rendering of suspected framing, PF source, and Unavailable
      await tester.pumpWidget(
        MaterialApp(
          home: UnitDetailsScreen(
            fridgesListenable: notifier,
            unitId: 'fridge_01',
            lang: AppLang.ar,
            onMarkMaintenanceDone: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.drag(find.byType(ListView).first, const Offset(0, 800));
      await tester.pumpAndSettle();
      expect(find.text('عطل محتمل (تنبؤ الموديل)'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const Key('sensor_door')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('تقديري'), findsOneWidget);
      expect(find.text('غير متاح'), findsWidgets);
    });

    testWidgets('ClampUnitDetailScreen displays Measured PF badge, AI vs Rule sections, and R1-R10 gating', (tester) async {
      const config = UnitClampConfig(
        unitId: 'store_01',
        nameEn: 'Frozen Produce Room 01 – Strawberries',
        nameAr: 'غرفة خضار وفواكه مجمدة 01 – فراولة',
      );
      final samples = ClampFixtures.generateSamples(
        ClampFixtureScenario.r2PowerAndDutyRising,
        referenceNow: refNow,
        pfSource: PowerFactorSource.measured,
      );
      final features = await tester.runAsync(
        () => ClampAnalysisWorker.extractFeaturesOffIsolate(
          samples: samples,
          config: config,
          now: refNow,
        ),
      );
      final eval = FaultDetectionEngine.evaluate(
        config: config,
        features: features,
        existingDetections: const [],
        now: refNow,
      );
      final unit = MonitoredStoreUnit(
        config: config,
        healthState: eval.healthState,
        features: features,
        detections: eval.detections,
        ruleGates: eval.ruleGates,
      );
      final aiAlert = MlAlert.fromJson({
        'machine_id': 'test_01',
        'timestamp': '2026-06-15 12:00:00',
        'predicted_part': 'Condenser',
        'predicted_code': 'COND_DIRT',
        'part_score': 0.86,
        'code_score': 0.82,
        'fault_type': 'Condenser Fouling',
        'lead_h': 36.0,
        'sensor_note': '',
        'stock_at_risk_egp': 180000,
        'online': true,
      });

      await tester.pumpWidget(
        MaterialApp(
          home: ClampUnitDetailScreen(
            unit: unit,
            aiDiagnosis: aiAlert,
            lang: AppLang.en,
            isOffline: false,
            onOpenAlert: (_) {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('clamp_ai_diagnosis_section')), findsOneWidget);
      expect(find.byKey(const Key('clamp_pf_source_badge')), findsOneWidget);
      expect(find.text('Measured'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.byKey(const Key('clamp_rule_gating_card')),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.byKey(const Key('clamp_rule_gate_R3')), findsOneWidget);
      expect(find.text('Disabled – circuit unverified'), findsOneWidget);
    });

    testWidgets('ScreenBodyStateView never overflows in compact HomeScreen banner heights even at 1.25x text scale', (tester) async {
      final strings = ClampStrings(AppLang.en);
      for (final state in const [
        ScreenViewState.loading,
        ScreenViewState.empty,
        ScreenViewState.error,
      ]) {
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: const MediaQueryData(
                size: Size(360, 800),
                textScaler: TextScaler.linear(1.25),
              ),
              child: Scaffold(
                body: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 165),
                  child: ScreenBodyStateView(
                    state: state,
                    strings: strings,
                    emptyOverride: strings.noClampUnits,
                    errorDetail: 'Sync timeout',
                    onRetry: () {},
                    child: const SizedBox.shrink(),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
      }
    });
  });
}
