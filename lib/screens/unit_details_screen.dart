import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../models/clamp_models.dart';
import '../models/cold_room.dart';
import '../services/fault_detection_engine.dart';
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
          final ruleGates = FaultDetectionEngine.evaluateTelemetryGates(
            p.telemetry,
          );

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

                const SizedBox(height: 14),

                // Dual-Engine Backend Architecture Info Card
                _DualEngineMetadataStrip(strings: s),

                const SizedBox(height: 14),

                // Engine 1: AI Model Diagnosis (XGBoost Stage 1 & Stage 2)
                _AiDiagnosisCard(prediction: p, colors: colors, strings: s),

                const SizedBox(height: 14),

                // Engine 2: Rule-Based Engine Observations & Rule Gating (R1–R10)
                _RuleBasedObservationsCard(
                  prediction: p,
                  ruleGates: ruleGates,
                  strings: s,
                ),

                const SizedBox(height: 16),

                // 2. Two clear financial highlight pills: Inventory at Risk & Wasted Electricity
                _FinancialPillsRow(
                  stockAtRiskEgp: p.stockAtRiskEgp,
                  wastedEgpMonthly: p.wastedEgpMonthly,
                  incompleteData: p.incompleteData,
                  strings: s,
                ),

                const SizedBox(height: 18),

                // 3. 2-Part Loss-Prevention Guidance Box (Step 1 Protect Stock, Step 2 Verify Component)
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

                // 4. Confirmed Hardware Telemetry Tiles (strict null -> Unavailable)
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

class _DualEngineMetadataStrip extends StatelessWidget {
  const _DualEngineMetadataStrip({required this.strings});

  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('dual_engine_metadata_strip'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF0F9FF),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFBAE6FD)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.cloud_sync_rounded,
            size: 20,
            color: Color(0xFF0369A1),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  strings.dualEngineBannerTitle,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF0C4A6E),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  strings.dualEngineCadenceSubtitle,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: FrozenGuardTheme.subInk,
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

class _AiDiagnosisCard extends StatelessWidget {
  const _AiDiagnosisCard({
    required this.prediction,
    required this.colors,
    required this.strings,
  });

  final FridgePrediction prediction;
  final StatusColors colors;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final alert = prediction.mlAlert;
    final isNormal = alert != null
        ? alert.isNormalPrediction
        : (prediction.level == HealthLevel.healthy &&
            !prediction.incompleteData);

    final stage1Value = alert != null
        ? '${strings.formatPercentScore(alert.partScore)} • ${strings.formatLeadHours(alert.leadHours)}'
        : (prediction.incompleteData
              ? strings.unavailableLabel
              : strings.actWindowText(prediction));

    final stage2Value = alert != null
        ? (alert.incompleteData
              ? strings.unavailableLabel
              : '${strings.modelFaultLabel(alert)} (${strings.formatPercentScore(alert.codeScore)})')
        : (prediction.incompleteData
              ? strings.unavailableLabel
              : '${strings.faultLabelFromRaw(prediction.faultType)} (${strings.formatPercentScore(prediction.rawConfidence)})');

    return Card(
      key: const Key('ai_engine_diagnosis_card'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.auto_awesome_rounded, size: 19, color: colors.main),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    strings.aiDiagnosisSectionTitle,
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                      color: FrozenGuardTheme.ink,
                    ),
                  ),
                ),
              ],
            ),
            if (!isNormal) ...[
              const SizedBox(height: 8),
              Container(
                key: const Key('suspected_fault_framing_badge'),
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
                  strings.suspectedFaultFramingBadge,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: colors.darkText,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            _EngineKeyValueRow(
              label: strings.stage1EarlyWarningLabel,
              value: stage1Value,
            ),
            const Divider(height: 16),
            _EngineKeyValueRow(
              label: strings.stage2ClassificationLabel,
              value: stage2Value,
            ),
          ],
        ),
      ),
    );
  }
}

class _RuleBasedObservationsCard extends StatelessWidget {
  const _RuleBasedObservationsCard({
    required this.prediction,
    required this.ruleGates,
    required this.strings,
  });

  final FridgePrediction prediction;
  final List<RuleGateStatus> ruleGates;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final activeCodes = prediction.ruleObservations;

    return Card(
      key: const Key('rule_engine_observations_card'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.rule_rounded,
                  size: 19,
                  color: FrozenGuardTheme.brand,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    strings.ruleObservationsSectionTitle,
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                      color: FrozenGuardTheme.ink,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (activeCodes.isEmpty)
              Text(
                strings.noRuleAnomaliesText,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: FrozenGuardTheme.subInk,
                ),
              )
            else
              for (final code in activeCodes)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.bolt_rounded,
                        size: 16,
                        color: FrozenGuardTheme.amber,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          strings.ruleCodeSummary(code),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: FrozenGuardTheme.ink,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            const SizedBox(height: 10),
            Text(
              strings.ruleGatingSubheader,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: FrozenGuardTheme.subInk,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final gate in ruleGates)
                  _RuleGateChip(gate: gate, strings: strings),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _RuleGateChip extends StatelessWidget {
  const _RuleGateChip({required this.gate, required this.strings});

  final RuleGateStatus gate;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final enabled = gate.isEnabled;
    final bg = enabled ? const Color(0xFFDCFCE7) : const Color(0xFFF1F5F9);
    final fg = enabled ? const Color(0xFF166534) : FrozenGuardTheme.subInk;
    final border = enabled ? const Color(0xFF86EFAC) : FrozenGuardTheme.line;

    return Container(
      key: Key('unit_rule_gate_${gate.ruleId.code}'),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: border),
      ),
      child: Text(
        strings.ruleGateBadgeLabel(gate),
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: fg,
        ),
      ),
    );
  }
}

