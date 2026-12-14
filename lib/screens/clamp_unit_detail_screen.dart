import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../l10n/clamp_strings.dart';
import '../models/clamp_models.dart';
import '../models/ml_alert.dart';
import '../services/fault_detection_engine.dart';
import '../theme/frozenguard_theme.dart';
import 'clamp_state_widgets.dart';

class ClampUnitDetailScreen extends StatelessWidget {
  const ClampUnitDetailScreen({
    super.key,
    required this.unit,
    required this.lang,
    required this.isOffline,
    required this.onOpenAlert,
    this.aiDiagnosis,
    this.viewState,
    this.errorDetail,
    this.onRetry,
  });

  final MonitoredStoreUnit unit;
  final AppLang lang;
  final bool isOffline;
  final ValueChanged<RuleDetection> onOpenAlert;
  final MlAlert? aiDiagnosis;
  final ScreenViewState? viewState;
  final String? errorDetail;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final strings = ClampStrings(lang);
    final appStrings = AppStrings(lang);
    final features = unit.features;
    final effectiveAi = aiDiagnosis ?? unit.aiDiagnosis;
    final gates = unit.ruleGates.isNotEmpty
        ? unit.ruleGates
        : FaultDetectionEngine.evaluate(
            config: unit.config,
            features: features,
            existingDetections: unit.detections,
          ).ruleGates;

    final state =
        viewState ??
        (features == null
            ? ScreenViewState.empty
            : unit.isStale
                ? ScreenViewState.stale
                : ScreenViewState.ready);

    return Directionality(
      textDirection: lang.direction,
      child: Scaffold(
        appBar: AppBar(title: Text(strings.unitName(unit.config))),
        body: Column(
          children: [
            OfflineAndStaleBanners(
              isOffline: isOffline,
              isStale: unit.isStale,
              staleThresholdMinutes: unit.config.staleMinutes,
              strings: strings,
            ),
            Expanded(
              child: ScreenBodyStateView(
                state: state,
                strings: strings,
                errorDetail: errorDetail,
                onRetry: onRetry,
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        HealthStateBadge(
                          state: unit.healthState,
                          strings: strings,
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF0F9FF),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFBAE6FD)),
                      ),
                      child: Text(
                        strings.dualEngineMetaBanner,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF0C4A6E),
                        ),
                      ),
                    ),
                    if (effectiveAi != null) ...[
                      const SizedBox(height: 12),
                      Card(
                        key: const Key('clamp_ai_diagnosis_section'),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                strings.aiModelDiagnosisHeader,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              if (!effectiveAi.isNormalPrediction) ...[
                                const SizedBox(height: 6),
                                Chip(
                                  label: Text(
                                    strings.suspectedModelPredictionBadge,
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  visualDensity: VisualDensity.compact,
                                ),
                              ],
                              const SizedBox(height: 8),
                              Text(
                                '${appStrings.stage1EarlyWarningLabel}: '
                                '${appStrings.formatPercentScore(effectiveAi.partScore)} • '
                                '${appStrings.formatLeadHours(effectiveAi.leadHours)}',
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${appStrings.stage2ClassificationLabel}: '
                                '${appStrings.modelFaultLabel(effectiveAi)} '
                                '(${appStrings.formatPercentScore(effectiveAi.codeScore)})',
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                    if (features != null) ...[
                      const SizedBox(height: 12),
                      PowerBaselineBandCard(
                        features: features,
                        hasPowerFactor: unit.config.hasPowerFactor,
                        strings: strings,
                      ),
                      if (features.hasPowerData) ...[
                        DutyAndStartsTrendCard(
                          features: features,
                          maxStartsLimit: unit.config.maxStartsPerHour,
                          strings: strings,
                        ),
                        DefrostStripCard(
                          slots: features.defrostStrip,
                          strings: strings,
                        ),
                      ],
                    ],
                    const SizedBox(height: 12),
                    Text(
                      strings.detectionsSectionTitle,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (unit.activeDetections.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: 12,
                          horizontal: 4,
                        ),
                        child: Text(strings.noActiveDetections),
                      )
                    else
                      for (final detection in unit.activeDetections)
                        Card(
                          child: ListTile(
                            minVerticalPadding: 10,
                            title: Text(
                              strings.alertTitle(
                                unit.config,
                                detection.severity,
                              ),
                            ),
                            subtitle: Text(
                              strings.detectionEvidenceSentence(
                                detection,
                                hasAmbientSensor:
                                    unit.config.hasAmbientTempSensor &&
                                    features?.currentAmbientTempC != null,
                              ),
                            ),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => onOpenAlert(detection),
                          ),
                        ),
                    const SizedBox(height: 14),
                    Card(
                      key: const Key('clamp_rule_gating_card'),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              strings.ruleGatingStatusHeader,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 10),
                            for (final gate in gates)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 4,
                                ),
                                child: Row(
                                  children: [
                                    SizedBox(
                                      width: 40,
                                      child: Text(
                                        gate.ruleId.code,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w900,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ),
                                    Expanded(
                                      child: Container(
                                        key: Key(
                                          'clamp_rule_gate_${gate.ruleId.code}',
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: gate.isEnabled
                                              ? const Color(0xFFDCFCE7)
                                              : const Color(0xFFF1F5F9),
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                        ),
                                        child: Text(
                                          strings.ruleGateBadgeText(gate),
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                            color: gate.isEnabled
                                                ? const Color(0xFF166534)
                                                : FrozenGuardTheme.subInk,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
