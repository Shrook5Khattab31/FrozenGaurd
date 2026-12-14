import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../models/cold_room.dart';
import '../theme/frozenguard_theme.dart';

class UnitDetailsScreen extends StatelessWidget {
  const UnitDetailsScreen({
    super.key,
    required this.fridgesListenable,
    required this.unitId,
    required this.lang,
    required this.onMarkMaintenanceDone,
  });

  final ValueListenable<List<FridgeUnit>> fridgesListenable;
  final String unitId;
  final AppLang lang;
  final VoidCallback onMarkMaintenanceDone;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings(lang);

    return Directionality(
      textDirection: lang.direction,
      child: ValueListenableBuilder<List<FridgeUnit>>(
        valueListenable: fridgesListenable,
        builder: (context, fridges, _) {
          final fridge = fridges.firstWhere(
            (f) => f.unitId == unitId,
            orElse: () => fridges.first,
          );
          final p = fridge.prediction;
          final colors = FrozenGuardTheme.colorsFor(p.level);
          final canMarkDone = p.needsMaintenanceReset;

          return Scaffold(
            appBar: AppBar(
              title: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.fridgeTitle(fridge),
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    '${s.fridgeGoods(fridge)} • #${p.mlAlert?.machineId ?? p.deviceId}',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: FrozenGuardTheme.subInk,
                    ),
                  ),
                ],
              ),
            ),
            body: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
              children: [
                // 1. Large Status Banner colored green, amber, or red + sensor ID (#FG-01)
                _StatusBanner(prediction: p, colors: colors, strings: s),
                if (p.mlAlert?.sensorNote?.trim().isNotEmpty == true) ...[
                  const SizedBox(height: 10),
                  Semantics(
                    liveRegion: true,
                    label: s.sensorNoteLabel(p.mlAlert!.sensorNote!),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFF7D6),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFE8C547)),
                      ),
                      child: Text(
                        s.sensorNoteLabel(p.mlAlert!.sensorNote!),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],

                // Before vs. After Confirmation Card (saved stock & monthly EGP)
                if (fridge.lastResetReceipt != null) ...[
                  const SizedBox(height: 14),
                  _BeforeAfterSavingsCard(
                    receipt: fridge.lastResetReceipt!,
                    strings: s,
                  ),
                ],

                const SizedBox(height: 16),

                // 2. Two clear financial highlight pills: Inventory at Risk & Wasted Electricity
                _FinancialPillsRow(
                  stockAtRiskEgp: p.stockAtRiskEgp,
                  wastedEgpMonthly: p.wastedEgpMonthly,
                  strings: s,
                ),

                const SizedBox(height: 18),

                // 3. 2-Part Loss-Prevention Guidance Box (Step 1 Protect Stock, Step 2 Fix Machine)
                _LossPreventionGuidanceBox(
                  prediction: p,
                  colors: colors,
                  strings: s,
                ),

                const SizedBox(height: 20),

                Text(
                  s.liveReadingsTitle,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: FrozenGuardTheme.ink,
                  ),
                ),
                const SizedBox(height: 10),

                // 4. Four clean sensor tiles with icons
                _SensorTilesGrid(fridge: fridge, strings: s),
              ],
            ),
            // 5. Single primary button at the bottom: "Mark Maintenance Done"
            bottomNavigationBar: SafeArea(
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  border: Border(top: BorderSide(color: FrozenGuardTheme.line)),
                ),
                child: SizedBox(
                  height: 54,
                  width: double.infinity,
                  child: FilledButton.icon(
                    key: const Key('mark_maintenance_done_btn'),
                    onPressed: canMarkDone ? onMarkMaintenanceDone : null,
                    style: FilledButton.styleFrom(
                      backgroundColor: FrozenGuardTheme.green,
                      disabledBackgroundColor: const Color(0xFFDCFCE7),
                      disabledForegroundColor: const Color(0xFF15803D),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    icon: Icon(
                      canMarkDone
                          ? Icons.check_circle_outline_rounded
                          : Icons.verified_rounded,
                      size: 22,
                    ),
                    label: Text(
                      canMarkDone
                          ? s.markMaintenanceDoneBtn
                          : s.alreadyHealthyBtn,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _StatusBanner extends StatelessWidget {
  const _StatusBanner({
    required this.prediction,
    required this.colors,
    required this.strings,
  });

  final FridgePrediction prediction;
  final StatusColors colors;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final IconData statusIcon = prediction.isDoorOpenOnly
        ? Icons.sensor_door_rounded
        : colors.icon;

    return Container(
      key: const Key('details_status_banner'),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: colors.softBg,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: colors.border, width: 1.6),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.9),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.sensors_rounded,
                      size: 14,
                      color: prediction.online
                          ? FrozenGuardTheme.green
                          : FrozenGuardTheme.subInk,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      '#${prediction.mlAlert?.machineId ?? prediction.deviceId}',
                      key: const Key('details_sensor_id'),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: FrozenGuardTheme.ink,
                      ),
                    ),
                  ],
                ),
              ),
              if (prediction.mlAlert == null)
                Text(
                  '${prediction.healthScore}%',
                  key: const Key('details_health_score'),
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w900,
                    color: colors.main,
                  ),
                )
              else
                Flexible(
                  child: Text(
                    prediction.incompleteData
                        ? strings.missingStaleData
                        : strings.modelScoresText(
                            prediction.mlAlert!.partScore,
                            prediction.mlAlert!.codeScore,
                          ),
                    textAlign: TextAlign.end,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w900,
                      color: colors.main,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.88),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(statusIcon, size: 28, color: colors.main),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (prediction.mlAlert == null)
                      Text(
                        strings.plainIssueTitle(prediction),
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                          color: colors.darkText,
                          height: 1.25,
                        ),
                      )
                    else ...[
                      Text(
                        prediction.incompleteData
                            ? strings.missingStaleData
                            : strings.modelPartLabel(prediction.mlAlert!),
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                          color: colors.darkText,
                          height: 1.25,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        strings.modelFaultLabel(prediction.mlAlert!),
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: colors.darkText,
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.92),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.schedule_rounded,
                            size: 14,
                            color: colors.main,
                          ),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              strings.actWindowText(prediction),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: colors.main,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _LossPreventionGuidanceBox extends StatelessWidget {
  const _LossPreventionGuidanceBox({
    required this.prediction,
    required this.colors,
    required this.strings,
  });

  final FridgePrediction prediction;
  final StatusColors colors;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    return Card(
      key: const Key('loss_prevention_guidance_box'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              strings.guidanceSectionTitle,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: FrozenGuardTheme.ink,
              ),
            ),
            const SizedBox(height: 12),
            // Step 1 — Protect Stock
            _GuidanceStepTile(
              badgeNumber: '1',
              icon: Icons.inventory_2_outlined,
              accent: colors.main,
              title: strings.step1ProtectStockTitle,
              description: strings.stockGuidanceText(prediction),
            ),
            const SizedBox(height: 10),
            // Step 2 — Fix Machine
            _GuidanceStepTile(
              badgeNumber: '2',
              icon: Icons.build_circle_outlined,
              accent: FrozenGuardTheme.brand,
              title: strings.step2FixMachineTitle,
              description: strings.maintenanceGuidanceText(prediction),
            ),
          ],
        ),
      ),
    );
  }
}