class _EngineKeyValueRow extends StatelessWidget {
  const _EngineKeyValueRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: FrozenGuardTheme.subInk,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          style: const TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w800,
            color: FrozenGuardTheme.ink,
          ),
        ),
      ],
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
                  strings.formatHealthScore(prediction),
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
                        ? strings.unavailableLabel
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
            _GuidanceStepTile(
              badgeNumber: '1',
              icon: Icons.inventory_2_outlined,
              accent: colors.main,
              title: strings.step1ProtectStockTitle,
              description: strings.stockGuidanceText(prediction),
            ),
            const SizedBox(height: 10),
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
    required this.incompleteData,
    required this.strings,
  });

  final int stockAtRiskEgp;
  final int wastedEgpMonthly;
  final bool incompleteData;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final stockIsAtRisk = !incompleteData && stockAtRiskEgp > 0;

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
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
                      incompleteData
                          ? strings.unavailableLabel
                          : strings.formatEgp(stockAtRiskEgp),
                      key: const Key('pill_stock_egp'),
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                        color: incompleteData
                            ? FrozenGuardTheme.subInk
                            : (stockIsAtRisk
                                  ? FrozenGuardTheme.red
                                  : FrozenGuardTheme.green),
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
                      incompleteData
                          ? strings.unavailableLabel
                          : strings.formatEgp(wastedEgpMonthly, perMonth: true),
                      key: const Key('pill_wasted_egp'),
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                        color: incompleteData
                            ? FrozenGuardTheme.subInk
                            : (wastedEgpMonthly > 0
                                  ? FrozenGuardTheme.amber
                                  : FrozenGuardTheme.green),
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
    final pfSourceBadge = t.powerFactor != null && t.powerFactorSource != null
        ? strings.powerFactorSourceLabel(t.powerFactorSource)
        : null;
    final highVib =
        (t.vibrationG != null && t.vibrationG! > 0.85) ||
        (t.vibrationMms != null && t.vibrationMms! >= 4.5);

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
                  value: strings.formatTemp(t.ambientTempC),
                  iconColor: FrozenGuardTheme.brand,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _SensorTile(
                  tileKey: const Key('sensor_amps'),
                  icon: Icons.bolt_rounded,
                  label: strings.powerTileLabel,
                  value: strings.formatPowerW(
                    t.powerW,
                    fallbackAmps: t.compressorAmps,
                  ),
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
                  tileKey: const Key('sensor_pf'),
                  icon: Icons.speed_rounded,
                  label: strings.pfTileLabel,
                  value: strings.formatPowerFactor(t.powerFactor),
                  badgeText: pfSourceBadge,
                  badgeKey: const Key('pf_source_badge'),
                  badgeAccent: t.powerFactorSource == PowerFactorSource.measured
                      ? FrozenGuardTheme.green
                      : FrozenGuardTheme.amber,
                  iconColor: FrozenGuardTheme.brand,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _SensorTile(
                  tileKey: const Key('sensor_fan_rpm'),
                  icon: Icons.air_rounded,
                  label: strings.fanRpmTileLabel,
                  value: strings.formatFanRpm(t.fanRpm),
                  iconColor:
                      (t.fanRpm != null && t.fanRpm! < 900)
                      ? FrozenGuardTheme.amber
                      : FrozenGuardTheme.brand,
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
                  value: strings.formatVibration(
                    t.vibrationG,
                    fallbackMms: t.vibrationMms,
                  ),
                  iconColor: highVib
                      ? FrozenGuardTheme.red
                      : FrozenGuardTheme.brand,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _SensorTile(
                  tileKey: const Key('sensor_door'),
                  icon: t.doorOpen == true
                      ? Icons.sensor_door_rounded
                      : Icons.door_front_door_outlined,
                  label: strings.doorTileLabel,
                  value: strings.formatDoorStatus(t.doorOpen),
                  iconColor: t.doorOpen == null
                      ? FrozenGuardTheme.subInk
                      : (t.doorOpen!
                            ? FrozenGuardTheme.amber
                            : FrozenGuardTheme.green),
                  highlightWarn: t.doorOpen == true,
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
    this.badgeText,
    this.badgeKey,
    this.badgeAccent,
    this.highlightWarn = false,
  });

  final Key tileKey;
  final IconData icon;
  final String label;
  final String value;
  final Color iconColor;
  final String? badgeText;
  final Key? badgeKey;
  final Color? badgeAccent;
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
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: iconColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, size: 22, color: iconColor),
                ),
                if (badgeText != null)
                  Container(
                    key: badgeKey,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: (badgeAccent ?? FrozenGuardTheme.brand).withValues(
                        alpha: 0.14,
                      ),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      badgeText!,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: badgeAccent ?? FrozenGuardTheme.brand,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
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
                  fontSize: 19,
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
