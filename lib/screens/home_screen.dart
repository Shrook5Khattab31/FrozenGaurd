import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../models/cold_room.dart';
import '../services/local_notification_service.dart';
import '../services/mqtt_service.dart';
import '../theme/frozenguard_theme.dart';
import 'unit_details_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.lang,
    required this.onToggleLanguage,
    this.mqttClient,
    this.localNotifier,
  });

  final AppLang lang;
  final VoidCallback onToggleLanguage;
  final FrozenGuardMqttClient? mqttClient;
  final LocalAlertNotifier? localNotifier;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final FrozenGuardMqttClient _mqtt;
  late final LocalAlertNotifier _notifier;
  late final ValueNotifier<List<FridgeUnit>> _fridgesNotifier;

  final List<EarlyAlertItem> _alertHistory = [];
  EarlyAlertItem? _activePopupAlert;
  int _nextNotificationId = 100;

  bool _isLiveMqtt = false; // Default on startup: Offline Demo Mode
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
    _notifier.init();

    final seeded = buildInitialFridges();
    _fridgesNotifier = ValueNotifier<List<FridgeUnit>>(seeded);

    // Seed initial early alert history for any fridge starting in Warning/Critical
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
            faultType: f.prediction.faultType,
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
  }

  @override
  void dispose() {
    _disposed = true;
    _mqtt.disconnect();
    _fridgesNotifier.dispose();
    super.dispose();
  }

  void _updateFridges(List<FridgeUnit> nextFridges) {
    if (_disposed || !mounted) return;
    setState(() {
      _fridgesNotifier.value = nextFridges;
    });
  }

  Future<void> _toggleLiveMode(bool enableLive) async {
    setState(() {
      _isLiveMqtt = enableLive;
    });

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
  }

  void _applyPredictionToFridge(
    int index,
    FridgePrediction nextPrediction, {
    bool alwaysNotifyIfNonHealthy = false,
  }) {
    final prevFridge = _fridges[index];
    final prevPred = prevFridge.prediction;

    final updated = List<FridgeUnit>.from(_fridges);
    updated[index] = prevFridge.copyWith(
      prediction: nextPrediction,
      clearReceipt: true,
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
        // False-Alarm Suppression: gentle door notice instead of critical alarm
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
        faultType: nextPrediction.faultType,
        timeToAction: nextPrediction.timeToAction,
        stockAtRiskEgp: nextPrediction.stockAtRiskEgp,
        kind: kind,
        timestamp: DateTime.now(),
        isRead: false,
      );

      _alertHistory.insert(0, alertItem);
      _activePopupAlert = alertItem;

      // Fire native mobile OS local notification safely (in-app fallback on Web/Desktop)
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

    final receipt = MaintenanceResetReceipt(
      protectedStockEgp: prev.stockAtRiskEgp,
      savedMonthlyEgp: prev.wastedEgpMonthly,
    );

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
        tempC: fridge.nominalTempC,
        compressorAmps: fridge.nominalAmps,
        vibrationMms: 0.8,
        doorOpen: false,
      ),
    );

    final updated = List<FridgeUnit>.from(_fridges);
    updated[index] = fridge.copyWith(
      prediction: healthyReset,
      lastResetReceipt: receipt,
    );

    if (unitId == 'fridge_01') {
      _activePreset = DemoPreset.healthy;
    }
    if (_activePopupAlert?.unitId == unitId) {
      _activePopupAlert = null;
    }
    _markUnitAlertsRead(unitId);
    _updateFridges(updated);
  }

  void _markUnitAlertsRead(String unitId) {
    for (var i = 0; i < _alertHistory.length; i++) {
      if (_alertHistory[i].unitId == unitId && !_alertHistory[i].isRead) {
        _alertHistory[i] = _alertHistory[i].copyWith(isRead: true);
      }
    }
  }

  void _markAllAlertsRead() {
    setState(() {
      for (var i = 0; i < _alertHistory.length; i++) {
        _alertHistory[i] = _alertHistory[i].copyWith(isRead: true);
      }
    });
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
                      if (_alertHistory.isEmpty)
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
                      else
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
    final urgentFridge = _mostUrgentAlertFridge();

    return Directionality(
      textDirection: widget.lang.direction,
      child: Scaffold(
        appBar: AppBar(
          titleSpacing: 12,
          title: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: FrozenGuardTheme.brandSoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.ac_unit_rounded,
                  size: 18,
                  color: FrozenGuardTheme.brand,
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  s.appTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 17.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                  ),
                ),
              ),
            ],
          ),
          actions: [
            // Language Toggle (EN / AR)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 11),
              child: OutlinedButton(
                key: const Key('lang_toggle_btn'),
                onPressed: widget.onToggleLanguage,
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(38, 32),
                  side: const BorderSide(color: FrozenGuardTheme.line),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                child: Text(
                  s.langButtonLabel,
                  style: const TextStyle(
                    fontSize: 12,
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
                isLabelVisible: _unreadAlertCount > 0,
                backgroundColor: FrozenGuardTheme.red,
                label: Text(
                  '$_unreadAlertCount',
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
                child: const Icon(Icons.notifications_none_rounded, size: 23),
              ),
            ),
            // Live MQTT / Demo Mode Switch
            Container(
              margin: const EdgeInsetsDirectional.only(end: 10),
              padding: const EdgeInsetsDirectional.only(start: 8, end: 2),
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
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: _isLiveMqtt
                          ? FrozenGuardTheme.brand
                          : FrozenGuardTheme.subInk,
                    ),
                  ),
                  SizedBox(
                    height: 28,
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
          ],
        ),
        body: Column(
          children: [
            // Automatic In-App Alert Popup/Overlay whenever status transitions
            if (_activePopupAlert != null)
              _InAppEarlyAlertOverlay(
                alert: _activePopupAlert!,
                strings: s,
                onView: () => _openFridgeDetails(_activePopupAlert!.unitId),
                onDismiss: () => setState(() => _activePopupAlert = null),
              ),

            // Mode Bar: Live MQTT Status vs 5 Demo Chips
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

            // Pinned Early Alert Banner whenever any fridge is in Warning or Critical state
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
                  // Clean 2-Card Top KPI Summary:
                  // 1) Inventory at Risk (EGP) — primary card, highlighted red when > 0
                  // 2) Monthly Wasted Electricity (EGP) — secondary card
                  _TopKpiSummaryRow(
                    totalStockAtRiskEgp: totalStockAtRiskEgp,
                    totalWastedEgp: totalWastedEgp,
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
    required this.strings,
  });

  final int totalStockAtRiskEgp;
  final int totalWastedEgp;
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
          // 1) Primary Card: Inventory at Risk (EGP) — highlighted in red when > 0
          Expanded(
            child: Container(
              key: const Key('summary_stock_card'),
              decoration: BoxDecoration(
                color: stockIsAtRisk
                    ? const Color(0xFFFEE2E2)
                    : Colors.white,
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
                      strings.formatEgp(totalStockAtRiskEgp),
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
          // 2) Secondary Card: Monthly Wasted Electricity (EGP)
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
              // Top row: Sensor #FG-01 tag + Live • 24/7 (or Offline) badge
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
                    child: Icon(
                      fridge.icon,
                      size: 27,
                      color: colors.main,
                    ),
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
                          strings.fridgeGoods(fridge),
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
                        child: Text(
                          strings.shortStatusBadge(p),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: p.online
                                ? colors.darkText
                                : FrozenGuardTheme.subInk,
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
                    '${p.healthScore}%',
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
  const _SensorOnlineBadge({
    required this.online,
    required this.strings,
  });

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
  const _SoftHealthBar({
    required this.score,
    required this.color,
  });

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
                colors: [
                  color.withValues(alpha: 0.8),
                  color,
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