class _GuidanceStepTile extends StatelessWidget {
  const _GuidanceStepTile({
    required this.badgeNumber,
    required this.icon,
    required this.accent,
    required this.title,
    required this.description,
  });

  final String badgeNumber;
  final IconData icon;
  final Color accent;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: FrozenGuardTheme.line),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 16, color: accent),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: accent,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  description,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: FrozenGuardTheme.ink,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BeforeAfterSavingsCard extends StatelessWidget {
  const _BeforeAfterSavingsCard({required this.receipt, required this.strings});

  final MaintenanceResetReceipt receipt;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('maintenance_saved_card'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFECFDF5),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFF6EE7B7), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.celebration_rounded,
                color: FrozenGuardTheme.green,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  strings.maintenanceSavedTitle,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF14532D),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        strings.beforeLabel,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: FrozenGuardTheme.subInk,
                        ),
                      ),
                      const SizedBox(height: 3),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          strings.formatEgp(
                            receipt.savedMonthlyEgp,
                            perMonth: true,
                          ),
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: FrozenGuardTheme.red,
                            decoration: TextDecoration.lineThrough,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 8),
                child: Icon(
                  Icons.arrow_forward_rounded,
                  size: 18,
                  color: FrozenGuardTheme.green,
                ),
              ),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        strings.afterLabel,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: FrozenGuardTheme.subInk,
                        ),
                      ),
                      const SizedBox(height: 3),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          strings.formatEgp(0, perMonth: true),
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w900,
                            color: FrozenGuardTheme.green,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          if (receipt.protectedStockEgp > 0 || receipt.savedMonthlyEgp > 0) ...[
            const SizedBox(height: 10),
            Text(
              strings.protectedStockBanner(
                receipt.protectedStockEgp,
                receipt.savedMonthlyEgp,
              ),
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w900,
                color: FrozenGuardTheme.green,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _FinancialPillsRow extends StatelessWidget {
  const _FinancialPillsRow({
    required this.stockAtRiskEgp,
    required this.wastedEgpMonthly,
    required this.strings,
  });

  final int stockAtRiskEgp;
  final int wastedEgpMonthly;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final stockIsAtRisk = stockAtRiskEgp > 0;

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Pill 1: Inventory at Risk (EGP)
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              decoration: BoxDecoration(
                color: stockIsAtRisk ? const Color(0xFFFEE2E2) : Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: stockIsAtRisk
                      ? FrozenGuardTheme.red
                      : FrozenGuardTheme.line,
                  width: 1.3,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    strings.inventoryAtRisk,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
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
                      strings.formatEgp(stockAtRiskEgp),
                      key: const Key('pill_stock_egp'),
                      style: TextStyle(
                        fontSize: 17,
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
          // Pill 2: Wasted Electricity (EGP/month)
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: FrozenGuardTheme.line, width: 1.2),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    strings.monthlyWastedElectricity,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: FrozenGuardTheme.subInk,
                    ),
                  ),
                  const SizedBox(height: 6),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      strings.formatEgp(wastedEgpMonthly, perMonth: true),
                      key: const Key('pill_wasted_egp'),
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                        color: wastedEgpMonthly > 0
                            ? FrozenGuardTheme.amber
                            : FrozenGuardTheme.green,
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

class _SensorTilesGrid extends StatelessWidget {
  const _SensorTilesGrid({required this.fridge, required this.strings});

  final FridgeUnit fridge;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final t = fridge.prediction.telemetry;

    return Column(
      children: [
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _SensorTile(
                  tileKey: const Key('sensor_temp'),
                  icon: Icons.thermostat_rounded,
                  label: strings.tempTileLabel,
                  value: strings.formatTemp(t.tempC),
                  iconColor: FrozenGuardTheme.brand,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _SensorTile(
                  tileKey: const Key('sensor_amps'),
                  icon: Icons.bolt_rounded,
                  label: strings.powerTileLabel,
                  value:
                      '${t.compressorAmps.toStringAsFixed(1)} ${strings.ampsUnit}',
                  iconColor: FrozenGuardTheme.amber,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _SensorTile(
                  tileKey: const Key('sensor_vibration'),
                  icon: Icons.vibration_rounded,
                  label: strings.vibrationTileLabel,
                  value:
                      '${t.vibrationMms.toStringAsFixed(1)} ${strings.vibrationUnit}',
                  iconColor: t.vibrationMms >= 4.5
                      ? FrozenGuardTheme.red
                      : FrozenGuardTheme.brand,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _SensorTile(
                  tileKey: const Key('sensor_door'),
                  icon: t.doorOpen
                      ? Icons.sensor_door_rounded
                      : Icons.door_front_door_outlined,
                  label: strings.doorTileLabel,
                  value: t.doorOpen
                      ? strings.doorOpenValue
                      : strings.doorClosedValue,
                  iconColor: t.doorOpen
                      ? FrozenGuardTheme.amber
                      : FrozenGuardTheme.green,
                  highlightWarn: t.doorOpen,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SensorTile extends StatelessWidget {
  const _SensorTile({
    required this.tileKey,
    required this.icon,
    required this.label,
    required this.value,
    required this.iconColor,
    this.highlightWarn = false,
  });

  final Key tileKey;
  final IconData icon;
  final String label;
  final String value;
  final Color iconColor;
  final bool highlightWarn;

  @override
  Widget build(BuildContext context) {
    return Card(
      key: tileKey,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: highlightWarn ? FrozenGuardTheme.amber : FrozenGuardTheme.line,
          width: highlightWarn ? 1.6 : 1.2,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 22, color: iconColor),
            ),
            const SizedBox(height: 12),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: FrozenGuardTheme.subInk,
              ),
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                value,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                  color: highlightWarn
                      ? FrozenGuardTheme.amber
                      : FrozenGuardTheme.ink,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
