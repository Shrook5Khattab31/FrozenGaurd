import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../models/cold_room.dart';
import '../theme/frozenguard_theme.dart';

class UnitDetailsScreen extends StatelessWidget {
  const UnitDetailsScreen({
    super.key,
    required this.roomsListenable,
    required this.unitId,
    required this.lang,
    required this.onMarkMaintenanceDone,
  });

  final ValueListenable<List<ColdRoom>> roomsListenable;
  final String unitId;
  final AppLang lang;
  final VoidCallback onMarkMaintenanceDone;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings(lang);

    return Directionality(
      textDirection: lang.direction,
      child: ValueListenableBuilder<List<ColdRoom>>(
        valueListenable: roomsListenable,
        builder: (context, rooms, _) {
          final room = rooms.firstWhere(
            (r) => r.unitId == unitId,
            orElse: () => rooms.first,
          );
          final p = room.prediction;
          final colors = FrozenGuardTheme.colorsFor(p.level);
          final canMarkDone = p.hasIssue;

          return Scaffold(
            appBar: AppBar(
              title: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.roomTitle(room),
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    s.roomGoods(room),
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
                // 1. Large, clear Status Banner colored green, amber, or red
                _StatusBanner(
                  prediction: p,
                  colors: colors,
                  strings: s,
                ),

                // Confirmation card shown after tapping "Mark Maintenance Done" (Before vs. After)
                if (room.savedMonthlyEgpAfterFix != null) ...[
                  const SizedBox(height: 14),
                  _BeforeAfterSavingsCard(
                    beforeEgp: room.savedMonthlyEgpAfterFix!,
                    strings: s,
                  ),
                ],

                const SizedBox(height: 16),

                // 2. Two clear financial highlight pills
                _FinancialPillsRow(
                  wastedEgpMonthly: p.wastedEgpMonthly,
                  stockAtRiskEgp: p.stockAtRiskEgp,
                  isCritical: p.isCritical,
                  strings: s,
                ),

                const SizedBox(height: 22),

                Text(
                  s.liveReadingsTitle,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: FrozenGuardTheme.ink,
                  ),
                ),
                const SizedBox(height: 10),

                // 3. Four clean, easy-to-read sensor tiles with icons
                _SensorTilesGrid(
                  room: room,
                  strings: s,
                ),
              ],
            ),
            // 4. Single primary button at the bottom: "Mark Maintenance Done"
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

  final ColdRoomPrediction prediction;
  final StatusColors colors;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final IconData statusIcon = prediction.isDoorOpenNotice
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
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.85),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(statusIcon, size: 28, color: colors.main),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      strings.plainIssueTitle(prediction),
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: colors.darkText,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 6),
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
                            Icons.schedule_rounded,
                            size: 14,
                            color: colors.main,
                          ),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              strings.timeWindowText(prediction),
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
              const SizedBox(width: 8),
              Text(
                '${prediction.healthScore}%',
                key: const Key('details_health_score'),
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w900,
                  color: colors.main,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.92),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  strings.recommendedStepLabel,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: FrozenGuardTheme.subInk,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  strings.plainRecommendedAction(prediction),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: FrozenGuardTheme.ink,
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
  const _BeforeAfterSavingsCard({
    required this.beforeEgp,
    required this.strings,
  });

  final int beforeEgp;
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
                          strings.formatEgp(beforeEgp, perMonth: true),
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
          if (beforeEgp > 0) ...[
            const SizedBox(height: 10),
            Text(
              strings.savedPerMonthBanner(beforeEgp),
              style: const TextStyle(
                fontSize: 14,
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
    required this.wastedEgpMonthly,
    required this.stockAtRiskEgp,
    required this.isCritical,
    required this.strings,
  });

  final int wastedEgpMonthly;
  final int stockAtRiskEgp;
  final bool isCritical;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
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
                    strings.wastedElectricityPill,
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
          const SizedBox(width: 12),
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              decoration: BoxDecoration(
                color: isCritical ? const Color(0xFFFEE2E2) : Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isCritical
                      ? FrozenGuardTheme.red
                      : FrozenGuardTheme.line,
                  width: 1.2,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    strings.stockAtRiskPill,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: isCritical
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
                        color: isCritical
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

class _SensorTilesGrid extends StatelessWidget {
  const _SensorTilesGrid({
    required this.room,
    required this.strings,
  });

  final ColdRoom room;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final t = room.prediction.telemetry;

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
          color: highlightWarn
              ? FrozenGuardTheme.amber
              : FrozenGuardTheme.line,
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
