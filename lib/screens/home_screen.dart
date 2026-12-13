import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../models/cold_room.dart';
import '../services/mqtt_service.dart';
import '../theme/frozenguard_theme.dart';
import 'unit_details_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.lang,
    required this.onToggleLanguage,
    this.mqttClient,
  });

  final AppLang lang;
  final VoidCallback onToggleLanguage;
  final FrozenGuardMqttClient? mqttClient;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final FrozenGuardMqttClient _mqtt;
  late final ValueNotifier<List<ColdRoom>> _roomsNotifier;

  bool _isLiveMqtt = false; // Default on startup: Offline Demo Mode
  MqttStatus _mqttStatus = MqttStatus.disconnected;
  DemoPreset _activePreset = DemoPreset.coilIcing;
  bool _disposed = false;

  List<ColdRoom> get _rooms => _roomsNotifier.value;

  @override
  void initState() {
    super.initState();
    _mqtt = widget.mqttClient ?? HiveMqService();
    _roomsNotifier = ValueNotifier<List<ColdRoom>>(buildInitialColdRooms());
  }

  @override
  void dispose() {
    _disposed = true;
    _mqtt.disconnect();
    _roomsNotifier.dispose();
    super.dispose();
  }

  void _updateRooms(List<ColdRoom> nextRooms) {
    if (_disposed || !mounted) return;
    setState(() {
      _roomsNotifier.value = nextRooms;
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
        final idx = _rooms.indexWhere((r) => r.unitId == incoming.unitId);
        // Bind matching unit_id, or route to Cold Room 1 (Live Sensor) by default
        final targetIndex = idx >= 0 ? idx : 0;
        final updated = List<ColdRoom>.from(_rooms);
        final targetRoom = updated[targetIndex];
        updated[targetIndex] = targetRoom.copyWith(
          prediction: incoming,
          clearSavedConfirmation: true,
        );
        _updateRooms(updated);
      },
    );
  }

  void _applyDemoPreset(DemoPreset preset) {
    final updated = List<ColdRoom>.from(_rooms);
    final room1 = updated[0];
    updated[0] = room1.copyWith(
      prediction: preset.buildPrediction(unitId: room1.unitId),
      clearSavedConfirmation: true,
    );
    _activePreset = preset;
    _updateRooms(updated);
  }

  void _markMaintenanceDone(String unitId) {
    final index = _rooms.indexWhere((r) => r.unitId == unitId);
    if (index < 0) return;

    final room = _rooms[index];
    final previousWaste = room.prediction.wastedEgpMonthly;

    final healthyReset = ColdRoomPrediction(
      unitId: room.unitId,
      healthScore: 96,
      severity: 'healthy',
      faultType: 'Healthy',
      confidence: 0.99,
      wastedEgpMonthly: 0,
      stockAtRiskEgp: 0,
      timeToAction: 'No action needed',
      recommendedAction: 'Running smoothly — no maintenance needed',
      telemetry: SensorTelemetry(
        tempC: room.nominalTempC,
        compressorAmps: room.nominalAmps,
        vibrationMms: 0.8,
        doorOpen: false,
      ),
    );

    final updated = List<ColdRoom>.from(_rooms);
    updated[index] = room.copyWith(
      prediction: healthyReset,
      savedMonthlyEgpAfterFix: previousWaste,
    );
    if (unitId == 'cold_room_01') {
      _activePreset = DemoPreset.healthy;
    }
    _updateRooms(updated);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings(widget.lang);

    final totalWastedEgp = _rooms.fold<int>(
      0,
      (sum, r) => sum + r.prediction.wastedEgpMonthly,
    );
    final totalStockAtRiskEgp = _rooms.fold<int>(
      0,
      (sum, r) => sum + r.prediction.stockAtRiskEgp,
    );
    final hasAnyCriticalUnit = _rooms.any((r) => r.prediction.isCritical);

    return Directionality(
      textDirection: widget.lang.direction,
      child: Scaffold(
        appBar: AppBar(
          titleSpacing: 16,
          title: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: FrozenGuardTheme.brandSoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.ac_unit_rounded,
                  size: 19,
                  color: FrozenGuardTheme.brand,
                ),
              ),
              const SizedBox(width: 9),
              Flexible(
                child: Text(
                  s.appTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                  ),
                ),
              ),
            ],
          ),
          actions: [
            // Simple Language Toggle (EN / AR)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: OutlinedButton(
                key: const Key('lang_toggle_btn'),
                onPressed: widget.onToggleLanguage,
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  minimumSize: const Size(44, 34),
                  side: const BorderSide(color: FrozenGuardTheme.line),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                child: Text(
                  s.langButtonLabel,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: FrozenGuardTheme.ink,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            // Live MQTT / Demo Mode Switch
            Container(
              margin: const EdgeInsetsDirectional.only(end: 12),
              padding: const EdgeInsetsDirectional.only(start: 10, end: 2),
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
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: _isLiveMqtt
                          ? FrozenGuardTheme.brand
                          : FrozenGuardTheme.subInk,
                    ),
                  ),
                  SizedBox(
                    height: 30,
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
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
                children: [
                  // Clean 2-Card Top Summary
                  _TopSummaryRow(
                    totalWastedEgp: totalWastedEgp,
                    totalStockAtRiskEgp: totalStockAtRiskEgp,
                    highlightStockRed: hasAnyCriticalUnit,
                    strings: s,
                  ),
                  const SizedBox(height: 20),
                  Text(
                    s.coldRoomsSectionTitle,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: FrozenGuardTheme.ink,
                    ),
                  ),
                  const SizedBox(height: 10),
                  for (final room in _rooms) ...[
                    _ColdRoomVisualCard(
                      room: room,
                      strings: s,
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => UnitDetailsScreen(
                              roomsListenable: _roomsNotifier,
                              unitId: room.unitId,
                              lang: widget.lang,
                              onMarkMaintenanceDone: () =>
                                  _markMaintenanceDone(room.unitId),
                            ),
                          ),
                        );
                      },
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

class _TopSummaryRow extends StatelessWidget {
  const _TopSummaryRow({
    required this.totalWastedEgp,
    required this.totalStockAtRiskEgp,
    required this.highlightStockRed,
    required this.strings,
  });

  final int totalWastedEgp;
  final int totalStockAtRiskEgp;
  final bool highlightStockRed;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final wasteColor = totalWastedEgp > 0
        ? FrozenGuardTheme.amber
        : FrozenGuardTheme.green;

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Card 1: Monthly Wasted Electricity (EGP)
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
          const SizedBox(width: 12),
          // Card 2: Inventory at Risk (EGP) — highlighted in red ONLY if a unit is critical
          Expanded(
            child: Container(
              key: const Key('summary_stock_card'),
              decoration: BoxDecoration(
                color: highlightStockRed
                    ? const Color(0xFFFEE2E2)
                    : Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: highlightStockRed
                      ? FrozenGuardTheme.red
                      : FrozenGuardTheme.line,
                  width: highlightStockRed ? 1.8 : 1.2,
                ),
              ),
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: highlightStockRed
                          ? Colors.white.withValues(alpha: 0.85)
                          : const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.inventory_2_outlined,
                      size: 20,
                      color: highlightStockRed
                          ? FrozenGuardTheme.red
                          : FrozenGuardTheme.subInk,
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
                      color: highlightStockRed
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
                        color: highlightStockRed
                            ? FrozenGuardTheme.red
                            : FrozenGuardTheme.ink,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ColdRoomVisualCard extends StatelessWidget {
  const _ColdRoomVisualCard({
    required this.room,
    required this.strings,
    required this.onTap,
  });

  final ColdRoom room;
  final AppStrings strings;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = room.prediction;
    final colors = FrozenGuardTheme.colorsFor(p.level);

    return Card(
      key: Key('room_card_${room.unitId}'),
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
                  // Clear Cold Room icon illustration container
                  Container(
                    width: 54,
                    height: 54,
                    decoration: BoxDecoration(
                      color: colors.softBg,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: colors.border),
                    ),
                    child: Icon(
                      room.icon,
                      size: 28,
                      color: colors.main,
                    ),
                  ),
                  const SizedBox(width: 14),
                  // Room title + commodity + Live Sensor badge
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              strings.roomTitle(room),
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                                color: FrozenGuardTheme.ink,
                              ),
                            ),
                            if (room.isLiveSensor)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2.5,
                                ),
                                decoration: BoxDecoration(
                                  color: FrozenGuardTheme.brandSoft,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  strings.liveSensorBadge,
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                    color: FrozenGuardTheme.brand,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          strings.roomGoods(room),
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
                  // Current Temperature (°C)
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
                      // Short plain-language status badge
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: colors.softBg,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: colors.border),
                        ),
                        child: Text(
                          strings.shortStatusBadge(p),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: colors.darkText,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 16),
              // Soft green-to-red health bar (0-100%)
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
