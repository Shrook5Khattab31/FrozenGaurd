import 'dart:async';

import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../l10n/clamp_strings.dart';
import '../models/clamp_models.dart';
import '../models/cold_room.dart';
import '../models/ml_alert.dart';
import '../services/auth_service.dart';
import '../services/clamp_alert_coordinator.dart';
import '../services/firestore_repository.dart';
import '../services/local_notification_service.dart';
import '../services/mqtt_service.dart';
import '../services/ml_alert_repository.dart';
import '../theme/frozenguard_theme.dart';
import 'clamp_alert_detail_screen.dart';
import 'clamp_onboarding_screen.dart';
import 'clamp_settings_screen.dart';
import 'clamp_state_widgets.dart';
import 'clamp_unit_detail_screen.dart';
import 'intervention_log_screen.dart';
import 'unit_details_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.user,
    required this.auth,
    required this.lang,
    required this.onToggleLanguage,
    this.database,
    this.mqttClient,
    this.localNotifier,
    this.clampAlertsFactory,
    this.mlAlertRepository,
  });

  final AppAuthUser user;
  final AuthGateway auth;
  final AppLang lang;
  final VoidCallback onToggleLanguage;
  final FrozenGuardDatabaseGateway? database;
  final FrozenGuardMqttClient? mqttClient;
  final LocalAlertNotifier? localNotifier;
  final ClampAlertCoordinator Function(String uid)? clampAlertsFactory;
  final MlAlertRepository? mlAlertRepository;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final FrozenGuardMqttClient _mqtt;
  late final LocalAlertNotifier _notifier;
  late final FrozenGuardDatabaseGateway _db;
  late final ValueNotifier<List<FridgeUnit>> _fridgesNotifier;

  StreamSubscription<List<FridgeUnit>>? _fridgesSub;
  StreamSubscription<List<EarlyAlertItem>>? _alertsSub;
  StreamSubscription<List<MlAlert>>? _mlAlertsSub;
  late final MlAlertRepository _mlAlerts;
  ClampAlertCoordinator? _clamp;

  final Map<String, MaintenanceResetReceipt> _receiptByUnit = {};
  List<EarlyAlertItem> _alertHistory = [];
  EarlyAlertItem? _activePopupAlert;
  int _nextNotificationId = 100;

  bool _isLiveMqtt = false; // Default on startup: Offline Demo Mode
  bool _cloudSyncLoading = true;
  bool _cloudSyncFailed = false;
  MqttStatus _mqttStatus = MqttStatus.disconnected;
  DemoPreset _activePreset = DemoPreset.coilIcing;
  bool _disposed = false;

  List<FridgeUnit> get _fridges => _fridgesNotifier.value;

  int get _unreadAlertCount =>
      _alertHistory.where((item) => !item.isRead).length;

  @override
  void initState() {
    super.initState();
    _mqtt = widget.mqttClient ?? HiveMqService();
    _notifier = widget.localNotifier ?? SystemLocalNotificationService();
    _db = widget.database ?? FirestoreDatabaseService();
    _mlAlerts = widget.mlAlertRepository ?? MockMlAlertRepository();
    _notifier.init();
    _clamp = widget.clampAlertsFactory?.call(widget.user.uid);
    _clamp
      ?..lang = widget.lang
      ..addListener(_onClampChanged)
      ..start();

    final seeded = buildInitialFridges();
    _fridgesNotifier = ValueNotifier<List<FridgeUnit>>(seeded);

    // Optimistic local seed while Firestore connects
    final now = DateTime.now();
    for (var i = seeded.length - 1; i >= 0; i--) {
      final f = seeded[i];
      if (f.prediction.isEarlyAlertActive) {
        _alertHistory.insert(
          0,
          EarlyAlertItem(
            id: 'seed_${f.unitId}',
            unitId: f.unitId,
            deviceId: f.prediction.deviceId,
            fridgeTitleEn: f.titleEn,
            fridgeTitleAr: f.titleAr,
            faultType: f.prediction.faultType ?? 'Unavailable',
            timeToAction: f.prediction.timeToAction,
            stockAtRiskEgp: f.prediction.stockAtRiskEgp,
            kind: f.prediction.isCritical
                ? AlertKind.critical
                : AlertKind.warning,
            timestamp: now.subtract(Duration(minutes: i * 12)),
            isRead: false,
          ),
        );
      }
    }

    _initCloudFirestoreSync();
    _initMlAlertRepository();
  }

  Future<void> _initMlAlertRepository() async {
    try {
      final units = await _mlAlerts.fetchUnits();
      if (mounted && !_disposed) _applyMlAlerts(units);
      _mlAlertsSub = _mlAlerts.watchAlerts().listen(
        _applyMlAlerts,
        onError: (Object error) =>
            debugPrint('ML alert stream warning: $error'),
      );
    } catch (error) {
      debugPrint('ML repository offline fallback: $error');
    }
  }

  void _applyMlAlerts(List<MlAlert> alerts) {
    if (!mounted || _disposed) return;
    final updated = List<FridgeUnit>.from(_fridges);
    var changed = false;
    for (final alert in alerts) {
      final suffix = alert.machineId?.split('_').last;
      final legacyUnitId = suffix == null ? null : 'fridge_$suffix';
      final index = updated.indexWhere(
        (unit) =>
            unit.prediction.deviceId == alert.machineId ||
            unit.unitId == legacyUnitId,
      );
      if (index < 0) continue;
      updated[index] = updated[index].copyWith(
        prediction: updated[index].prediction.withMlAlert(alert),
      );
      changed = true;
    }
    if (changed) _updateFridges(updated);
  }

  Future<void> _initCloudFirestoreSync() async {
    final uid = widget.user.uid;
    try {
      await _db.upsertUserProfile(widget.user, langCode: widget.lang.name);
      final initialFromCloud = await _db.ensureAndLoadFridges(uid);
      if (mounted && !_disposed) {
        setState(() {
          _cloudSyncLoading = false;
          _cloudSyncFailed = false;
        });
      }
      if (!_disposed && mounted && initialFromCloud.isNotEmpty) {
        _updateFridges(_mergeReceipts(initialFromCloud));
      }

      _fridgesSub = _db.streamFridges(uid).listen((cloudFridges) {
        if (_disposed || !mounted || cloudFridges.isEmpty) return;
        _updateFridges(_mergeReceipts(cloudFridges));
      });

      _alertsSub = _db.streamAlerts(uid).listen((cloudAlerts) {
        if (_disposed || !mounted) return;
        setState(() {
          _alertHistory = cloudAlerts;
        });
      });
    } catch (e) {
      debugPrint('Firestore sync warning: $e');
      if (mounted && !_disposed) {
        setState(() {
          _cloudSyncLoading = false;
          _cloudSyncFailed = true;
        });
      }
    }
  }

  List<FridgeUnit> _mergeReceipts(List<FridgeUnit> incoming) {
    return incoming.map((f) {
      final receipt = _receiptByUnit[f.unitId];
      if (receipt != null && !f.prediction.needsMaintenanceReset) {
        return f.copyWith(lastResetReceipt: receipt);
      }
      return f;
    }).toList();
  }

  @override
  void didUpdateWidget(covariant HomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.lang != widget.lang) {
      _clamp?.lang = widget.lang;
      unawaited(
        _db
            .upsertUserProfile(widget.user, langCode: widget.lang.name)
            .catchError((_) {}),
      );
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _fridgesSub?.cancel();
    _alertsSub?.cancel();
    _mlAlertsSub?.cancel();
    _mqtt.disconnect();
    _fridgesNotifier.dispose();
    _clamp?.removeListener(_onClampChanged);
    _clamp?.dispose();
    super.dispose();
  }

  void _updateFridges(List<FridgeUnit> nextFridges, {bool preserveMl = true}) {
    if (_disposed || !mounted) return;
    final currentByMachine = preserveMl
        ? {
            for (final fridge in _fridges)
              if (fridge.prediction.mlAlert != null)
                fridge.prediction.deviceId: fridge.prediction.mlAlert!,
          }
        : <String, MlAlert>{};
    final withMl = nextFridges.map((fridge) {
      final existing = fridge.prediction.mlAlert;
      final retained = existing ?? currentByMachine[fridge.prediction.deviceId];
      return retained == null || existing != null
          ? fridge
          : fridge.copyWith(
              prediction: fridge.prediction.withMlAlert(retained),
            );
    }).toList();
    setState(() {
      _fridgesNotifier.value = withMl;
    });
  }

  Future<void> _toggleLiveMode(bool enableLive) async {
    setState(() {
      _isLiveMqtt = enableLive;
    });
    final clampLive = _clamp?.setLive(enableLive);
    if (clampLive != null) unawaited(clampLive);

    if (enableLive) {
      await _connectMqtt();
    } else {
      await _mqtt.disconnect();
      if (mounted && !_disposed) {
        setState(() => _mqttStatus = MqttStatus.disconnected);
      }
    }
  }

  Future<void> _connectMqtt() async {
    await _mqtt.connect(
      onStatusChanged: (status) {
        if (!mounted || _disposed) return;
        setState(() => _mqttStatus = status);
      },
      onPrediction: (incoming) {
        if (!mounted || _disposed || !_isLiveMqtt) return;
        final idx = _fridges.indexWhere(
          (f) =>
              f.unitId == incoming.unitId ||
              f.prediction.deviceId == incoming.deviceId,
        );
        final targetIndex = idx >= 0 ? idx : 0;
        _applyPredictionToFridge(targetIndex, incoming);
      },
    );
  }

  void _applyDemoPreset(DemoPreset preset) {
    _activePreset = preset;
    final room1 = _fridges[0];
    final nextPred = preset.buildPrediction(
      unitId: room1.unitId,
      deviceId: room1.prediction.deviceId,
    );
    _applyPredictionToFridge(0, nextPred, alwaysNotifyIfNonHealthy: true);
    if (_mlAlerts case final MockMlAlertRepository mock) {
      mock.publishDemo(preset);
    }
  }

  void _applyPredictionToFridge(
    int index,
    FridgePrediction nextPrediction, {
    bool alwaysNotifyIfNonHealthy = false,
  }) {
    final prevFridge = _fridges[index];
    final prevPred = prevFridge.prediction;
    _receiptByUnit.remove(prevFridge.unitId);

    final nextFridge = prevFridge.copyWith(
      prediction: nextPrediction,
      clearReceipt: true,
    );
    final updated = List<FridgeUnit>.from(_fridges);
    updated[index] = nextFridge;

    // Persist fridge state to Cloud Firestore
    unawaited(
      _db.saveFridge(widget.user.uid, nextFridge).catchError((Object e) {
        debugPrint('Firestore saveFridge warning: $e');
      }),
    );

    final statusChanged =
        alwaysNotifyIfNonHealthy ||
        prevPred.level != nextPrediction.level ||
        prevPred.faultType != nextPrediction.faultType ||
        prevPred.isDoorOpenOnly != nextPrediction.isDoorOpenOnly;

    if (nextPrediction.level == HealthLevel.healthy &&
        !nextPrediction.isDoorOpenOnly) {
      if (_activePopupAlert?.unitId == prevFridge.unitId) {
        _activePopupAlert = null;
      }
      _updateFridges(updated);
      return;
    }

    if (statusChanged) {
      final AlertKind kind;
      if (nextPrediction.isDoorOpenOnly) {
        kind = AlertKind.doorInfo;
      } else if (nextPrediction.isCritical) {
        kind = AlertKind.critical;
      } else {
        kind = AlertKind.warning;
      }

      final alertItem = EarlyAlertItem(
        id: '${prevFridge.unitId}_${DateTime.now().microsecondsSinceEpoch}',
        unitId: prevFridge.unitId,
        deviceId: nextPrediction.deviceId,
        fridgeTitleEn: prevFridge.titleEn,
        fridgeTitleAr: prevFridge.titleAr,
        faultType: nextPrediction.mlAlert == null
            ? (nextPrediction.faultType ?? 'Unavailable')
            : '${AppStrings(widget.lang).modelPartLabel(nextPrediction.mlAlert!)} • ${AppStrings(widget.lang).modelFaultLabel(nextPrediction.mlAlert!)}',
        timeToAction:
            nextPrediction.mlAlert?.leadHours != null &&
                nextPrediction.mlAlert!.leadHours! > 0
            ? '${nextPrediction.mlAlert!.leadHours!.round()} hours'
            : nextPrediction.timeToAction,
        stockAtRiskEgp: nextPrediction.stockAtRiskEgp,
        kind: kind,
        timestamp: DateTime.now(),
        isRead: false,
      );

      _alertHistory = [alertItem, ..._alertHistory];
      _activePopupAlert = alertItem;

      // Persist alert to Cloud Firestore
      unawaited(
        _db.createAlert(widget.user.uid, alertItem).catchError((Object e) {
          debugPrint('Firestore createAlert warning: $e');
        }),
      );

      final s = AppStrings(widget.lang);
      _nextNotificationId += 1;
      _notifier.showEarlyAlert(
        id: _nextNotificationId,
        title: s.popupTitle(alertItem),
        body: s.popupSubtitle(alertItem),
        isCritical: kind == AlertKind.critical,
      );
    }

    _updateFridges(updated);
  }

  void _markMaintenanceDone(String unitId) {
    final index = _fridges.indexWhere((f) => f.unitId == unitId);
    if (index < 0) return;

    final fridge = _fridges[index];
    final prev = fridge.prediction;
    unawaited(
      _mlAlerts
          .markMaintenanceDone(prev.mlAlert?.machineId ?? prev.deviceId)
          .catchError((_) {}),
    );

    final receipt = MaintenanceResetReceipt(
      protectedStockEgp: prev.stockAtRiskEgp,
      savedMonthlyEgp: prev.wastedEgpMonthly,
    );
    _receiptByUnit[unitId] = receipt;

    final healthyReset = FridgePrediction(
      unitId: fridge.unitId,
      deviceId: prev.deviceId,
      online: true,
      healthScore: 96,
      severity: 'healthy',
      faultType: 'Healthy',
      confidence: 0.99,
      stockAtRiskEgp: 0,
      wastedEgpMonthly: 0,
      timeToAction: '',
      stockGuidance: 'Stock is stored safely within target temperature.',
      maintenanceGuidance: 'Running smoothly — no maintenance required.',
      telemetry: SensorTelemetry(
        ambientTempC: fridge.nominalTempC,
        powerW: 2150.0,
        powerFactor: 0.85,
        powerFactorSource: PowerFactorSource.measured,
        compressorAmps: fridge.nominalAmps,
        vibrationMms: 0.8,
        doorOpen: false,
      ),
    );

    final resetFridge = fridge.copyWith(
      prediction: healthyReset,
      lastResetReceipt: receipt,
    );
    final updated = List<FridgeUnit>.from(_fridges);
    updated[index] = resetFridge;

    if (unitId == 'fridge_01') {
      _activePreset = DemoPreset.healthy;
    }
    if (_activePopupAlert?.unitId == unitId) {
      _activePopupAlert = null;
    }
    _markUnitAlertsRead(unitId);
    _updateFridges(updated, preserveMl: false);

    // Sync reset fridge state & immutable maintenance log to Cloud Firestore
    unawaited(
      _db.saveFridge(widget.user.uid, resetFridge).catchError((Object e) {
        debugPrint('Firestore saveFridge reset warning: $e');
      }),
    );
    unawaited(
      _db
          .createMaintenanceLog(
            uid: widget.user.uid,
            fridge: fridge,
            resolvedFault: prev.faultType ?? 'Unavailable',
            protectedStockEgp: prev.stockAtRiskEgp,
            savedMonthlyEgp: prev.wastedEgpMonthly,
          )
          .catchError((Object e) {
            debugPrint('Firestore createMaintenanceLog warning: $e');
          }),
    );
  }

  void _markUnitAlertsRead(String unitId) {
    final updated = <EarlyAlertItem>[];
    for (final item in _alertHistory) {
      if (item.unitId == unitId && !item.isRead) {
        updated.add(item.copyWith(isRead: true));
        unawaited(
          _db.markAlertRead(widget.user.uid, item.id).catchError((_) {}),
        );
      } else {
        updated.add(item);
      }
    }
    _alertHistory = updated;
    MlAlert? mlAlert;
    for (final fridge in _fridges) {
      if (fridge.unitId == unitId) mlAlert = fridge.prediction.mlAlert;
    }
    if (mlAlert != null) {
      unawaited(_mlAlerts.acknowledgeAlert(mlAlert.id).catchError((_) {}));
    }
  }

  void _markAllAlertsRead() {
    final snapshotToMark = List<EarlyAlertItem>.from(_alertHistory);
    setState(() {
      _alertHistory = _alertHistory
          .map((item) => item.copyWith(isRead: true))
          .toList();
    });
    unawaited(
      _db.markAllAlertsRead(widget.user.uid, snapshotToMark).catchError((_) {}),
    );
    for (final fridge in _fridges) {
      final mlAlert = fridge.prediction.mlAlert;
      if (mlAlert != null) {
        unawaited(_mlAlerts.acknowledgeAlert(mlAlert.id).catchError((_) {}));
      }
    }
  }

  void _onClampChanged() {
    if (mounted && !_disposed) setState(() {});
  }

  MlAlert? _mlAlertForClampUnit(String clampUnitId) {
    final suffix = clampUnitId.split('_').last;
    for (final f in _fridges) {
      final alert = f.prediction.mlAlert;
      if (alert == null) continue;
      if (f.unitId == clampUnitId ||
          f.unitId == 'fridge_$suffix' ||
          alert.machineId == clampUnitId ||
          alert.machineId == 'test_$suffix') {
        return alert;
      }
    }
    return null;
  }

  void _openClampAlert(RuleDetection detection) {
    final clamp = _clamp;
    final config = clamp?.configFor(detection.unitId);
    if (clamp == null || config == null) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ClampAlertDetailScreen(
          unitConfig: config,
          detection: detection,
          aiDiagnosis: _mlAlertForClampUnit(detection.unitId),
          lang: widget.lang,
          onAcknowledge: () => clamp.acknowledge(detection.detectionId),
          onDismissSevenDays: (reason) =>
              clamp.dismiss(detection.detectionId, reason),
        ),
      ),
    );
  }

  Widget _clampAlertTile(RuleDetection d, {VoidCallback? beforeOpen}) {
    final s = ClampStrings(widget.lang);
    final config = _clamp!.configFor(d.unitId)!;
    final urgent = d.severity == AlertSeverity.urgent;
    final contact = _clamp!.settings.secondaryContact;
    final color = urgent
        ? FrozenGuardTheme.red
        : d.severity == AlertSeverity.warning
        ? FrozenGuardTheme.amber
        : FrozenGuardTheme.brand;
    return Material(
      color: color.withValues(alpha: 0.10),
      child: ListTile(
        leading: Icon(Icons.warning_amber_rounded, color: color),
        title: Text(
          s.alertTitle(config, d.severity),
          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
        ),
        subtitle: Text(
          [
            s.detectionEvidenceSentence(
              d,
              hasAmbientSensor: config.hasAmbientTempSensor,
            ),
            if (d.severity != AlertSeverity.info)
              s.recommendedActionFor(d.severity),
            if (d.status == DetectionStatus.acknowledged) s.acknowledgedChip,
            if (d.escalatedToSecondary && contact.isNotEmpty)
              s.escalateTo(contact),
          ].join('\n'),
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
        onTap: () {
          beforeOpen?.call();
          _openClampAlert(d);
        },
      ),
    );
  }

  void _openFridgeDetails(String unitId) {
    setState(() {
      _markUnitAlertsRead(unitId);
      if (_activePopupAlert?.unitId == unitId) {
        _activePopupAlert = null;
      }
    });

    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => UnitDetailsScreen(
          fridgesListenable: _fridgesNotifier,
          unitId: unitId,
          lang: widget.lang,
          onMarkMaintenanceDone: () => _markMaintenanceDone(unitId),
        ),
      ),
    );
  }

  void _openClampOnboarding() {
    final clamp = _clamp;
    if (clamp == null || clamp.units.isEmpty) return;
    final unit = clamp.units.first;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ClampOnboardingScreen(
          initialConfig: unit.config,
          lang: widget.lang,
          onToggleLanguage: widget.onToggleLanguage,
          latestLiveSample: clamp.latestSampleFor(unit.config.unitId),
          onSendTestPulse: () => unawaited(clamp.setLive(true)),
          isOffline: !_isLiveMqtt,
          onComplete: (config) => unawaited(clamp.updateConfig(config)),
        ),
      ),
    );
  }

  void _openClampSettings() {
    final clamp = _clamp;
    if (clamp == null || clamp.units.isEmpty) return;
    final unit = clamp.units.first;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ClampSettingsScreen(
          config: unit.config,
          lang: widget.lang,
          isOffline: !_isLiveMqtt,
          onSave: (config) => unawaited(clamp.updateConfig(config)),
        ),
      ),
    );
  }

  void _openInterventionLog() {
    final clamp = _clamp;
    if (clamp == null) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => InterventionLogScreen(
          entries: clamp.interventions,
          units: clamp.units.map((unit) => unit.config).toList(),
          lang: widget.lang,
          isOffline: !_isLiveMqtt,
          onAdd: (entry) => unawaited(clamp.logIntervention(entry)),
        ),
      ),
    );
  }

  void _openClampUnit(MonitoredStoreUnit unit) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ClampUnitDetailScreen(
          unit: unit,
          aiDiagnosis:
              unit.aiDiagnosis ?? _mlAlertForClampUnit(unit.config.unitId),
          lang: widget.lang,
          isOffline: !_isLiveMqtt,
          onOpenAlert: _openClampAlert,
        ),
      ),
    );
  }

  FridgeUnit? _mostUrgentAlertFridge() {
    final alerting = _fridges
        .where((f) => f.prediction.isEarlyAlertActive)
        .toList();
    if (alerting.isEmpty) return null;
    alerting.sort((a, b) {
      if (a.prediction.isCritical != b.prediction.isCritical) {
        return a.prediction.isCritical ? -1 : 1;
      }
      return b.prediction.stockAtRiskEgp.compareTo(a.prediction.stockAtRiskEgp);
    });
    return alerting.first;
  }

  void _showAccountSheet() {
    final isAr = widget.lang.isAr;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetCtx) {
        return Directionality(
          textDirection: widget.lang.direction,
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 22,
                        backgroundColor: FrozenGuardTheme.brandSoft,
                        child: Text(
                          widget.user.friendlyLabel.characters.first
                              .toUpperCase(),
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            color: FrozenGuardTheme.brand,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.user.friendlyLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            if (widget.user.email != null)
                              Text(
                                widget.user.email!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: FrozenGuardTheme.subInk,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  OutlinedButton.icon(
                    key: const Key('confirm_signout_btn'),
                    onPressed: () async {
                      Navigator.of(sheetCtx).pop();
                      // No scheduled alert may outlive the session.
                      await _clamp?.cancelAllNotifications().timeout(
                        const Duration(seconds: 3),
                        onTimeout: () {},
                      );
                      await widget.auth.signOut();
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: FrozenGuardTheme.red,
                      side: const BorderSide(color: Color(0xFFFCA5A5)),
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    icon: const Icon(Icons.logout_rounded, size: 19),
                    label: Text(
                      isAr ? 'تسجيل الخروج' : 'Sign Out',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  void _openNotificationCenter() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final s = AppStrings(widget.lang);
            return Directionality(
              textDirection: widget.lang.direction,
              child: SafeArea(
                child: Padding(
                  key: const Key('notification_center_sheet'),
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.notifications_active_outlined,
                            color: FrozenGuardTheme.brand,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              s.notificationsTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          if (_unreadAlertCount > 0)
                            TextButton(
                              key: const Key('mark_all_read_btn'),
                              onPressed: () {
                                _markAllAlertsRead();
                                setSheetState(() {});
                              },
                              child: Text(
                                s.markAllReadBtn,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          IconButton(
                            onPressed: () => Navigator.of(sheetCtx).pop(),
                            icon: const Icon(Icons.close_rounded),
                          ),
                        ],
                      ),
                      const Divider(height: 18),
                      if (_clamp != null && _clamp!.alerts.isNotEmpty)
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            maxHeight: MediaQuery.of(ctx).size.height * 0.3,
                          ),
                          child: ListView(
                            shrinkWrap: true,
                            children: [
                              for (final d in _clamp!.alerts)
                                _clampAlertTile(
                                  d,
                                  beforeOpen: () =>
                                      Navigator.of(sheetCtx).pop(),
                                ),
                            ],
                          ),
                        ),
                      if (_alertHistory.isEmpty &&
                          (_clamp?.alerts.isEmpty ?? true))
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 28),
                          child: Center(
                            child: Text(
                              s.noAlertsYet,
                              style: const TextStyle(
                                color: FrozenGuardTheme.subInk,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        )
                      else if (_alertHistory.isNotEmpty)
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            maxHeight: MediaQuery.of(ctx).size.height * 0.56,
                          ),
                          child: ListView.separated(
                            shrinkWrap: true,
                            itemCount: _alertHistory.length,
                            separatorBuilder: (_, __) =>
                                const Divider(height: 16),
                            itemBuilder: (context, index) {
                              final item = _alertHistory[index];
                              final dotColor = _dotColorForAlert(item.kind);
                              return InkWell(
                                borderRadius: BorderRadius.circular(12),
                                onTap: () {
                                  Navigator.of(sheetCtx).pop();
                                  _openFridgeDetails(item.unitId);
                                },
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 4,
                                  ),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Container(
                                        margin: const EdgeInsets.only(top: 5),
                                        width: 10,
                                        height: 10,
                                        decoration: BoxDecoration(
                                          color: dotColor,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              s.popupTitle(item),
                                              style: TextStyle(
                                                fontSize: 13.5,
                                                fontWeight: item.isRead
                                                    ? FontWeight.w600
                                                    : FontWeight.w800,
                                                color: FrozenGuardTheme.ink,
                                              ),
                                            ),
                                            const SizedBox(height: 3),
                                            Text(
                                              s.popupSubtitle(item),
                                              style: const TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w600,
                                                color: FrozenGuardTheme.subInk,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        s.formatAlertTime(item.timestamp),
                                        style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: FrozenGuardTheme.subInk,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Color _dotColorForAlert(AlertKind kind) {
    switch (kind) {
      case AlertKind.critical:
        return FrozenGuardTheme.red;
      case AlertKind.warning:
        return FrozenGuardTheme.amber;
      case AlertKind.doorInfo:
        return FrozenGuardTheme.brand;
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings(widget.lang);

    final totalStockAtRiskEgp = _fridges.fold<int>(
      0,
      (sum, f) => sum + f.prediction.stockAtRiskEgp,
    );
    final totalWastedEgp = _fridges.fold<int>(
      0,
      (sum, f) => sum + f.prediction.wastedEgpMonthly,
    );
    final hasIncompleteMlData = _fridges.any(
      (fridge) => fridge.prediction.incompleteData,
    );
    final urgentFridge = _mostUrgentAlertFridge();
    final urgentClamp = _clamp?.urgentAlert;
    final bellCount = _unreadAlertCount + (_clamp?.badgeCount ?? 0);

    return Directionality(
      textDirection: widget.lang.direction,
      child: Scaffold(
        appBar: AppBar(
          titleSpacing: 10,
          title: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  color: FrozenGuardTheme.brandSoft,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: const Icon(
                  Icons.ac_unit_rounded,
                  size: 17,
                  color: FrozenGuardTheme.brand,
                ),
              ),
              const SizedBox(width: 7),
              Flexible(
                child: Text(
                  s.appTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                  ),
                ),
              ),
            ],
          ),
          actions: [
            if (_clamp != null)
              PopupMenuButton<String>(
                tooltip: ClampStrings(widget.lang).clampTools,
                onSelected: (value) {
                  if (value == 'onboarding') _openClampOnboarding();
                  if (value == 'settings') _openClampSettings();
                  if (value == 'interventions') _openInterventionLog();
                },
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'onboarding',
                    child: Text(ClampStrings(widget.lang).clampOnboardingMenu),
                  ),
                  PopupMenuItem(
                    value: 'settings',
                    child: Text(ClampStrings(widget.lang).settingsMenu),
                  ),
                  PopupMenuItem(
                    value: 'interventions',
                    child: Text(ClampStrings(widget.lang).interventionsMenu),
                  ),
                ],
              ),
            // Language Toggle (EN / AR)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 11),
              child: OutlinedButton(
                key: const Key('lang_toggle_btn'),
                onPressed: widget.onToggleLanguage,
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 7),
                  minimumSize: const Size(36, 30),
                  side: const BorderSide(color: FrozenGuardTheme.line),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                child: Text(
                  s.langButtonLabel,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: FrozenGuardTheme.ink,
                  ),
                ),
              ),
            ),
            // Notification Bell Icon with Red Unread Counter Badge
            IconButton(
              key: const Key('appbar_bell_btn'),
              onPressed: _openNotificationCenter,
              visualDensity: VisualDensity.compact,
              icon: Badge(
                key: const Key('bell_unread_badge'),
                isLabelVisible: bellCount > 0,
                backgroundColor: FrozenGuardTheme.red,
                label: Text(
                  '$bellCount',
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
                child: const Icon(Icons.notifications_none_rounded, size: 22),
              ),
            ),
            // Live MQTT / Demo Mode Switch
            Container(
              padding: const EdgeInsetsDirectional.only(start: 7, end: 1),
              decoration: BoxDecoration(
                color: _isLiveMqtt
                    ? FrozenGuardTheme.brandSoft
                    : const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: _isLiveMqtt
                      ? FrozenGuardTheme.brand.withValues(alpha: 0.35)
                      : FrozenGuardTheme.line,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _isLiveMqtt ? s.liveModeLabel : s.demoModeLabel,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: _isLiveMqtt
                          ? FrozenGuardTheme.brand
                          : FrozenGuardTheme.subInk,
                    ),
                  ),
                  SizedBox(
                    height: 26,
                    child: FittedBox(
                      child: Switch(
                        key: const Key('mode_toggle_switch'),
                        value: _isLiveMqtt,
                        onChanged: _toggleLiveMode,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            // Account / Sign Out Button
            IconButton(
              key: const Key('appbar_account_btn'),
              onPressed: _showAccountSheet,
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.account_circle_outlined, size: 22),
            ),
          ],
        ),
        body: Column(
          children: [
            if (_clamp != null)
              OfflineAndStaleBanners(
                isOffline: !_isLiveMqtt || _mqttStatus == MqttStatus.offline,
                isStale: _clamp!.units.any((unit) => unit.isStale),
                staleThresholdMinutes: _clamp!.units.isEmpty
                    ? 15
                    : _clamp!.units.first.config.staleMinutes,
                strings: ClampStrings(widget.lang),
              ),
            if (_cloudSyncLoading || (_clamp?.isInitializing ?? false))
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 112),
                child: ScreenBodyStateView(
                  state: ScreenViewState.loading,
                  strings: ClampStrings(widget.lang),
                  child: const SizedBox.shrink(),
                ),
              ),
            if (!_cloudSyncLoading && _cloudSyncFailed)
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 180),
                child: ScreenBodyStateView(
                  state: ScreenViewState.error,
                  strings: ClampStrings(widget.lang),
                  onRetry: () => unawaited(_initCloudFirestoreSync()),
                  child: const SizedBox.shrink(),
                ),
              ),
            if (!_cloudSyncLoading &&
                !_cloudSyncFailed &&
                _clamp != null &&
                !_clamp!.isInitializing &&
                _clamp!.units.isEmpty)
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 165),
                child: ScreenBodyStateView(
                  state: ScreenViewState.empty,
                  strings: ClampStrings(widget.lang),
                  emptyOverride: ClampStrings(widget.lang).noClampUnits,
                  child: const SizedBox.shrink(),
                ),
              ),
            if (_clamp != null && _clamp!.units.isNotEmpty)
              SizedBox(
                height: 136,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 12, 4),
                  children: [
                    for (final unit in _clamp!.units)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(end: 8),
                        child: Semantics(
                          button: true,
                          label: ClampStrings(
                            widget.lang,
                          ).healthStateSemantic(unit),
                          child: SizedBox(
                            width: 236,
                            child: Card(
                              child: InkWell(
                                onTap: () => _openClampUnit(unit),
                                borderRadius: BorderRadius.circular(16),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 10,
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        ClampStrings(
                                          widget.lang,
                                        ).unitName(unit.config),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      HealthStateBadge(
                                        state: unit.healthState,
                                        strings: ClampStrings(widget.lang),
                                      ),
                                      Text(
                                        ClampStrings(
                                          widget.lang,
                                        ).activeDetectionsCount(
                                          unit.activeDetections.length,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 12),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            if (urgentClamp != null) _clampAlertTile(urgentClamp),
            if (_activePopupAlert != null)
              _InAppEarlyAlertOverlay(
                alert: _activePopupAlert!,
                strings: s,
                onView: () => _openFridgeDetails(_activePopupAlert!.unitId),
                onDismiss: () => setState(() => _activePopupAlert = null),
              ),
            if (_isLiveMqtt)
              _LiveMqttBanner(
                status: _mqttStatus,
                strings: s,
                onRetry: _connectMqtt,
              )
            else
              _DemoPresetChipBar(
                activePreset: _activePreset,
                strings: s,
                onSelect: _applyDemoPreset,
              ),
            if (urgentFridge != null)
              _PinnedEarlyAlertBanner(
                fridge: urgentFridge,
                strings: s,
                onTap: () => _openFridgeDetails(urgentFridge.unitId),
              ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
                children: [
                  _TopKpiSummaryRow(
                    totalStockAtRiskEgp: totalStockAtRiskEgp,
                    totalWastedEgp: totalWastedEgp,
                    hasIncompleteMlData: hasIncompleteMlData,
                    strings: s,
                  ),
                  const SizedBox(height: 20),
                  Text(
                    s.fridgesSectionTitle,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: FrozenGuardTheme.ink,
                    ),
                  ),
                  const SizedBox(height: 10),
                  for (final fridge in _fridges) ...[
                    _FridgeVisualCard(
                      fridge: fridge,
                      strings: s,
                      onTap: () => _openFridgeDetails(fridge.unitId),
                    ),
                    const SizedBox(height: 14),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InAppEarlyAlertOverlay extends StatelessWidget {
  const _InAppEarlyAlertOverlay({
    required this.alert,
    required this.strings,
    required this.onView,
    required this.onDismiss,
  });

  final EarlyAlertItem alert;
  final AppStrings strings;
  final VoidCallback onView;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final Color bg;
    final Color accent;
    final IconData icon;

    switch (alert.kind) {
      case AlertKind.critical:
        bg = const Color(0xFF7F1D1D);
        accent = const Color(0xFFFCA5A5);
        icon = Icons.notification_important_rounded;
        break;
      case AlertKind.warning:
        bg = const Color(0xFF9A3412);
        accent = const Color(0xFFFDBA74);
        icon = Icons.warning_amber_rounded;
        break;
      case AlertKind.doorInfo:
        bg = const Color(0xFF0C4A6E);
        accent = const Color(0xFF7DD3FC);
        icon = Icons.sensor_door_rounded;
        break;
    }

    return Container(
      key: const Key('in_app_alert_popup'),
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.12),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Icon(icon, color: accent, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  strings.popupTitle(alert),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  strings.popupSubtitle(alert),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: Colors.white.withValues(alpha: 0.9),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          FilledButton(
            key: const Key('alert_popup_view_btn'),
            onPressed: onView,
            style: FilledButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: bg,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              minimumSize: const Size(52, 32),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            child: Text(
              strings.viewBtn,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
            ),
          ),
          IconButton(
            key: const Key('alert_popup_close_btn'),
            onPressed: onDismiss,
            visualDensity: VisualDensity.compact,
            icon: const Icon(
              Icons.close_rounded,
              size: 18,
              color: Colors.white70,
            ),
          ),
        ],
      ),
    );
  }
}

class _PinnedEarlyAlertBanner extends StatelessWidget {
  const _PinnedEarlyAlertBanner({
    required this.fridge,
    required this.strings,
    required this.onTap,
  });

  final FridgeUnit fridge;
  final AppStrings strings;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isCrit = fridge.prediction.isCritical;
    final bg = isCrit ? const Color(0xFFFEE2E2) : const Color(0xFFFFEDD5);
    final fg = isCrit ? const Color(0xFF991B1B) : const Color(0xFF9A3412);
    final border = isCrit ? const Color(0xFFFCA5A5) : const Color(0xFFFDBA74);

    return Material(
      color: bg,
      child: InkWell(
        key: const Key('pinned_early_alert_banner'),
        onTap: onTap,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: border, width: 1.2)),
          ),
          child: Row(
            children: [
              Icon(
                isCrit ? Icons.error_rounded : Icons.warning_amber_rounded,
                size: 19,
                color: fg,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  strings.pinnedEarlyAlertText(fridge),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: fg,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Icon(Icons.chevron_right_rounded, size: 20, color: fg),
            ],
          ),
        ),
      ),
    );
  }
}

class _DemoPresetChipBar extends StatelessWidget {
  const _DemoPresetChipBar({
    required this.activePreset,
    required this.strings,
    required this.onSelect,
  });

  final DemoPreset activePreset;
  final AppStrings strings;
  final ValueChanged<DemoPreset> onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: FrozenGuardTheme.line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            strings.demoBarHint,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: FrozenGuardTheme.subInk,
            ),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: DemoPreset.values.map((preset) {
                final selected = preset == activePreset;
                return Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: ChoiceChip(
                    key: Key('preset_chip_${preset.name}'),
                    selected: selected,
                    showCheckmark: false,
                    avatar: Icon(
                      preset.icon,
                      size: 16,
                      color: selected
                          ? FrozenGuardTheme.brand
                          : FrozenGuardTheme.subInk,
                    ),
                    label: Text(strings.demoChipLabel(preset)),
                    selectedColor: FrozenGuardTheme.brandSoft,
                    backgroundColor: const Color(0xFFF8FAFC),
                    labelStyle: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: selected
                          ? FrozenGuardTheme.brand
                          : FrozenGuardTheme.ink,
                    ),
                    side: BorderSide(
                      color: selected
                          ? FrozenGuardTheme.brand
                          : FrozenGuardTheme.line,
                      width: selected ? 1.4 : 1.0,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(999),
                    ),
                    onSelected: (_) => onSelect(preset),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }
}

class _LiveMqttBanner extends StatelessWidget {
  const _LiveMqttBanner({
    required this.status,
    required this.strings,
    required this.onRetry,
  });

  final MqttStatus status;
  final AppStrings strings;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final Color bg;
    final Color fg;
    final IconData icon;
    final String text;

    switch (status) {
      case MqttStatus.connected:
        bg = const Color(0xFFDCFCE7);
        fg = const Color(0xFF15803D);
        icon = Icons.sensors_rounded;
        text = strings.mqttConnected;
        break;
      case MqttStatus.connecting:
      case MqttStatus.disconnected:
        bg = FrozenGuardTheme.brandSoft;
        fg = FrozenGuardTheme.brand;
        icon = Icons.sync_rounded;
        text = strings.mqttConnecting;
        break;
      case MqttStatus.offline:
        bg = const Color(0xFFFEE2E2);
        fg = FrozenGuardTheme.red;
        icon = Icons.wifi_off_rounded;
        text = strings.mqttOffline;
        break;
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: bg,
        border: const Border(bottom: BorderSide(color: FrozenGuardTheme.line)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: fg),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: fg,
              ),
            ),
          ),
          if (status == MqttStatus.offline)
            TextButton(
              onPressed: onRetry,
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                foregroundColor: fg,
              ),
              child: Text(
                strings.retry,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
        ],
      ),
    );
  }
}

class _TopKpiSummaryRow extends StatelessWidget {
  const _TopKpiSummaryRow({
    required this.totalStockAtRiskEgp,
    required this.totalWastedEgp,
    required this.hasIncompleteMlData,
    required this.strings,
  });

  final int totalStockAtRiskEgp;
  final int totalWastedEgp;
  final bool hasIncompleteMlData;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final stockIsAtRisk = totalStockAtRiskEgp > 0;
    final wasteColor = totalWastedEgp > 0
        ? FrozenGuardTheme.amber
        : FrozenGuardTheme.green;

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Container(
              key: const Key('summary_stock_card'),
              decoration: BoxDecoration(
                color: stockIsAtRisk ? const Color(0xFFFEE2E2) : Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: stockIsAtRisk
                      ? FrozenGuardTheme.red
                      : FrozenGuardTheme.line,
                  width: stockIsAtRisk ? 1.8 : 1.2,
                ),
              ),
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: stockIsAtRisk
                          ? Colors.white.withValues(alpha: 0.88)
                          : const Color(0xFFDCFCE7),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.inventory_2_outlined,
                      size: 20,
                      color: stockIsAtRisk
                          ? FrozenGuardTheme.red
                          : FrozenGuardTheme.green,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    strings.inventoryAtRisk,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: stockIsAtRisk
                          ? const Color(0xFF7F1D1D)
                          : FrozenGuardTheme.subInk,
                    ),
                  ),
                  const SizedBox(height: 6),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      hasIncompleteMlData
                          ? strings.missingStaleData
                          : strings.formatEgp(totalStockAtRiskEgp),
                      key: const Key('summary_stock_egp_value'),
                      style: TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.w900,
                        color: stockIsAtRisk
                            ? FrozenGuardTheme.red
                            : FrozenGuardTheme.green,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Card(
              key: const Key('summary_waste_card'),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: totalWastedEgp > 0
                            ? const Color(0xFFFFEDD5)
                            : const Color(0xFFDCFCE7),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        Icons.bolt_rounded,
                        size: 20,
                        color: wasteColor,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      strings.monthlyWastedElectricity,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: FrozenGuardTheme.subInk,
                      ),
                    ),
                    const SizedBox(height: 6),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        strings.formatEgp(totalWastedEgp),
                        key: const Key('summary_wasted_egp_value'),
                        style: TextStyle(
                          fontSize: 21,
                          fontWeight: FontWeight.w900,
                          color: wasteColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FridgeVisualCard extends StatelessWidget {
  const _FridgeVisualCard({
    required this.fridge,
    required this.strings,
    required this.onTap,
  });

  final FridgeUnit fridge;
  final AppStrings strings;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = fridge.prediction;
    final colors = FrozenGuardTheme.colorsFor(p.level);

    return Card(
      key: Key('fridge_card_${fridge.unitId}'),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      strings.sensorTag(p.deviceId),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: FrozenGuardTheme.subInk,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _SensorOnlineBadge(online: p.online, strings: strings),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      color: colors.softBg,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: colors.border),
                    ),
                    child: Icon(fridge.icon, size: 27, color: colors.main),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          strings.fridgeTitle(fridge),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: FrozenGuardTheme.ink,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${strings.fridgeGoods(fridge)}${p.mlAlert?.machineId == null ? '' : ' [${p.mlAlert!.machineId}]'}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: FrozenGuardTheme.subInk,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        strings.formatTemp(p.telemetry.tempC),
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                          color: FrozenGuardTheme.ink,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: p.online
                              ? colors.softBg
                              : const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: p.online
                                ? colors.border
                                : FrozenGuardTheme.line,
                          ),
                        ),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 132),
                          child: Text(
                            strings.shortStatusBadge(p),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: p.online
                                  ? colors.darkText
                                  : FrozenGuardTheme.subInk,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: _SoftHealthBar(
                      score: p.healthScore,
                      color: colors.main,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    strings.formatHealthScore(p),
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w900,
                      color: colors.main,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SensorOnlineBadge extends StatelessWidget {
  const _SensorOnlineBadge({required this.online, required this.strings});

  final bool online;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final bg = online ? const Color(0xFFDCFCE7) : const Color(0xFFF1F5F9);
    final dotColor = online ? FrozenGuardTheme.green : const Color(0xFF94A3B8);
    final textColor = online
        ? const Color(0xFF15803D)
        : FrozenGuardTheme.subInk;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 12,
            height: 12,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: dotColor.withValues(alpha: 0.25),
              shape: BoxShape.circle,
            ),
            child: Container(
              width: 6.5,
              height: 6.5,
              decoration: BoxDecoration(
                color: dotColor,
                shape: BoxShape.circle,
              ),
            ),
          ),
          const SizedBox(width: 5),
          Text(
            online ? strings.live247Badge : strings.offlineBadge,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: textColor,
            ),
          ),
        ],
      ),
    );
  }
}

class _SoftHealthBar extends StatelessWidget {
  const _SoftHealthBar({required this.score, required this.color});

  final int score;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final clamped = score.clamp(0, 100);
    return LayoutBuilder(
      builder: (context, constraints) {
        final fillWidth = constraints.maxWidth * (clamped / 100.0);
        return Container(
          height: 10,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            gradient: LinearGradient(
              colors: [
                FrozenGuardTheme.red.withValues(alpha: 0.14),
                FrozenGuardTheme.amber.withValues(alpha: 0.14),
                FrozenGuardTheme.green.withValues(alpha: 0.14),
              ],
            ),
          ),
          alignment: AlignmentDirectional.centerStart,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
            width: fillWidth,
            height: 10,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              gradient: LinearGradient(
                colors: [color.withValues(alpha: 0.8), color],
              ),
            ),
          ),
        );
      },
    );
  }
}
